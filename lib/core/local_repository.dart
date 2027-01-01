import 'dart:math';
import 'package:intl/intl.dart';
import 'package:sqflite/sqflite.dart' show DatabaseExecutor, Transaction;
import 'dao/cuentas_dao.dart';
import 'database_service.dart';
import 'amortization_calculator.dart';
import 'reglas_extracto.dart';
import 'reglas_mes.dart';
import 'resumen_mensual.dart';
import 'transaction_classifier.dart';

class LocalRepository {
  static LocalRepository? _instance;

  LocalRepository._();

  static LocalRepository get instance {
    _instance ??= LocalRepository._();
    return _instance!;
  }

  // ---- Dashboard ----
  /// Mantiene el formato antiguo `{'ok': true, 'data': ...}`; el cálculo vive
  /// en [ResumenMensual] para que dashboard y notificaciones coincidan.
  Future<Map<String, dynamic>> getDashboard() async {
    return {'ok': true, 'data': await ResumenMensual.instance.dashboard()};
  }

  Future<void>? _facturacionEnCurso;

  /// Factura la cuota de manejo del mes de cada tarjeta activa, el día antes del
  /// corte: así entra en ese extracto, como la cobra el banco. Una vez por mes
  /// (`manejo_cobrado`), aunque luego se elimine el cargo.
  Future<void> facturarCuotasManejo({DateTime? hoy}) {
    // Evita que dos llamadas simultáneas (dashboard y notificaciones)
    // pasen el chequeo de "ya existe" a la vez y dupliquen el cobro.
    return _facturacionEnCurso ??=
        _facturarCuotasManejo(hoy ?? DateTime.now()).whenComplete(() => _facturacionEnCurso = null);
  }

  /// Día en que se cobra la cuota de manejo del mes de [hoy].
  static DateTime _cobroManejo(DateTime hoy, int corte) {
    final ultimo = DateTime(hoy.year, hoy.month + 1, 0).day;
    return DateTime(hoy.year, hoy.month, min(corte, ultimo) - 1);
  }

  /// Valor inicial de `manejo_cobrado` al activar la cuota de manejo: si la de
  /// este mes ya se cobró, está en el extracto y se empieza el mes que viene.
  static String? _manejoYaCobrado(int corte) {
    final hoy = DateTime.now();
    return hoy.isBefore(_cobroManejo(hoy, corte)) ? null : DateFormat('yyyy-MM').format(hoy);
  }

  Future<void> _facturarCuotasManejo(DateTime hoy) async {
    try {
      final mes = DateFormat('yyyy-MM').format(hoy);
      final tarjetas = await DatabaseService.instance.query(
          "SELECT * FROM tarjetas_credito WHERE activa = 1 AND cuota_manejo > 0 AND COALESCE(manejo_cobrado, '') < ?",
          [mes]);
      final otrosId = await DatabaseService.instance.categoriaGastoOtrosId();
      for (final t in tarjetas) {
        final fecha = _cobroManejo(hoy, (t['fecha_corte'] as num).toInt());
        if (hoy.isBefore(fecha)) continue;
        final r = await createCompra(t['id'] as int, {
          'descripcion': 'Cuota Manejo $mes',
          'comercio': t['banco'],
          'monto_total': (t['cuota_manejo'] as num).toDouble(),
          'num_cuotas': 1,
          'tasa_ingresada': 0.0,
          'tipo_tasa': 'MENSUAL',
          'fecha_compra': DateFormat('yyyy-MM-dd').format(fecha),
          'es_avance': false,
          'categoria_id': otrosId,
          'notas': 'Cobro automático de cuota de manejo'
        });
        if (r['ok'] == true) {
          await DatabaseService.instance
              .update('tarjetas_credito', {'manejo_cobrado': mes}, where: 'id = ?', whereArgs: [t['id']]);
        }
      }
    } catch (_) {}
  }

  // ---- Ingresos ----
  Future<Map<String, dynamic>> getIngresos({String? mes}) async {
    final queryMes = mes ?? DateFormat('yyyy-MM').format(DateTime.now());
    final rows = await DatabaseService.instance.query(
      '''
      SELECT i.*, c.nombre AS categoria_nombre, c.icono AS categoria_icono, c.color AS categoria_color
      FROM ingresos i
      JOIN categorias_ingreso c ON i.categoria_id = c.id
      WHERE ${ReglasMes.ingresos('i.')}
      ORDER BY i.fecha DESC
      ''',
      [queryMes, queryMes]
    );
    return {'ok': true, 'data': rows};
  }

  /// Devuelve el id del ingreso creado. Con `cuenta_id` en [data], el monto
  /// también se suma al saldo de esa cuenta.
  Future<int> createIngreso(Map<String, dynamic> data) {
    return DatabaseService.instance.transaction((txn) async {
      final id = await txn.insert('ingresos', {
        'categoria_id': data['categoria_id'],
        'descripcion': data['descripcion'],
        'monto': data['monto'],
        'es_fijo': data['es_fijo'],
        'fecha': data['fecha'],
        'mes_referencia': data['mes_referencia'] ?? data['fecha']?.toString().substring(0, 7),
        'notas': data['notas'],
        'extraordinario': data['extraordinario'],
      });
      await _sincronizarCuentaIngreso(txn, id, data);
      return id;
    });
  }

  /// Si [data] trae la clave `cuenta_id`, mueve el saldo a esa cuenta (null la
  /// desasocia); sin la clave, la asociación no se toca.
  Future<void> updateIngreso(int id, Map<String, dynamic> data) {
    return DatabaseService.instance.transaction((txn) async {
      await txn.update('ingresos', {
        'categoria_id': data['categoria_id'],
        'descripcion': data['descripcion'],
        'monto': data['monto'],
        'es_fijo': data['es_fijo'],
        'fecha': data['fecha'],
        'mes_referencia': data['mes_referencia'] ?? data['fecha']?.toString().substring(0, 7),
        'notas': data['notas'],
        if (data.containsKey('extraordinario')) 'extraordinario': data['extraordinario'],
        'actualizado_en': DateTime.now().toIso8601String()
      }, where: 'id = ?', whereArgs: [id]);
      await _sincronizarCuentaIngreso(txn, id, data);
    });
  }

  Future<void> _sincronizarCuentaIngreso(DatabaseExecutor txn, int id, Map<String, dynamic> data) async {
    if (!data.containsKey('cuenta_id')) return;
    await CuentasDao.sincronizarIngreso(txn, id,
        cuentaId: data['cuenta_id'] as int?,
        monto: (data['monto'] as num).toDouble(),
        fecha: '${data['fecha'] ?? ''}',
        descripcion: data['descripcion'] as String?);
  }

  Future<void> deleteIngreso(int id) async {
    await DatabaseService.instance.delete('ingresos', where: 'id = ?', whereArgs: [id]);
    await DatabaseService.instance.delete('movimientos_cuenta', where: "ref_tabla = 'ingresos' AND ref_id = ?", whereArgs: [id]);
  }


  Future<Map<String, dynamic>> getCategoriasIngreso() async {
    final rows = await DatabaseService.instance.query('SELECT * FROM categorias_ingreso WHERE activa = 1');
    return {'ok': true, 'data': rows};
  }

  // ---- Gastos Fijos ----
  Future<Map<String, dynamic>> getGastosFijos({String? mes}) async {
    final queryMes = mes ?? DateFormat('yyyy-MM').format(DateTime.now());
    final rows = await DatabaseService.instance.query(
      '''
      SELECT g.*, c.nombre AS categoria_nombre, c.icono AS categoria_icono, c.color AS categoria_color
      FROM gastos_fijos g
      JOIN categorias_gasto c ON g.categoria_id = c.id
      WHERE g.activo = 1 AND ${ReglasMes.gastosFijosOMes('g.')}
      ORDER BY g.dia_pago ASC
      ''',
      [queryMes, queryMes]
    );
    return {'ok': true, 'data': rows};
  }

  /// Devuelve el id del gasto creado.
  /// Devuelve el id. Con `cuenta_id` en [data], el monto sale de esa cuenta.
  Future<int> createGastoFijo(Map<String, dynamic> data) {
    final now = DateTime.now();
    final hoy = now.toIso8601String().split('T')[0];
    return DatabaseService.instance.transaction((txn) async {
      final id = await txn.insert('gastos_fijos', {
        'categoria_id': data['categoria_id'],
        'nombre': data['nombre'],
        'monto': data['monto'],
        'dia_pago': (data['dia_pago'] != null && data['dia_pago'] >= 1 && data['dia_pago'] <= 31) ? data['dia_pago'] : now.day,
        'es_fijo': data['es_fijo'] ?? 1,
        'mes_referencia': data['mes_referencia'] ?? hoy.substring(0, 7),
        'notas': data['notas'],
        // Sobre elegido a mano. Null = automático (el de su categoría), 0 = ninguno.
        // Antes se descartaba aquí y ningún gasto llegaba a descontar de su sobre.
        'sobre_id': data['sobre_id'],
        'extraordinario': data['extraordinario'],
        'monto_estimado': data['monto_estimado'] ?? 0,
        'monto_min': data['monto_min'],
        'monto_max': data['monto_max'],
        // Al registrar un gasto el usuario ya lo pagó, se marca como pagado hoy
        'fecha_ultimo_pago': hoy,
      });
      if (data['cuenta_id'] != null) {
        await CuentasDao.sincronizarGasto(txn, id,
            cuentaId: data['cuenta_id'] as int,
            monto: (data['monto'] as num).toDouble(),
            fecha: hoy,
            descripcion: data['nombre'] as String?);
      }
      return id;
    });
  }

  /// Sin la clave `cuenta_id` la cuenta no cambia, pero su movimiento toma el
  /// monto y el nombre nuevos: antes el saldo se quedaba con los viejos.
  Future<void> updateGastoFijo(int id, Map<String, dynamic> data) {
    return DatabaseService.instance.transaction((txn) async {
      final previo = (await txn.query('gastos_fijos', where: 'id = ?', whereArgs: [id])).firstOrNull;
      if (previo == null) return;
      final esFijo = (data['es_fijo'] ?? 1) == 1;
      await txn.update('gastos_fijos', {
        'categoria_id': data['categoria_id'],
        'nombre': data['nombre'],
        'monto': data['monto'],
        'dia_pago': (data['dia_pago'] != null && data['dia_pago'] >= 1 && data['dia_pago'] <= 31) ? data['dia_pago'] : DateTime.now().day,
        'es_fijo': data['es_fijo'] ?? 1,
        // Lo que el formulario no manda se conserva: antes editar un gasto le
        // borraba las notas y lo movía al mes actual.
        for (final campo in ['mes_referencia', 'notas', 'sobre_id', 'extraordinario', 'monto_estimado', 'monto_min', 'monto_max'])
          if (data.containsKey(campo)) campo: data[campo],
        'actualizado_en': DateTime.now().toIso8601String()
      }, where: 'id = ?', whereArgs: [id]);

      final pagado = previo['fecha_ultimo_pago'] as String?;
      if (pagado == null) return;
      final fecha = pagado.split('T')[0];
      final movimiento = (await txn.query('movimientos_cuenta',
              columns: ['cuenta_id'],
              where: "ref_tabla = 'gastos_fijos' AND ref_id = ? AND substr(fecha, 1, 7) = ?",
              whereArgs: [id, fecha.substring(0, 7)]))
          .firstOrNull;
      if (!data.containsKey('cuenta_id') && movimiento == null) return;
      await CuentasDao.sincronizarGasto(txn, id,
          cuentaId: (data.containsKey('cuenta_id') ? data['cuenta_id'] : movimiento!['cuenta_id']) as int?,
          monto: (data['monto'] as num).toDouble(),
          fecha: fecha,
          descripcion: data['nombre'] as String?,
          esFijo: esFijo);
    });
  }

  Future<void> deleteGastoFijo(int id) {
    return DatabaseService.instance.transaction((txn) async {
      final gasto = (await txn.query('gastos_fijos', columns: ['es_fijo'], where: 'id = ?', whereArgs: [id])).firstOrNull;
      await txn.update('gastos_fijos', {'activo': 0}, where: 'id = ?', whereArgs: [id]);
      // El saldo de la cuenta debe volver atrás: borrar también su movimiento. De
      // un gasto fijo solo el de este mes; los pagos anteriores sí ocurrieron.
      final soloEsteMes = gasto?['es_fijo'] == 1;
      await txn.delete('movimientos_cuenta',
          where: "ref_tabla = 'gastos_fijos' AND ref_id = ?${soloEsteMes ? ' AND substr(fecha, 1, 7) >= ?' : ''}",
          whereArgs: [id, if (soloEsteMes) DateFormat('yyyy-MM').format(DateTime.now())]);
    });
  }

  /// Marca el gasto como pagado hoy; con [cuentaId], el dinero sale de esa cuenta.
  /// Si se indica [montoReal], actualiza también el monto registrado y el movimiento.
  Future<void> pagarGastoFijo(int id, {int? cuentaId, double? montoReal}) async {
    if (montoReal != null && montoReal <= 0) {
      throw ArgumentError.value(montoReal, 'montoReal', 'Debe ser mayor que cero');
    }
    final ahora = DateTime.now().toIso8601String();
    final fecha = ahora.split('T')[0];
    await DatabaseService.instance.transaction((txn) async {
      final gasto = (await txn.query('gastos_fijos', where: 'id = ?', whereArgs: [id])).firstOrNull;
      if (gasto == null) return;
      final montoFinal = montoReal ?? (gasto['monto'] as num).toDouble();
      await txn.update('gastos_fijos', {
        'fecha_ultimo_pago': fecha,
        'actualizado_en': ahora,
        if (montoReal != null) 'monto': montoFinal,
      }, where: 'id = ?', whereArgs: [id]);
      if (cuentaId != null) {
        await CuentasDao.sincronizarGasto(txn, id,
            cuentaId: cuentaId,
            monto: montoFinal,
            fecha: fecha,
            descripcion: gasto['nombre'] as String?,
            esFijo: (gasto['es_fijo'] ?? 1) == 1);
      }
    });
  }

  Future<Map<String, dynamic>> getCategoriasGasto() async {
    final rows = await DatabaseService.instance.query('SELECT * FROM categorias_gasto WHERE activa = 1');
    return {'ok': true, 'data': rows};
  }

  // ---- Tarjetas ----
  Future<Map<String, dynamic>> getTarjetas() async {
    final tarjetas = await DatabaseService.instance.query('SELECT * FROM tarjetas_credito WHERE activa = 1 ORDER BY banco');
    
    List<Map<String, dynamic>> result = [];
    for (var t in tarjetas) {
      final tId = t['id'];
      
      final deuda = await DatabaseService.instance.getOne(
        "SELECT COALESCE(SUM(saldo_capital), 0) AS total FROM compras_tarjeta WHERE tarjeta_id = ? AND cuota_actual <= num_cuotas",
        [tId]
      );
      final cuotaMes = await DatabaseService.instance.getOne(
        "SELECT COALESCE(SUM(valor_cuota), 0) AS total FROM cuotas_amortizacion WHERE tarjeta_id = ? AND estado = 'PENDIENTE' AND strftime('%Y-%m', fecha_vencimiento) = strftime('%Y-%m', 'now')",
        [tId]
      );
      final avances = await DatabaseService.instance.getOne(
        "SELECT COALESCE(SUM(saldo_capital), 0) AS total FROM compras_tarjeta WHERE tarjeta_id = ? AND cuota_actual <= num_cuotas AND es_avance = 1",
        [tId]
      );

      final cupoAvancesTotal = (t['cupo_avances_total'] as num?)?.toDouble() ?? 0;
      final avancesSuma = (avances?['total'] as num?)?.toDouble() ?? 0;
      final cupoAvancesDisponible = (cupoAvancesTotal - avancesSuma).clamp(0.0, double.infinity);

      Map<String, dynamic> tMap = Map.from(t);
      tMap['total_deuda_activa'] = deuda?['total'] ?? 0;
      tMap['cuota_mes_actual'] = cuotaMes?['total'] ?? 0;
      tMap['cupo_avances_disponible'] = cupoAvancesDisponible;
      result.add(tMap);
    }

    return {'ok': true, 'data': result};
  }

  Future<void> createTarjeta(Map<String, dynamic> data) async {
    await DatabaseService.instance.transaction((txn) async {
      await txn.insert('tarjetas_credito', {
        'banco': data['banco'],
        'nombre_tarjeta': data['nombre_tarjeta'],
        'cupo_total': data['cupo_total'],
        'cupo_disponible': data['cupo_total'],
        'fecha_corte': data['fecha_corte'],
        'fecha_pago': data['fecha_pago'],
        'tasa_interes_mensual': data['tasa_interes_mensual'] ?? 0,
        'cupo_avances_total': data['cupo_avances_total'] ?? 0,
        'cuota_manejo': data['cuota_manejo'] ?? 0,
        'manejo_cobrado': _manejoYaCobrado((data['fecha_corte'] as num).toInt()),
        'color': data['color'] ?? '#1976D2',
        'notas': data['notas']
      });
    });
  }

  Future<void> updateTarjeta(int id, Map<String, dynamic> data) async {
    await DatabaseService.instance.transaction((txn) async {
      // Cambiar el cupo no cambia lo que se debe: el disponible se mueve igual.
      await txn.rawUpdate(
          'UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ? - cupo_total WHERE id = ?',
          [data['cupo_total'], id]);
      final antes = (await txn.query('tarjetas_credito', where: 'id = ?', whereArgs: [id])).firstOrNull;
      final activaManejo = (antes?['cuota_manejo'] as num? ?? 0) <= 0 && (data['cuota_manejo'] as num? ?? 0) > 0;
      await txn.update('tarjetas_credito', {
        if (activaManejo)
          'manejo_cobrado': _manejoYaCobrado((data['fecha_corte'] as num).toInt()) ?? antes?['manejo_cobrado'],
        'banco': data['banco'],
        'nombre_tarjeta': data['nombre_tarjeta'],
        'cupo_total': data['cupo_total'],
        'fecha_corte': data['fecha_corte'],
        'fecha_pago': data['fecha_pago'],
        'tasa_interes_mensual': data['tasa_interes_mensual'],
        'cupo_avances_total': data['cupo_avances_total'],
        'cuota_manejo': data['cuota_manejo'],
        'color': data['color'],
        'notas': data['notas'],
        'actualizado_en': DateTime.now().toIso8601String()
      }, where: 'id = ?', whereArgs: [id]);

      // Eliminar gasto fijo legado si existía, ya que ahora se cobra directo a la tarjeta
      await txn.rawDelete("DELETE FROM gastos_fijos WHERE nombre LIKE ?", ['Cuota Manejo %${data['nombre_tarjeta']}%']);
    });
  }

  Future<Map<String, dynamic>> getComprasTarjeta(int tarjetaId) async {
    final compras = await DatabaseService.instance.query(
      "SELECT * FROM compras_tarjeta WHERE tarjeta_id = ? AND cuota_actual <= num_cuotas ORDER BY fecha_compra DESC",
      [tarjetaId]
    );
    List<Map<String, dynamic>> result = [];
    for (var c in compras) {
      final cuotas = await DatabaseService.instance.query(
        "SELECT * FROM cuotas_amortizacion WHERE compra_id = ? ORDER BY numero_cuota",
        [c['id']]
      );
      Map<String, dynamic> cMap = Map.from(c);
      cMap['cuotas'] = cuotas;
      result.add(cMap);
    }
    return {'ok': true, 'data': result};
  }

  Future<Map<String, dynamic>> createCompra(int tarjetaId, Map<String, dynamic> data) async {
    try {
      final tarjeta = await DatabaseService.instance.getOne('SELECT * FROM tarjetas_credito WHERE id = ?', [tarjetaId]);
      if (tarjeta == null) throw Exception("Tarjeta no encontrada");
      
      double montoTotal = double.parse(data['monto_total'].toString());
      if ((tarjeta['cupo_disponible'] as num).toDouble() < montoTotal) {
        throw Exception("Cupo insuficiente");
      }

      double tasaIngresada = double.parse(data['tasa_ingresada'].toString());
      String tipoTasa = data['tipo_tasa'] ?? 'MENSUAL';
      double tasaDecimal = tasaIngresada / 100;
      double tasaMensual = tipoTasa == 'EA' ? AmortizationCalculator.eaAMensual(tasaDecimal) : tasaDecimal;

      int numCuotas = int.parse(data['num_cuotas'].toString());

      final tabla = AmortizationCalculator.generarTablaAmortizacion(
        montoTotal, tasaMensual, numCuotas, data['fecha_compra'], 
        (tarjeta['fecha_corte'] as num).toInt(), (tarjeta['fecha_pago'] as num).toInt(), tarjeta['banco']
      );

      return await DatabaseService.instance.transaction((txn) async {
        int compraId = await txn.insert('compras_tarjeta', {
          'tarjeta_id': tarjetaId,
          'descripcion': data['descripcion'],
          'comercio': data['comercio'],
          'monto_total': montoTotal,
          'num_cuotas': numCuotas,
          'tasa_interes_mensual': tasaMensual,
          'tipo_tasa_ingresada': tipoTasa,
          'fecha_compra': data['fecha_compra'],
          'saldo_capital': montoTotal,
          'amortizacion_generada': 1,
          'categoria_id': data['categoria_id'],
          'notas': data['notas'],
          'es_avance': data['es_avance'] == true ? 1 : 0
        });

        for (var cuota in tabla) {
          await txn.insert('cuotas_amortizacion', {
            'compra_id': compraId,
            'tarjeta_id': tarjetaId,
            'numero_cuota': cuota['numero_cuota'],
            'fecha_vencimiento': cuota['fecha_vencimiento'],
            'saldo_inicial': cuota['saldo_inicial'],
            'valor_capital': cuota['valor_capital'],
            'valor_interes': cuota['valor_interes'],
            'valor_cuota': cuota['valor_cuota'],
            'saldo_final': cuota['saldo_final'],
            'estado': cuota['estado']
          });
        }

        await txn.rawUpdate(
          "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible - ?, actualizado_en = datetime('now') WHERE id = ?",
          [montoTotal, tarjetaId]
        );

        return {
          'ok': true, 
          'data': {
            'compra_id': compraId,
            'tasa_mensual_aplicada': tasaMensual * 100,
            'cuota_fija': tabla.isNotEmpty ? tabla[0]['valor_cuota'] : 0.0,
            'tabla_amortizacion': tabla
          }
        };
      });
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  Future<Map<String, dynamic>> updateCompra(int tarjetaId, int compraId, Map<String, dynamic> data) async {
    try {
      return await DatabaseService.instance.transaction((txn) async {
        final compraAnterior = (await txn.rawQuery('SELECT * FROM compras_tarjeta WHERE id = ?', [compraId])).firstOrNull;
        if (compraAnterior == null) throw Exception("Compra no encontrada");

        final tarjeta = (await txn.rawQuery('SELECT * FROM tarjetas_credito WHERE id = ?', [tarjetaId])).firstOrNull;
        if (tarjeta == null) throw Exception("Tarjeta no encontrada");

        double montoTotal = double.parse(data['monto_total'].toString());
        double saldoCapitalAnterior = (compraAnterior['saldo_capital'] as num).toDouble();
        double cupoDisponible = (tarjeta['cupo_disponible'] as num).toDouble();

        double nuevoCupoDisponible = cupoDisponible + saldoCapitalAnterior - montoTotal;
        if (nuevoCupoDisponible < 0) throw Exception("Cupo insuficiente para el nuevo monto");

        double tasaIngresada = double.parse(data['tasa_ingresada'].toString());
        String tipoTasa = data['tipo_tasa'] ?? 'MENSUAL';
        double tasaMensual = tipoTasa == 'EA' ? AmortizationCalculator.eaAMensual(tasaIngresada / 100) : tasaIngresada / 100;
        int numCuotas = int.parse(data['num_cuotas'].toString());

        final tabla = AmortizationCalculator.generarTablaAmortizacion(
          montoTotal, tasaMensual, numCuotas, data['fecha_compra'], 
          (tarjeta['fecha_corte'] as num).toInt(), (tarjeta['fecha_pago'] as num).toInt(), tarjeta['banco'].toString()
        );

        await txn.update('compras_tarjeta', {
          'descripcion': data['descripcion'],
          'comercio': data['comercio'],
          'monto_total': montoTotal,
          'num_cuotas': numCuotas,
          'tasa_interes_mensual': tasaMensual,
          'tipo_tasa_ingresada': tipoTasa,
          'fecha_compra': data['fecha_compra'],
          'saldo_capital': montoTotal,
          'cuota_actual': 1,
          'categoria_id': data['categoria_id'],
          'notas': data['notas'],
          'es_avance': data['es_avance'] == true ? 1 : 0,
          'actualizado_en': DateTime.now().toIso8601String()
        }, where: 'id = ?', whereArgs: [compraId]);

        await txn.delete('cuotas_amortizacion', where: 'compra_id = ?', whereArgs: [compraId]);

        for (var cuota in tabla) {
          await txn.insert('cuotas_amortizacion', {
            'compra_id': compraId,
            'tarjeta_id': tarjetaId,
            'numero_cuota': cuota['numero_cuota'],
            'fecha_vencimiento': cuota['fecha_vencimiento'],
            'saldo_inicial': cuota['saldo_inicial'],
            'valor_capital': cuota['valor_capital'],
            'valor_interes': cuota['valor_interes'],
            'valor_cuota': cuota['valor_cuota'],
            'saldo_final': cuota['saldo_final'],
            'estado': cuota['estado']
          });
        }

        await txn.update('tarjetas_credito', {
          'cupo_disponible': nuevoCupoDisponible,
          'actualizado_en': DateTime.now().toIso8601String()
        }, where: 'id = ?', whereArgs: [tarjetaId]);

        return {
          'ok': true, 
          'data': {
            'compra_id': compraId,
            'tasa_mensual_aplicada': tasaMensual * 100,
            'cuota_fija': tabla.isNotEmpty ? tabla[0]['valor_cuota'] : 0.0,
            'tabla_amortizacion': tabla
          }
        };
      });
    } catch (e) {
      return {'ok': false, 'error': e.toString()};
    }
  }

  /// Elimina una compra registrada por error y devuelve su cupo. Con cuotas ya
  /// pagadas no: borraría pagos que sí se hicieron.
  Future<Map<String, dynamic>> eliminarCompra(int compraId) {
    return DatabaseService.instance.transaction((txn) async {
      final compra = (await txn.query('compras_tarjeta', where: 'id = ?', whereArgs: [compraId])).firstOrNull;
      if (compra == null) return {'ok': false, 'error': 'Compra no encontrada.'};
      final pagadas = await txn.query('cuotas_amortizacion',
          where: "compra_id = ? AND UPPER(estado) = 'PAGADA'", whereArgs: [compraId], limit: 1);
      if (pagadas.isNotEmpty) return {'ok': false, 'error': 'Esta compra ya tiene cuotas pagadas.'};
      await txn.rawUpdate(
        "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
        [compra['saldo_capital'], compra['tarjeta_id']],
      );
      await txn.delete('cuotas_amortizacion', where: 'compra_id = ?', whereArgs: [compraId]);
      await txn.delete('compras_tarjeta', where: 'id = ?', whereArgs: [compraId]);
      return {'ok': true};
    });
  }

  /// Garantiza un timestamp ISO-8601 (>= 16 chars) para `movimientos_cuenta.fecha`.
  static String _fechaMovimiento([Object? fecha]) {
    final ahora = DateTime.now().toIso8601String();
    final f = fecha?.toString() ?? '';
    if (f.length >= 16) return f;
    final dia = DateTime.tryParse(f);
    if (dia == null || ahora.startsWith(f)) return ahora;
    return DateTime(dia.year, dia.month, dia.day, 12).toIso8601String();
  }

  /// Registra el débito en `movimientos_cuenta` por un pago de tarjeta.
  /// Usa `ref_tabla: 'tarjetas_credito'` y `origen: 'pago_tarjeta'` para cuadrar
  /// con `BalanceMes.pagosTarjeta`, `getPagosTarjeta` y el guard de duplicados.
  Future<void> _registrarDebitoPagoTarjeta(
    DatabaseExecutor txn, {
    required int tarjetaId,
    required int cuentaId,
    required double monto,
    String? descripcion,
  }) async {
    if (monto <= 0) return;
    var desc = descripcion;
    if (desc == null || desc.isEmpty) {
      final t = (await txn.query(
        'tarjetas_credito',
        columns: ['nombre_tarjeta', 'banco'],
        where: 'id = ?',
        whereArgs: [tarjetaId],
      ))
          .firstOrNull;
      final nombre = (t?['nombre_tarjeta']?.toString().isNotEmpty ?? false)
          ? t!['nombre_tarjeta'].toString()
          : (t?['banco']?.toString() ?? 'Tarjeta');
      desc = 'Pago $nombre';
    }
    await txn.insert('movimientos_cuenta', {
      'cuenta_id': cuentaId,
      'tipo': CuentasDao.gasto,
      'monto': monto,
      'descripcion': desc,
      'fecha': DateTime.now().toIso8601String(),
      'origen': 'pago_tarjeta',
      'ref_tabla': 'tarjetas_credito',
      'ref_id': tarjetaId,
    });
  }

  Future<void> pagarCuota(int tarjetaId, int compraId, int cuotaId, {int? cuentaId}) async {
    await DatabaseService.instance.transaction((txn) async {
      final marcadas = await txn.rawUpdate(
        "UPDATE cuotas_amortizacion SET estado = 'PAGADA', fecha_pago_real = date('now', 'localtime') WHERE id = ? AND compra_id = ? AND UPPER(estado) = 'PENDIENTE'",
        [cuotaId, compraId]
      );
      if (marcadas == 0) return; // ya estaba pagada: no liberar el cupo dos veces
      final cuota = (await txn.rawQuery("SELECT * FROM cuotas_amortizacion WHERE id = ?", [cuotaId])).firstOrNull;
      if (cuota != null) {
        await txn.rawUpdate(
          "UPDATE compras_tarjeta SET saldo_capital = saldo_capital - ?, cuota_actual = cuota_actual + 1, actualizado_en = datetime('now') WHERE id = ?",
          [cuota['valor_capital'], compraId]
        );
        await txn.rawUpdate(
          "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
          [cuota['valor_capital'], tarjetaId]
        );
        if (cuentaId != null) {
          final valorCuota = (cuota['valor_cuota'] as num?)?.toDouble() ?? 0.0;
          await _registrarDebitoPagoTarjeta(
            txn,
            tarjetaId: tarjetaId,
            cuentaId: cuentaId,
            monto: valorCuota,
          );
        }
      }
    });
  }

  /// Paga en una sola transacción un lote de cuotas seleccionadas. Si se indica
  /// [cuentaId], inserta **un solo débito agrupado por tarjeta** (por la suma
  /// pagada a esa tarjeta) para que coincida con la notificación bancaria y el
  /// guard de duplicados de [registrarPagoTarjeta].
  Future<Map<String, dynamic>> pagarCuotasBatch(
    List<({int tarjetaId, int compraId, int cuotaId})> items, {
    int? cuentaId,
    int? sobreId,
  }) async {
    if (items.isEmpty) {
      return {'ok': true, 'cuotasPagadas': 0, 'totalPagado': 0.0};
    }
    return DatabaseService.instance.transaction((txn) async {
      final totalPorTarjeta = <int, double>{};
      var cuotasPagadas = 0;
      var totalPagado = 0.0;

      for (final item in items) {
        final marcadas = await txn.rawUpdate(
          "UPDATE cuotas_amortizacion SET estado = 'PAGADA', fecha_pago_real = date('now', 'localtime') "
          "WHERE id = ? AND compra_id = ? AND UPPER(estado) = 'PENDIENTE'",
          [item.cuotaId, item.compraId],
        );
        if (marcadas == 0) continue;

        final cuota = (await txn.rawQuery("SELECT * FROM cuotas_amortizacion WHERE id = ?", [item.cuotaId])).firstOrNull;
        if (cuota == null) continue;

        final valorCapital = (cuota['valor_capital'] as num?)?.toDouble() ?? 0.0;
        final valorCuota = (cuota['valor_cuota'] as num?)?.toDouble() ?? 0.0;

        await txn.rawUpdate(
          "UPDATE compras_tarjeta SET saldo_capital = saldo_capital - ?, cuota_actual = cuota_actual + 1, "
          "actualizado_en = datetime('now') WHERE id = ?",
          [valorCapital, item.compraId],
        );
        await txn.rawUpdate(
          "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
          [valorCapital, item.tarjetaId],
        );

        cuotasPagadas++;
        totalPagado += valorCuota;
        totalPorTarjeta[item.tarjetaId] = (totalPorTarjeta[item.tarjetaId] ?? 0.0) + valorCuota;

        if (sobreId != null && valorCuota > 0) {
          final compra = (await txn.query(
            'compras_tarjeta',
            columns: ['descripcion'],
            where: 'id = ?',
            whereArgs: [item.compraId],
          ))
              .firstOrNull;
          final desc = compra?['descripcion']?.toString() ?? 'Compra';
          await txn.insert('presupuesto_sobre_gastos', {
            'sobre_id': sobreId,
            'monto': valorCuota,
            'concepto': 'Pago Cuota Tarjeta - $desc',
            'fecha': DateTime.now().toIso8601String(),
          });
        }
      }

      if (cuentaId != null) {
        for (final entry in totalPorTarjeta.entries) {
          final montoTarjeta = double.parse(entry.value.toStringAsFixed(2));
          if (montoTarjeta > 0) {
            await _registrarDebitoPagoTarjeta(
              txn,
              tarjetaId: entry.key,
              cuentaId: cuentaId,
              monto: montoTarjeta,
            );
          }
        }
      }

      return {
        'ok': true,
        'cuotasPagadas': cuotasPagadas,
        'totalPagado': double.parse(totalPagado.toStringAsFixed(2)),
      };
    });
  }

  /// Cuotas pagadas hace poco, para poder deshacer una marcada por error.
  Future<List<Map<String, dynamic>>> getCuotasPagadas(int tarjetaId, {int dias = 45}) => DatabaseService.instance.query('''
      SELECT q.id, q.numero_cuota, q.valor_cuota, q.fecha_pago_real, cp.descripcion, cp.num_cuotas
      FROM cuotas_amortizacion q JOIN compras_tarjeta cp ON cp.id = q.compra_id
      WHERE q.tarjeta_id = ? AND UPPER(q.estado) = 'PAGADA' AND q.valor_cuota > 0
        AND q.fecha_pago_real >= date('now', 'localtime', ?)
        AND NOT EXISTS (SELECT 1 FROM cuotas_amortizacion s WHERE s.compra_id = q.compra_id
                        AND s.numero_cuota > q.numero_cuota AND UPPER(s.estado) = 'PAGADA')
      ORDER BY q.fecha_pago_real DESC, q.valor_cuota DESC''', [tarjetaId, '-$dias days']);

  /// Vuelve a dejar pendiente una cuota marcada por error. No toca las cuentas:
  /// si de verdad salió dinero, ese pago sigue registrado.
  Future<Map<String, dynamic>> deshacerPagoCuota(int cuotaId) {
    return DatabaseService.instance.transaction((txn) async {
      final cuota = (await txn.query('cuotas_amortizacion',
              where: "id = ? AND UPPER(estado) = 'PAGADA'", whereArgs: [cuotaId]))
          .firstOrNull;
      if (cuota == null) return {'ok': false, 'error': 'Esta cuota ya está pendiente.'};
      final compraId = cuota['compra_id'];
      final posterior = await txn.query('cuotas_amortizacion',
          where: "compra_id = ? AND numero_cuota > ? AND UPPER(estado) = 'PAGADA'",
          whereArgs: [compraId, cuota['numero_cuota']],
          limit: 1);
      if (posterior.isNotEmpty) return {'ok': false, 'error': 'Deshaz primero la última cuota pagada de esta compra.'};
      await txn.update('cuotas_amortizacion', {'estado': 'PENDIENTE', 'fecha_pago_real': null},
          where: 'id = ?', whereArgs: [cuotaId]);
      await txn.rawUpdate(
        "UPDATE compras_tarjeta SET saldo_capital = saldo_capital + ?, cuota_actual = MAX(1, cuota_actual - 1), "
        "actualizado_en = datetime('now') WHERE id = ?",
        [cuota['valor_capital'], compraId],
      );
      await txn.rawUpdate(
        "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible - ?, actualizado_en = datetime('now') WHERE id = ?",
        [cuota['valor_capital'], cuota['tarjeta_id']],
      );
      return {'ok': true};
    });
  }

  /// Anticipa N cuotas pendientes de una compra diferida.
  /// Descuenta el 100% de los intereses futuros correspondientes a las cuotas adelantadas,
  /// cobrando unicamente el capital, liberando cupo disponible inmediatamente y actualizando la amortizacion.
  Future<Map<String, dynamic>> anticiparCuotas({
    required int tarjetaId,
    required int compraId,
    required int cantidadCuotas,
    int? sobreId,
    int? cuentaId,
  }) async {
    return await DatabaseService.instance.transaction((txn) async {
      final cuotasPendientes = await txn.rawQuery(
        "SELECT * FROM cuotas_amortizacion WHERE compra_id = ? AND UPPER(estado) = 'PENDIENTE' ORDER BY numero_cuota ASC",
        [compraId]
      );

      if (cuotasPendientes.isEmpty) {
        return {'ok': false, 'error': 'No hay cuotas pendientes para esta compra.'};
      }

      final int cuotasAProcesar = min(cantidadCuotas, cuotasPendientes.length);
      final cuotasSeleccionadas = cuotasPendientes.sublist(0, cuotasAProcesar);

      double capitalTotal = 0.0;
      double interesAhorrado = 0.0;

      for (var c in cuotasSeleccionadas) {
        final int id = c['id'] as int;
        final double cap = (c['valor_capital'] as num?)?.toDouble() ?? 0.0;
        final double interes = (c['valor_interes'] as num?)?.toDouble() ?? 0.0;

        capitalTotal += cap;
        interesAhorrado += interes;

        await txn.rawUpdate(
          "UPDATE cuotas_amortizacion SET estado = 'PAGADA', fecha_pago_real = date('now', 'localtime') WHERE id = ?",
          [id]
        );
      }

      capitalTotal = double.parse(capitalTotal.toStringAsFixed(2));
      interesAhorrado = double.parse(interesAhorrado.toStringAsFixed(2));

      // Actualizar compras_tarjeta
      final compra = (await txn.rawQuery("SELECT * FROM compras_tarjeta WHERE id = ?", [compraId])).firstOrNull;
      if (compra != null) {
        final double saldoActual = (compra['saldo_capital'] as num?)?.toDouble() ?? 0.0;
        final double nuevoSaldo = max(0.0, saldoActual - capitalTotal);
        final int nuevaCuotaActual = (compra['cuota_actual'] as int? ?? 1) + cuotasAProcesar;

        await txn.rawUpdate(
          "UPDATE compras_tarjeta SET saldo_capital = ?, cuota_actual = ?, actualizado_en = datetime('now') WHERE id = ?",
          [nuevoSaldo, nuevaCuotaActual, compraId]
        );
      }

      // Liberar cupo en la tarjeta de credito
      await txn.rawUpdate(
        "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
        [capitalTotal, tarjetaId]
      );

      // Si se especifico un sobre de presupuesto, registrar el gasto
      if (sobreId != null) {
        final concepto = 'Anticipo $cuotasAProcesar cuota(s) - ${compra?['descripcion'] ?? 'Tarjeta'}';
        await txn.rawInsert(
          "INSERT INTO presupuesto_sobre_gastos (sobre_id, monto, concepto, fecha) VALUES (?, ?, ?, ?)",
          [sobreId, capitalTotal, concepto, DateTime.now().toIso8601String()]
        );
      }

      // Si se especificó una cuenta bancaria/billetera, descontar el capital pagado
      if (cuentaId != null && capitalTotal > 0) {
        await _registrarDebitoPagoTarjeta(
          txn,
          tarjetaId: tarjetaId,
          cuentaId: cuentaId,
          monto: capitalTotal,
        );
      }

      return {
        'ok': true,
        'cuotasAnticipadas': cuotasAProcesar,
        'capitalPagado': capitalTotal,
        'interesAhorrado': interesAhorrado,
      };
    });
  }

  /// Realiza un abono libre en dinero (ej: $400.000 COP) a una tarjeta de crédito (estilo Nu / RappiCard).
  /// Aplica el dinero en cascada inteligente liquidando cuotas pendientes desde la más antigua a la más nueva,
  /// descontando los intereses futuros no causados, amortizando capital, liberando cupo disponible
  /// e impactando opcionalmente el sobre de presupuesto seleccionado.
  Future<Map<String, dynamic>> abonarATarjeta({
    required int tarjetaId,
    required double monto,
    int? sobreId,
    String? concepto,
    int? cuentaId,
  }) async {
    if (monto <= 0) {
      return {'ok': false, 'error': 'El monto a abonar debe ser mayor a cero.'};
    }
    return DatabaseService.instance.transaction((txn) async {
      final res = await _abonarATarjeta(
        txn,
        tarjetaId: tarjetaId,
        monto: monto,
        sobreId: sobreId,
        concepto: concepto,
      );
      if (res['ok'] == true && cuentaId != null) {
        await _registrarDebitoPagoTarjeta(
          txn,
          tarjetaId: tarjetaId,
          cuentaId: cuentaId,
          monto: monto,
        );
      }
      return res;
    });
  }

  /// [facturadoHasta] ('yyyy-MM-dd'): las cuotas que vencen hasta ese día ya
  /// están en el extracto, así que se pagan con su interés aunque venzan el mes
  /// que viene. [tolerancia] absorbe los centavos que el banco redondea.
  Future<Map<String, dynamic>> _abonarATarjeta(
    Transaction txn, {
    required int tarjetaId,
    required double monto,
    int? sobreId,
    String? concepto,
    String? facturadoHasta,
    double tolerancia = 0.001,
  }) async {
      // 1. Obtener la tarjeta
      final tarjeta = (await txn.rawQuery("SELECT * FROM tarjetas_credito WHERE id = ?", [tarjetaId])).firstOrNull;
      if (tarjeta == null) {
        return {'ok': false, 'error': 'Tarjeta no encontrada.'};
      }

      // 2. Obtener todas las cuotas pendientes de las compras de esta tarjeta, ordenadas por fecha de vencimiento y luego ID
      final cuotasPendientes = await txn.rawQuery('''
        SELECT c.*, cp.descripcion as compra_descripcion, cp.saldo_capital as compra_saldo_capital,
               cp.cuota_actual as compra_cuota_actual, cp.num_cuotas as compra_num_cuotas
        FROM cuotas_amortizacion c
        JOIN compras_tarjeta cp ON c.compra_id = cp.id
        WHERE c.tarjeta_id = ? AND UPPER(c.estado) = 'PENDIENTE'
        ORDER BY c.fecha_vencimiento ASC, c.id ASC
      ''', [tarjetaId]);

      double saldoRestante = monto;
      double capitalAmortizadoTotal = 0.0;
      double interesAhorradoTotal = 0.0;
      int cuotasLiquidadas = 0;
      final Set<int> comprasModificadas = {};
      final Map<int, double> reduccionCapitalPorCompra = {};
      final Map<int, int> cuotasAdelantadasPorCompra = {};

      for (var row in cuotasPendientes) {
        if (saldoRestante <= 0.001) break;

        final int cuotaId = row['id'] as int;
        final int compraId = row['compra_id'] as int;
        final double cap = (row['valor_capital'] as num?)?.toDouble() ?? 0.0;
        final double interes = (row['valor_interes'] as num?)?.toDouble() ?? 0.0;
        final String fechaVenc = row['fecha_vencimiento']?.toString() ?? '';
        final String mesActual = "${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}";
        
        // Si la cuota vence este mes o antes, el interés ya se causó y debe pagarse.
        final bool isCurrentOrPastMonth = fechaVenc.substring(0, 7).compareTo(mesActual) <= 0 ||
            (facturadoHasta != null && fechaVenc.compareTo(facturadoHasta) <= 0);
        final double valorRequerido = isCurrentOrPastMonth ? (cap + interes) : cap;
        final double interesAhorradoEstaCuota = isCurrentOrPastMonth ? 0.0 : interes;

        comprasModificadas.add(compraId);

        if (saldoRestante >= valorRequerido - tolerancia) {
          // Liquidar cuota completa
          await txn.rawUpdate(
            "UPDATE cuotas_amortizacion SET estado = 'PAGADA', fecha_pago_real = date('now', 'localtime') WHERE id = ?",
            [cuotaId]
          );

          capitalAmortizadoTotal += cap;
          interesAhorradoTotal += interesAhorradoEstaCuota;
          saldoRestante = max(0.0, saldoRestante - valorRequerido);
          cuotasLiquidadas++;

          reduccionCapitalPorCompra[compraId] = (reduccionCapitalPorCompra[compraId] ?? 0.0) + cap;
          cuotasAdelantadasPorCompra[compraId] = (cuotasAdelantadasPorCompra[compraId] ?? 0) + 1;
        } else {
          // Abono parcial a esta cuota
          double abonoInteres = 0.0;
          double abonoCapital = 0.0;

          if (isCurrentOrPastMonth) {
            // Primero se paga el interés, luego el capital
            if (saldoRestante >= interes) {
               abonoInteres = interes;
               abonoCapital = saldoRestante - interes;
            } else {
               abonoInteres = saldoRestante;
               abonoCapital = 0.0;
            }
          } else {
            abonoCapital = saldoRestante;
          }

          final double nuevoCapitalCuota = max(0.0, cap - abonoCapital);
          final double nuevoInteresCuota = max(0.0, interes - abonoInteres);
          final double nuevoValorCuota = nuevoCapitalCuota + nuevoInteresCuota;

          await txn.rawUpdate(
            "UPDATE cuotas_amortizacion SET valor_capital = ?, valor_interes = ?, valor_cuota = ? WHERE id = ?",
            [nuevoCapitalCuota, nuevoInteresCuota, nuevoValorCuota, cuotaId]
          );

          capitalAmortizadoTotal += abonoCapital;
          saldoRestante = 0.0;
          reduccionCapitalPorCompra[compraId] = (reduccionCapitalPorCompra[compraId] ?? 0.0) + abonoCapital;
          break;
        }
      }

      // 3. Actualizar saldo_capital y cuota_actual en las compras afectadas
      for (var compraId in comprasModificadas) {
        final double capReducido = reduccionCapitalPorCompra[compraId] ?? 0.0;
        final int cuotasAvanzadas = cuotasAdelantadasPorCompra[compraId] ?? 0;

        final compra = (await txn.rawQuery("SELECT * FROM compras_tarjeta WHERE id = ?", [compraId])).firstOrNull;
        if (compra != null) {
          final double saldoActual = (compra['saldo_capital'] as num?)?.toDouble() ?? 0.0;
          final double nuevoSaldo = max(0.0, saldoActual - capReducido);
          final int cuotaActual = (compra['cuota_actual'] as int?) ?? 1;
          final int nuevaCuotaActual = cuotaActual + cuotasAvanzadas;

          await txn.rawUpdate(
            "UPDATE compras_tarjeta SET saldo_capital = ?, cuota_actual = ?, actualizado_en = datetime('now') WHERE id = ?",
            [nuevoSaldo, nuevaCuotaActual, compraId]
          );
        }
      }

      // 4. Liberar cupo: el capital pagado y lo que sobre como saldo a favor.
      // El interés no: nunca ocupó cupo.
      await txn.rawUpdate(
        "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
        [capitalAmortizadoTotal + saldoRestante, tarjetaId]
      );

      // 5. Si se especificó un sobre de presupuesto, registrar el egreso
      if (sobreId != null) {
        final nombreTarjeta = (tarjeta['nombre_tarjeta']?.toString().isNotEmpty ?? false)
            ? tarjeta['nombre_tarjeta']
            : tarjeta['banco'];
        final conceptoGasto = concepto ?? 'Abono / Pago Adelantado - $nombreTarjeta';

        await txn.rawInsert(
          "INSERT INTO presupuesto_sobre_gastos (sobre_id, monto, concepto, fecha) VALUES (?, ?, ?, ?)",
          [sobreId, monto, conceptoGasto, DateTime.now().toIso8601String()]
        );
      }

      return {
        'ok': true,
        'montoAbonado': monto,
        'capitalAmortizado': double.parse(capitalAmortizadoTotal.toStringAsFixed(2)),
        'interesAhorrado': double.parse(interesAhorradoTotal.toStringAsFixed(2)),
        'excedenteCupo': double.parse(max(0.0, saldoRestante).toStringAsFixed(2)),
        'cuotasLiquidadas': cuotasLiquidadas,
        'comprasImpactadas': comprasModificadas.length,
      };
  }

  /// Registra que se pagó [monto] a una tarjeta: el dinero sale de la cuenta y
  /// las cuotas quedan pagadas. No crea un gasto: las compras ya cuentan como
  /// cuotas y se sumarían dos veces.
  ///
  /// - Si las cuotas ya se marcaron pagadas a mano estos días por el mismo valor,
  ///   solo descuenta la cuenta.
  /// - [reemplazaGastoId]: gasto que en realidad era este pago; se quita y su
  ///   salida de la cuenta pasa a ser la del pago.
  Future<Map<String, dynamic>> registrarPagoTarjeta({
    required int tarjetaId,
    required double monto,
    int? cuentaId,
    int? reemplazaGastoId,
  }) async {
    if (monto <= 0) return {'ok': false, 'error': 'El monto debe ser mayor a cero.'};
    return DatabaseService.instance.transaction((txn) async {
      final tarjeta = (await txn.query('tarjetas_credito', where: 'id = ?', whereArgs: [tarjetaId])).firstOrNull;
      if (tarjeta == null) return {'ok': false, 'error': 'Tarjeta no encontrada.'};

      final desde = DateTime.now().subtract(const Duration(days: 3)).toIso8601String();
      final repetido = await txn.rawQuery(
          "SELECT 1 FROM movimientos_cuenta WHERE ref_tabla = 'tarjetas_credito' AND ref_id = ? "
          "AND ABS(monto - ?) < 1 AND fecha >= ? LIMIT 1",
          [tarjetaId, monto, desde]);
      if (repetido.isNotEmpty) {
        return {'ok': false, 'error': 'Ya registraste este pago hace poco. Descarta este aviso.'};
      }

      // Pudo marcar a mano esta cuota y otras: basta con que algunas sumen el pago.
      final aMano = await txn.rawQuery(
          "SELECT valor_cuota FROM cuotas_amortizacion "
          "WHERE tarjeta_id = ? AND UPPER(estado) = 'PAGADA' AND fecha_pago_real >= ? "
          "ORDER BY valor_cuota DESC LIMIT 16",
          [tarjetaId, desde.substring(0, 10)]);
      final yaMarcadas = _algunasSuman([for (final q in aMano) (q['valor_cuota'] as num).toDouble()], monto);
      var cuotas = 0;
      if (!yaMarcadas) {
        final proxima = (await txn.rawQuery(
                "SELECT MIN(fecha_vencimiento) AS f FROM cuotas_amortizacion "
                "WHERE tarjeta_id = ? AND UPPER(estado) = 'PENDIENTE'",
                [tarjetaId]))
            .first['f'] as String?;
        final res =
            await _abonarATarjeta(txn, tarjetaId: tarjetaId, monto: monto, facturadoHasta: proxima, tolerancia: 1);
        cuotas = res['cuotasLiquidadas'] as int;
      }

      final movimiento = <String, dynamic>{
        'monto': monto,
        'descripcion': 'Pago ${tarjeta['nombre_tarjeta']}',
        // Ni 'notificacion' ni par: no es la mitad de una transferencia propia.
        'origen': 'pago_tarjeta',
        'ref_tabla': 'tarjetas_credito',
        'ref_id': tarjetaId,
      };
      var movido = 0;
      if (reemplazaGastoId != null) {
        await txn.update('gastos_fijos', {'activo': 0}, where: 'id = ?', whereArgs: [reemplazaGastoId]);
        movido = await txn.update('movimientos_cuenta', movimiento,
            where: "ref_tabla = 'gastos_fijos' AND ref_id = ?", whereArgs: [reemplazaGastoId]);
      }
      if (movido == 0 && cuentaId != null) {
        await txn.insert('movimientos_cuenta', {
          ...movimiento,
          'cuenta_id': cuentaId,
          'tipo': CuentasDao.gasto,
          'fecha': DateTime.now().toIso8601String(),
        });
      }
      return {'ok': true, 'cuotasLiquidadas': cuotas, 'yaMarcadas': yaMarcadas};
    });
  }

  /// ¿Algún grupo de [valores] suma [objetivo], con menos de un peso de diferencia?
  static bool _algunasSuman(List<double> valores, double objetivo, [int desde = 0]) {
    if (objetivo.abs() < 1) return true;
    if (objetivo < 0) return false;
    for (var i = desde; i < valores.length; i++) {
      if (_algunasSuman(valores, objetivo - valores[i], i + 1)) return true;
    }
    return false;
  }

  /// Pagos de tarjeta de [mes] ('yyyy-MM') por lo que salió de la cuenta, con las
  /// cuotas que saldó cada uno. Las cuotas marcadas a mano sin que saliera dinero
  /// de una cuenta van aparte, por tarjeta y día, con `sin_cuenta` = 1.
  Future<List<Map<String, dynamic>>> getPagosTarjeta(String mes) async {
    final db = DatabaseService.instance;
    final pagos = await db.query('''
      SELECT t.id AS tarjeta_id, t.nombre_tarjeta, substr(m.fecha, 1, 10) AS fecha, m.monto
      FROM movimientos_cuenta m JOIN tarjetas_credito t ON t.id = m.ref_id
      WHERE m.ref_tabla = 'tarjetas_credito' AND m.tipo = 'GASTO' ORDER BY m.fecha''');
    final dias = [
      for (final q in await db.query('''
        SELECT t.id AS tarjeta_id, t.nombre_tarjeta, substr(q.fecha_pago_real, 1, 10) AS fecha,
               SUM(q.valor_cuota) AS monto, COUNT(*) AS cuotas
        FROM cuotas_amortizacion q JOIN tarjetas_credito t ON t.id = q.tarjeta_id
        WHERE UPPER(q.estado) = 'PAGADA' AND q.fecha_pago_real IS NOT NULL AND q.valor_cuota > 0
        GROUP BY t.id, substr(q.fecha_pago_real, 1, 10)'''))
        {...q},
    ];
    final res = <Map<String, dynamic>>[];
    for (final p in pagos) {
      var cuotas = 0;
      dias.removeWhere((q) {
        final suya = q['tarjeta_id'] == p['tarjeta_id'] && esDelPago('${q['fecha']}', '${p['fecha']}');
        if (suya) cuotas += q['cuotas'] as int;
        return suya;
      });
      res.add({...p, 'cuotas': cuotas, 'sin_cuenta': 0});
    }
    res.addAll([for (final q in dias) {...q, 'sin_cuenta': 1}]);
    return [for (final r in res) if ('${r['fecha']}'.startsWith(mes)) r]
      ..sort((a, b) => '${b['fecha']}'.compareTo('${a['fecha']}'));
  }

  /// Realiza un abono libre en dinero a una compra puntual
  Future<Map<String, dynamic>> abonarACompra({
    required int tarjetaId,
    required int compraId,
    required double monto,
    int? sobreId,
    int? cuentaId,
  }) async {
    if (monto <= 0) {
      return {'ok': false, 'error': 'El monto a abonar debe ser mayor a cero.'};
    }

    return await DatabaseService.instance.transaction((txn) async {
      final cuotasPendientes = await txn.rawQuery(
        "SELECT * FROM cuotas_amortizacion WHERE compra_id = ? AND UPPER(estado) = 'PENDIENTE' ORDER BY numero_cuota ASC",
        [compraId]
      );

      if (cuotasPendientes.isEmpty) {
        return {'ok': false, 'error': 'No hay cuotas pendientes para esta compra.'};
      }

      double saldoRestante = monto;
      double capitalAmortizado = 0.0;
      double interesAhorrado = 0.0;
      int cuotasLiquidadas = 0;

      for (var c in cuotasPendientes) {
        if (saldoRestante <= 0.001) break;

        final int cuotaId = c['id'] as int;
        final double cap = (c['valor_capital'] as num?)?.toDouble() ?? 0.0;
        final double interes = (c['valor_interes'] as num?)?.toDouble() ?? 0.0;

        if (saldoRestante >= cap - 0.001) {
          await txn.rawUpdate(
            "UPDATE cuotas_amortizacion SET estado = 'PAGADA', fecha_pago_real = date('now', 'localtime') WHERE id = ?",
            [cuotaId]
          );
          capitalAmortizado += cap;
          interesAhorrado += interes;
          saldoRestante -= cap;
          cuotasLiquidadas++;
        } else {
          final abonoParcial = saldoRestante;
          final double nuevoCapitalCuota = max(0.0, cap - abonoParcial);
          final double nuevoValorCuota = nuevoCapitalCuota + interes;

          await txn.rawUpdate(
            "UPDATE cuotas_amortizacion SET valor_capital = ?, valor_cuota = ? WHERE id = ?",
            [nuevoCapitalCuota, nuevoValorCuota, cuotaId]
          );

          capitalAmortizado += abonoParcial;
          saldoRestante = 0.0;
          break;
        }
      }

      // Actualizar compra
      final compra = (await txn.rawQuery("SELECT * FROM compras_tarjeta WHERE id = ?", [compraId])).firstOrNull;
      if (compra != null) {
        final double saldoActual = (compra['saldo_capital'] as num?)?.toDouble() ?? 0.0;
        final double nuevoSaldo = max(0.0, saldoActual - capitalAmortizado);
        final int cuotaActual = (compra['cuota_actual'] as int?) ?? 1;
        final int nuevaCuotaActual = cuotaActual + cuotasLiquidadas;

        await txn.rawUpdate(
          "UPDATE compras_tarjeta SET saldo_capital = ?, cuota_actual = ?, actualizado_en = datetime('now') WHERE id = ?",
          [nuevoSaldo, nuevaCuotaActual, compraId]
        );
      }

      // Liberar cupo
      await txn.rawUpdate(
        "UPDATE tarjetas_credito SET cupo_disponible = cupo_disponible + ?, actualizado_en = datetime('now') WHERE id = ?",
        [capitalAmortizado, tarjetaId]
      );

      // Descontar sobre
      if (sobreId != null) {
        final concepto = 'Abono compra - ${compra?['descripcion'] ?? 'Tarjeta'}';
        await txn.rawInsert(
          "INSERT INTO presupuesto_sobre_gastos (sobre_id, monto, concepto, fecha) VALUES (?, ?, ?, ?)",
          [sobreId, capitalAmortizado, concepto, DateTime.now().toIso8601String()]
        );
      }

      final capitalRedondeado = double.parse(capitalAmortizado.toStringAsFixed(2));
      if (cuentaId != null && capitalRedondeado > 0) {
        await _registrarDebitoPagoTarjeta(
          txn,
          tarjetaId: tarjetaId,
          cuentaId: cuentaId,
          monto: capitalRedondeado,
        );
      }

      return {
        'ok': true,
        'montoAbonado': monto,
        'capitalAmortizado': capitalRedondeado,
        'interesAhorrado': double.parse(interesAhorrado.toStringAsFixed(2)),
        'cuotasLiquidadas': cuotasLiquidadas,
      };
    });
  }


  // ---- Ahorros ----
  Future<Map<String, dynamic>> getAhorros() async {
    final bolsillos = await DatabaseService.instance.query('SELECT * FROM bolsillos_ahorro WHERE activo = 1');
    List<Map<String, dynamic>> result = [];
    for (var b in bolsillos) {
      final aportes = await DatabaseService.instance.query(
        "SELECT * FROM aportes_ahorro WHERE bolsillo_id = ? ORDER BY fecha DESC", [b['id']]
      );
      Map<String, dynamic> bMap = Map.from(b);
      bMap['historial'] = aportes;
      result.add(bMap);
    }
    return {'ok': true, 'data': result};
  }

  Future<void> createAhorro(Map<String, dynamic> data) async {
    await DatabaseService.instance.insert('bolsillos_ahorro', {
      'nombre': data['nombre'],
      'meta_monto': data['meta_monto'],
      'monto_actual': 0,
      'fecha_meta': data['fecha_meta'],
      'color': data['color'] ?? '#4CAF50',
      'notas': data['notas'],
      'cuota_monto': data['cuota_monto'] ?? 0.0,
      'frecuencia_cuota': data['frecuencia_cuota'] ?? 'Mensual',
      'meses_meta': data['meses_meta'],
      'cuenta_id': data['cuenta_id'],
    });
  }

  Future<void> createAporte(int bolsilloId, Map<String, dynamic> data) async {
    await DatabaseService.instance.transaction((txn) async {
      final bolsillo = (await txn.query(
        'bolsillos_ahorro',
        columns: ['nombre', 'monto_actual', 'cuenta_id'],
        where: 'id = ?',
        whereArgs: [bolsilloId],
      ))
          .firstOrNull;
      if (bolsillo == null) {
        throw ArgumentError('El bolsillo de ahorro no existe.');
      }

      final monto = (data['monto'] as num?)?.toDouble() ?? 0.0;
      final montoActual = (bolsillo['monto_actual'] as num?)?.toDouble() ?? 0.0;
      if (monto < 0 && montoActual + monto < -0.005) {
        throw ArgumentError(
          'No puedes retirar más de lo disponible en el bolsillo.',
        );
      }

      final aporteId = await txn.insert('aportes_ahorro', {
        'bolsillo_id': bolsilloId,
        'monto': monto,
        'descripcion': data['descripcion'],
        'fecha': data['fecha'],
      });
      // El trigger 'trg_actualizar_monto_bolsillo' actualiza monto_actual
      // (incluidos los retiros con monto negativo).

      // Cajita virtual vinculada a cuenta: solo vive dentro de la cuenta, así
      // que no se escribe movimientos_cuenta para evitar doble conteo.
      final bolsilloCuentaId = (bolsillo['cuenta_id'] as num?)?.toInt();
      if (bolsilloCuentaId != null) return;

      // Bolsillo externo: mueve la cuenta opcionalmente indicada en [data].
      final cuentaOrigenId = (data['cuenta_id'] as num?)?.toInt();
      if (cuentaOrigenId == null || monto.abs() < 0.005) return;

      final nombre = bolsillo['nombre']?.toString() ?? 'Ahorro';
      final esRetiro = monto < 0;
      await txn.insert('movimientos_cuenta', {
        'cuenta_id': cuentaOrigenId,
        'tipo': esRetiro ? CuentasDao.transferIn : CuentasDao.transferOut,
        'monto': monto.abs(),
        'descripcion': esRetiro
            ? 'Retiro ahorro · $nombre'
            : 'Aporte ahorro · $nombre',
        'fecha': _fechaMovimiento(data['fecha']),
        'origen': 'ahorro',
        'ref_tabla': 'aportes_ahorro',
        'ref_id': aporteId,
      });
    });
  }

  Future<void> updateAhorro(int id, Map<String, dynamic> data) async {
    await DatabaseService.instance.update('bolsillos_ahorro', {
      'nombre':           data['nombre'],
      'meta_monto':       data['meta_monto'],
      'fecha_meta':       data['fecha_meta'],
      'color':            data['color'] ?? '#4CAF50',
      'notas':            data['notas'],
      'cuota_monto':      data['cuota_monto'] ?? 0.0,
      'frecuencia_cuota': data['frecuencia_cuota'] ?? 'Mensual',
      'meses_meta':       data['meses_meta'],
      if (data.containsKey('cuenta_id')) 'cuenta_id': data['cuenta_id'],
      'actualizado_en':   DateTime.now().toIso8601String(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  /// Cambia solo la cuota de la meta (la fecha y el monto no se tocan).
  Future<void> ajustarCuotaAhorro(int id, double cuota) async {
    await DatabaseService.instance.update('bolsillos_ahorro', {
      'cuota_monto': cuota,
      'actualizado_en': DateTime.now().toIso8601String(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteAhorro(int id) async {
    await DatabaseService.instance.update('bolsillos_ahorro', {'activo': 0}, where: 'id = ?', whereArgs: [id]);
  }

  // ---- Suscripciones ----
  Future<List<Map<String, dynamic>>> getSuscripciones({bool soloActivas = true}) async {
    final where = soloActivas ? 'WHERE activa = 1' : '';
    return await DatabaseService.instance.query(
      'SELECT * FROM suscripciones $where ORDER BY dia_cobro ASC',
    );
  }

  Future<void> createSuscripcion(Map<String, dynamic> data) async {
    await DatabaseService.instance.insert('suscripciones', {
      'nombre':            data['nombre'],
      'monto':             data['monto'],
      'dia_cobro':         data['dia_cobro'] ?? 1,
      'frecuencia':        data['frecuencia'] ?? 'Mensual',
      'recordatorio_dias': data['recordatorio_dias'] ?? 1,
      'color':             data['color'] ?? '#4F46E5',
      'notas':             data['notas'],
      'tarjeta_id':        data['tarjeta_id'],
      'fecha_fin_promo':   data['fecha_fin_promo'],
      'monto_futuro':      data['monto_futuro'],
    });
  }

  Future<void> updateSuscripcion(int id, Map<String, dynamic> data) async {
    await DatabaseService.instance.update('suscripciones', {
      'nombre':            data['nombre'],
      'monto':             data['monto'],
      'dia_cobro':         data['dia_cobro'] ?? 1,
      'frecuencia':        data['frecuencia'] ?? 'Mensual',
      'recordatorio_dias': data['recordatorio_dias'] ?? 1,
      'color':             data['color'] ?? '#4F46E5',
      'notas':             data['notas'],
      'tarjeta_id':        data['tarjeta_id'],
      for (final campo in ['fecha_fin_promo', 'monto_futuro'])
        if (data.containsKey(campo)) campo: data[campo],
      'actualizado_en':    DateTime.now().toIso8601String(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteSuscripcion(int id) async {
    await DatabaseService.instance.update('suscripciones', {'activa': 0}, where: 'id = ?', whereArgs: [id]);
  }

  /// Marca la suscripción como cobrada. Si se paga con tarjeta, registra el cobro
  /// como compra a 1 cuota en esa tarjeta (una sola vez por mes): así sube la deuda
  /// y la cuota aparece en el mes en que se paga el extracto.
  Future<void> registrarCobroSuscripcion(int id) async {
    final hoy = DateTime.now();
    final fecha = hoy.toIso8601String().split('T')[0];
    final sub = await DatabaseService.instance.getOne('SELECT * FROM suscripciones WHERE id = ?', [id]);
    final tarjetaId = sub?['tarjeta_id'] as int?;
    if (sub != null && tarjetaId != null) {
      final mes = fecha.substring(0, 7);
      final desc = 'Suscripción ${sub['nombre']} $mes';
      final ya = await DatabaseService.instance.query(
        'SELECT id FROM compras_tarjeta WHERE tarjeta_id = ? AND descripcion = ?', [tarjetaId, desc]);
      if (ya.isEmpty) {
        final r = await createCompra(tarjetaId, {
          'descripcion': desc,
          'comercio': sub['nombre'],
          'monto_total': (sub['monto'] as num).toDouble(),
          'num_cuotas': 1,
          'tasa_ingresada': 0.0,
          'tipo_tasa': 'MENSUAL',
          'fecha_compra': fecha,
          'es_avance': false,
          'categoria_id': TransactionClassifier.suggestCategoryId(sub['nombre'] as String? ?? ''),
          'notas': 'Cobro de suscripción',
        });
        if (r['ok'] != true) throw Exception(r['error'] ?? 'No se pudo cargar a la tarjeta');
      }
    }
    await DatabaseService.instance.update('suscripciones', {
      'fecha_ultimo_cobro': fecha,
      'actualizado_en':     hoy.toIso8601String(),
    }, where: 'id = ?', whereArgs: [id]);
  }

  // ---- Cuentas por Cobrar ----

  Future<Map<String, dynamic>> getCuentasCobrar() async {
    // La actualización de MORA la hacemos en la consulta local también
    await DatabaseService.instance.execute(
      "UPDATE cuentas_cobrar SET estado = 'MORA' WHERE estado = 'AL_DIA' AND saldo_pendiente > 0 AND date(fecha_primer_vencimiento) < date('now')"
    );
    final rows = await DatabaseService.instance.query(
      "SELECT * FROM cuentas_cobrar ORDER BY saldo_pendiente DESC, estado DESC"
    );
    return {'ok': true, 'data': rows};
  }

  Future<void> createCuentaCobrar(Map<String, dynamic> data) async {
    await DatabaseService.instance.insert('cuentas_cobrar', {
      'nombre_deudor': data['nombre_deudor'],
      'telefono': data['telefono'],
      'monto_total': data['monto_total'],
      'saldo_pendiente': data['monto_total'],
      'modalidad': data['modalidad'] ?? 'CUOTAS',
      'num_cuotas': data['num_cuotas'] ?? 1,
      'valor_cuota': data['valor_cuota'],
      'fecha_primer_vencimiento': data['fecha_primer_vencimiento'],
      'periodicidad': data['periodicidad'] ?? 'MENSUAL',
      'notas': data['notas']
    });
  }

  Future<void> updateCuentaCobrar(int id, Map<String, dynamic> data) async {
    await DatabaseService.instance.transaction((txn) async {
      final anterior = (await txn.rawQuery('SELECT monto_total, saldo_pendiente, estado FROM cuentas_cobrar WHERE id = ?', [id])).firstOrNull;
      double nuevoMontoTotal = (data['monto_total'] as num).toDouble();
      double nuevoSaldo = nuevoMontoTotal;
      String? nuevoEstado;

      if (anterior != null) {
        double montoTotalAnterior = (anterior['monto_total'] as num).toDouble();
        double saldoPendienteAnterior = (anterior['saldo_pendiente'] as num).toDouble();
        double diff = nuevoMontoTotal - montoTotalAnterior;
        nuevoSaldo = (saldoPendienteAnterior + diff).clamp(0.0, double.infinity);
        String estadoAnterior = anterior['estado']?.toString() ?? 'AL_DIA';
        if (nuevoSaldo > 0 && estadoAnterior == 'CANCELADO') {
          nuevoEstado = 'AL_DIA';
        } else if (nuevoSaldo == 0) {
          nuevoEstado = 'CANCELADO';
        }
      }

      final Map<String, dynamic> updateValues = {
        'nombre_deudor': data['nombre_deudor'],
        'telefono': data['telefono'],
        'monto_total': nuevoMontoTotal,
        'saldo_pendiente': nuevoSaldo,
        'modalidad': data['modalidad'] ?? 'CUOTAS',
        'num_cuotas': data['num_cuotas'] ?? 1,
        'fecha_primer_vencimiento': data['fecha_primer_vencimiento'],
        'notas': data['notas'],
        'actualizado_en': DateTime.now().toIso8601String(),
      };
      if (nuevoEstado != null) {
        updateValues['estado'] = nuevoEstado;
      }

      await txn.update('cuentas_cobrar', updateValues, where: 'id = ?', whereArgs: [id]);
    });
  }

  Future<void> registrarPago(int cuentaId, Map<String, dynamic> data) async {
    await DatabaseService.instance.transaction((txn) async {
      final pagoId = await txn.insert('pagos_cuenta_cobrar', {
        'cuenta_id': cuentaId,
        'monto_pagado': data['monto_pagado'],
        'fecha_pago': data['fecha_pago'],
        'notas': data['notas']
      });
      // The trigger 'trg_actualizar_saldo_cuenta' will update saldo_pendiente and estado
      final cuentaDestinoId = data['cuenta_id'] as int?;
      final monto = (data['monto_pagado'] as num?)?.toDouble() ?? 0.0;
      if (cuentaDestinoId != null && monto > 0) {
        final cc = (await txn.query(
          'cuentas_cobrar',
          columns: ['nombre_deudor'],
          where: 'id = ?',
          whereArgs: [cuentaId],
        ))
            .firstOrNull;
        final nombreDeudor = cc?['nombre_deudor']?.toString() ?? 'Deudor';
        await txn.insert('movimientos_cuenta', {
          'cuenta_id': cuentaDestinoId,
          'tipo': CuentasDao.transferIn,
          'monto': monto,
          'descripcion': 'Cobro · $nombreDeudor',
          'fecha': _fechaMovimiento(data['fecha_pago']),
          'origen': 'cuenta_cobrar',
          'ref_tabla': 'pagos_cuenta_cobrar',
          'ref_id': pagoId,
        });
      }
    });
  }

  // ---- Health check ----
  Future<bool> checkHealth() async {
    return true; // Always healthy if local
  }
}
