import 'package:sqflite/sqflite.dart';

import '../balance_mes.dart';
import '../database_service.dart';
import '../reglas_mes.dart';

/// Cuentas de dinero del usuario (Bancolombia, Nequi, efectivo...) con su saldo.
/// saldo = saldo_inicial + sum(movimientos firmados). Las transferencias entre
/// cuentas propias NO son ingreso ni gasto: solo mueven saldo entre cuentas.
class CuentasDao {
  static const ingreso = 'INGRESO';
  static const gasto = 'GASTO';
  static const transferIn = 'TRANSFER_IN';
  static const transferOut = 'TRANSFER_OUT';
  static const ajuste = 'AJUSTE'; // monto con signo

  static const _packageToKey = {
    'com.nu.production': 'nu',
    'com.nequi.MobileApp': 'nequi',
    'com.nequi.mobilebanking': 'nequi',
    'co.com.bancolombia.personas.superapp': 'bancolombia',
    'com.todo1.mobile': 'bancolombia',
    'com.bancolombia.smv': 'bancolombia',
    'co.com.davivienda.mobileapp': 'davivienda',
    'com.grability.rappi': 'rappi',
  };

  static DatabaseService get _db => DatabaseService.instance;

  /// Cuentas activas con su saldo calculado.
  static Future<List<Map<String, dynamic>>> cuentasConSaldo() async {
    return _db.query('''
      SELECT c.*, c.saldo_inicial + COALESCE((
        SELECT SUM(CASE WHEN m.tipo IN ('INGRESO','TRANSFER_IN','AJUSTE') THEN m.monto ELSE -m.monto END)
        FROM movimientos_cuenta m WHERE m.cuenta_id = c.id), 0) AS saldo
      FROM cuentas c WHERE c.activa = 1 ORDER BY c.id''');
  }

  static Future<int> crearCuenta(String nombre, double saldo, {String? clave, String tipo = 'debito', String color = '#1D4ED8'}) {
    return _db.insert('cuentas', {
      'nombre': nombre,
      'banco_clave': clave ?? nombre.toLowerCase().trim(),
      'tipo': tipo,
      'saldo_inicial': saldo,
      'color': color,
    });
  }

  static Future<void> archivarCuenta(int id) =>
      _db.update('cuentas', {'activa': 0}, where: 'id = ?', whereArgs: [id]);

  /// Marca o desmarca si una cuenta está exenta del GMF (4x1000).
  static Future<void> actualizarExentaGmf(int cuentaId, bool exenta) =>
      _db.update(
        'cuentas',
        {'exenta_gmf': exenta ? 1 : 0},
        where: 'id = ?',
        whereArgs: [cuentaId],
      );

  /// Cuenta sugerida según la app que generó la notificación.
  static Future<int?> cuentaPorPaquete(String? pkg) async {
    final key = _packageToKey[pkg ?? ''];
    if (key == null) return null;
    final r = await _db.query('SELECT id FROM cuentas WHERE activa = 1 AND banco_clave = ? LIMIT 1', [key]);
    return r.isEmpty ? null : r.first['id'] as int;
  }

  static String _ahora() => DateTime.now().toIso8601String();

  static Future<int> registrarMovimiento({
    required int cuentaId,
    required String tipo,
    required double monto,
    String? descripcion,
    String origen = 'manual',
    String? refTabla,
    int? refId,
  }) {
    return _db.insert('movimientos_cuenta', {
      'cuenta_id': cuentaId, 'tipo': tipo, 'monto': monto, 'descripcion': descripcion,
      'fecha': _ahora(), 'origen': origen, 'ref_tabla': refTabla, 'ref_id': refId,
    });
  }

  /// Cuenta a la que está asociado un ingreso (aunque esté archivada), o null.
  static Future<Map<String, dynamic>?> cuentaDeIngreso(int ingresoId) {
    return _db.getOne('''
      SELECT c.* FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.ref_tabla = 'ingresos' AND m.ref_id = ? LIMIT 1''', [ingresoId]);
  }

  /// Cuenta de la que salió un gasto en [mes] ('yyyy-MM'), o null.
  static Future<Map<String, dynamic>?> cuentaDeGasto(int gastoId, String mes) {
    return _db.getOne('''
      SELECT c.* FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.ref_tabla = 'gastos_fijos' AND m.ref_id = ? AND substr(m.fecha, 1, 7) = ? LIMIT 1''', [gastoId, mes]);
  }

  /// Deja el saldo de acuerdo con el ingreso: crea, corrige o quita (si
  /// [cuentaId] es null) su único movimiento. Recibe la transacción que guarda
  /// el ingreso para que nunca quede uno sin el otro.
  static Future<void> sincronizarIngreso(
    DatabaseExecutor txn,
    int ingresoId, {
    required int? cuentaId,
    required double monto,
    required String fecha,
    String? descripcion,
  }) =>
      _sincronizar(txn, 'ingresos', ingresoId, ingreso,
          cuentaId: cuentaId, monto: monto, fecha: fecha, descripcion: descripcion);

  /// Igual que [sincronizarIngreso] para un gasto. Un gasto fijo tiene un
  /// movimiento por mes: solo se toca el del mes de [fecha].
  static Future<void> sincronizarGasto(
    DatabaseExecutor txn,
    int gastoId, {
    required int? cuentaId,
    required double monto,
    required String fecha,
    String? descripcion,
    bool esFijo = false,
  }) =>
      _sincronizar(txn, 'gastos_fijos', gastoId, gasto,
          cuentaId: cuentaId, monto: monto, fecha: fecha, descripcion: descripcion, soloMes: esFijo);

  static Future<void> _sincronizar(
    DatabaseExecutor txn,
    String tabla,
    int id,
    String tipo, {
    required int? cuentaId,
    required double monto,
    required String fecha,
    String? descripcion,
    bool soloMes = false,
  }) async {
    final filtro = 'ref_tabla = ? AND ref_id = ?${soloMes ? ' AND substr(fecha, 1, 7) = ?' : ''}';
    final args = [tabla, id, if (soloMes) fecha.substring(0, 7)];
    if (cuentaId == null) {
      await txn.delete('movimientos_cuenta', where: filtro, whereArgs: args);
      return;
    }
    final previos = await txn.query('movimientos_cuenta', where: filtro, whereArgs: args, limit: 1);
    final valores = {
      'cuenta_id': cuentaId,
      'monto': monto,
      'descripcion': descripcion,
      'fecha': _conHora(fecha, previos.isEmpty ? null : previos.first['fecha'] as String),
    };
    if (previos.isEmpty) {
      await txn.insert('movimientos_cuenta', {...valores, 'tipo': tipo, 'origen': 'manual', 'ref_tabla': tabla, 'ref_id': id});
    } else {
      await txn.update('movimientos_cuenta', valores, where: 'id = ?', whereArgs: [previos.first['id']]);
    }
  }

  /// `movimientos_cuenta.fecha` lleva hora y los registros solo día: se conserva
  /// la hora ya guardada y, si es de otro día, se usa el mediodía.
  static String _conHora(String fecha, [String? previa]) {
    final ahora = _ahora();
    final base = previa ?? ahora;
    final dia = DateTime.tryParse(fecha);
    if (dia == null || base.startsWith(fecha)) return base;
    return ahora.startsWith(fecha) ? ahora : DateTime(dia.year, dia.month, dia.day, 12).toIso8601String();
  }

  static Future<List<Map<String, dynamic>>> movimientos(int cuentaId, {int limite = 100}) {
    return _db.query(
      'SELECT * FROM movimientos_cuenta WHERE cuenta_id = ? ORDER BY fecha DESC, id DESC LIMIT ?',
      [cuentaId, limite]);
  }

  /// ¿Es la primera vez que se dice cuánto hay en la cuenta? Entonces la
  /// diferencia es el saldo inicial, no dinero que entró o salió.
  static Future<bool> sinEstrenar(int cuentaId) async {
    final r = await _db.query('''
      SELECT 1 FROM cuentas c WHERE c.id = ? AND c.saldo_inicial = 0
        AND NOT EXISTS (SELECT 1 FROM movimientos_cuenta m WHERE m.cuenta_id = c.id)''', [cuentaId]);
    return r.isNotEmpty;
  }

  /// Gastos (o ingresos, si [entrada]) ya registrados que no movieron ninguna
  /// cuenta y podrían explicar una corrección de saldo hecha el día [fecha].
  static Future<List<Map<String, dynamic>>> sinCuenta({required bool entrada, required String fecha}) async {
    final desde = await BalanceMes.inicioRegistro();
    if (desde == null) return const [];
    final dia = fecha.substring(0, 10), mes = fecha.substring(0, 7);
    if (entrada) {
      return _db.query('''
        SELECT i.id, i.descripcion AS nombre, i.monto, substr(i.fecha, 1, 10) AS fecha FROM ingresos i
        WHERE substr(i.fecha, 1, 7) = ? AND substr(i.fecha, 1, 10) BETWEEN ? AND ?
          AND NOT EXISTS (SELECT 1 FROM movimientos_cuenta m WHERE m.ref_tabla = 'ingresos' AND m.ref_id = i.id)
        ORDER BY i.fecha DESC''', [mes, desde, dia]);
    }
    return _db.query('''
      SELECT g.id, g.nombre, g.monto, g.fecha_ultimo_pago AS fecha FROM gastos_fijos g
      WHERE ${ReglasMes.gastos('g.')} AND NOT ${ReglasMes.conTarjeta('g.')}
        AND substr(g.fecha_ultimo_pago, 1, 7) = ? AND substr(g.fecha_ultimo_pago, 1, 10) BETWEEN ? AND ?
        AND NOT EXISTS (SELECT 1 FROM movimientos_cuenta m WHERE m.ref_tabla = 'gastos_fijos' AND m.ref_id = g.id
                        AND substr(m.fecha, 1, 7) = ?)
      ORDER BY g.fecha_ultimo_pago DESC''', [mes, mes, mes, desde, dia, mes]);
  }

  /// Guarda una [diferencia] de saldo (con signo) como lo que fue:
  ///
  /// - [incluidos]: ids de [sinCuenta]; solo les faltaba la cuenta.
  /// - [otraCuentaId]: el resto se movió a (o vino de) esa cuenta propia.
  /// - Si no, el resto queda como gasto o ingreso «Sin identificar».
  ///
  /// [ajusteId]: corrección antigua que se reemplaza, con su fecha.
  static Future<void> registrarDiferencia({
    required int cuentaId,
    required double diferencia,
    List<int> incluidos = const [],
    int? otraCuentaId,
    int? ajusteId,
  }) async {
    if (diferencia.abs() < 0.005) return;
    final entrada = diferencia > 0;
    final signo = entrada ? 1 : -1;
    final tabla = entrada ? 'ingresos' : 'gastos_fijos';
    await _db.transaction((txn) async {
      var fecha = _ahora();
      if (ajusteId != null) {
        final ajuste = await txn.query('movimientos_cuenta', where: "id = ? AND tipo = 'AJUSTE'", whereArgs: [ajusteId]);
        if (ajuste.isEmpty) return;
        fecha = ajuste.first['fecha'] as String;
        await txn.delete('movimientos_cuenta', where: 'id = ?', whereArgs: [ajusteId]);
      }
      Future<int> mover(int cuenta, String tipo, double monto, String descripcion, {String? ref, int? refId, String? cuando}) =>
          txn.insert('movimientos_cuenta', {
            'cuenta_id': cuenta, 'tipo': tipo, 'monto': monto, 'descripcion': descripcion,
            'fecha': cuando ?? fecha, 'origen': 'correccion', 'ref_tabla': ref, 'ref_id': refId,
          });

      var resto = diferencia.abs();
      for (final id in incluidos) {
        final r = (await txn.query(tabla, where: 'id = ?', whereArgs: [id])).first;
        final monto = (r['monto'] as num).toDouble();
        final dia = '${r[entrada ? 'fecha' : 'fecha_ultimo_pago']}';
        await mover(cuentaId, entrada ? ingreso : gasto, monto, '${r[entrada ? 'descripcion' : 'nombre']}',
            ref: tabla, refId: id, cuando: _conHora(dia, fecha));
        resto -= monto;
      }
      if (resto.abs() < 0.005) return;
      // Centavos, o un registro que se pasa por menos de un peso.
      if (resto < 1) {
        await mover(cuentaId, ajuste, signo * resto, 'Ajuste de centavos');
        return;
      }
      if (otraCuentaId != null) {
        const texto = 'Transferencia entre mis cuentas';
        final a = await mover(cuentaId, entrada ? transferIn : transferOut, resto, texto);
        final b = await mover(otraCuentaId, entrada ? transferOut : transferIn, resto, texto);
        await txn.update('movimientos_cuenta', {'par_id': b}, where: 'id = ?', whereArgs: [a]);
        await txn.update('movimientos_cuenta', {'par_id': a}, where: 'id = ?', whereArgs: [b]);
        return;
      }
      final cuenta = (await txn.query('cuentas', where: 'id = ?', whereArgs: [cuentaId])).first['nombre'];
      final categoria = (await txn.rawQuery(
              "SELECT id FROM ${entrada ? 'categorias_ingreso' : 'categorias_gasto'} "
              "WHERE activa = 1 ORDER BY nombre LIKE 'Otro%' DESC, id LIMIT 1"))
          .first['id'];
      final dia = fecha.substring(0, 10);
      final comunes = {
        'categoria_id': categoria, 'monto': resto, 'es_fijo': 0,
        'mes_referencia': dia.substring(0, 7), 'notas': 'Corrección de saldo · $cuenta',
      };
      final id = await txn.insert(tabla, {
        ...comunes,
        if (entrada) ...{'descripcion': sinIdentificar, 'fecha': dia}
        else ...{'nombre': sinIdentificar, 'dia_pago': int.parse(dia.substring(8)), 'fecha_ultimo_pago': dia},
      });
      await mover(cuentaId, entrada ? ingreso : gasto, resto, sinIdentificar, ref: tabla, refId: id);
    });
  }

  /// Fija el saldo real de la cuenta. Ver [registrarDiferencia].
  static Future<void> corregirSaldo(int cuentaId, double saldoReal, {List<int> incluidos = const [], int? otraCuentaId}) async {
    final c = (await cuentasConSaldo()).firstWhere((e) => e['id'] == cuentaId);
    final diferencia = saldoReal - (c['saldo'] as num).toDouble();
    if (diferencia.abs() < 0.005) return;
    if (await sinEstrenar(cuentaId)) {
      await registrarMovimiento(cuentaId: cuentaId, tipo: ajuste, monto: diferencia, descripcion: 'Saldo inicial');
      return;
    }
    await registrarDiferencia(
        cuentaId: cuentaId, diferencia: diferencia, incluidos: incluidos, otraCuentaId: otraCuentaId);
  }

  /// «Sin identificar» de esta cuenta por el mismo monto en los últimos días: el
  /// aviso que llega ahora dice qué era.
  static Future<Map<String, dynamic>?> buscarSinIdentificar({
    required int? cuentaId,
    required bool entrada,
    required double monto,
    int dias = 7,
  }) async {
    final tabla = entrada ? 'ingresos' : 'gastos_fijos';
    final desde = DateTime.now().subtract(Duration(days: dias)).toIso8601String();
    final r = await _db.query('''
      SELECT r.id, r.monto, m.fecha FROM $tabla r
      JOIN movimientos_cuenta m ON m.ref_tabla = '$tabla' AND m.ref_id = r.id
      WHERE r.${entrada ? 'descripcion' : 'nombre'} = ? ${entrada ? '' : 'AND r.activo = 1'}
        AND m.cuenta_id = ? AND ABS(r.monto - ?) < 1 AND m.fecha >= ?
      ORDER BY m.fecha DESC LIMIT 1''', [sinIdentificar, cuentaId, monto, desde]);
    return r.isEmpty ? null : r.first;
  }

  /// Pone nombre a un registro «Sin identificar» sin volver a mover el saldo.
  static Future<void> identificar(int id, {required bool entrada, required String nombre, required int categoriaId, String? notas}) =>
      _db.transaction((txn) async {
        final tabla = entrada ? 'ingresos' : 'gastos_fijos';
        await txn.update(tabla, {entrada ? 'descripcion' : 'nombre': nombre, 'categoria_id': categoriaId, 'notas': notas},
            where: 'id = ?', whereArgs: [id]);
        await txn.update('movimientos_cuenta', {'descripcion': nombre},
            where: 'ref_tabla = ? AND ref_id = ?', whereArgs: [tabla, id]);
      });

  /// Transferencia manual entre dos cuentas propias.
  static Future<void> transferir(int origen, int destino, double monto, {String? nota}) async {
    final out = await registrarMovimiento(cuentaId: origen, tipo: transferOut, monto: monto, descripcion: nota ?? 'Transferencia');
    final inn = await registrarMovimiento(cuentaId: destino, tipo: transferIn, monto: monto, descripcion: nota ?? 'Transferencia');
    await _db.update('movimientos_cuenta', {'par_id': inn}, where: 'id = ?', whereArgs: [out]);
    await _db.update('movimientos_cuenta', {'par_id': out}, where: 'id = ?', whereArgs: [inn]);
  }

  /// Gasto/ingreso auto-detectado con el mismo monto en las últimas horas: probablemente
  /// la misma compra avisada por dos vías (SMS del banco y Google Pay).
  static Future<Map<String, dynamic>?> buscarDuplicadoAuto({
    required bool esIngreso,
    required double monto,
    int ventanaHoras = 3,
  }) async {
    final tabla = esIngreso ? 'ingresos' : 'gastos_fijos';
    final nombre = esIngreso ? 'descripcion' : 'nombre';
    final r = await _db.query('''
      SELECT id, $nombre AS nombre, monto, notas, creado_en FROM $tabla
      WHERE notas LIKE 'Auto-detectado%' AND ABS(monto - ?) < 0.5
        AND creado_en >= datetime('now', ?)
      ORDER BY id DESC LIMIT 1''', [monto, '-$ventanaHoras hours']);
    return r.isEmpty ? null : r.first;
  }

  /// Transferencia propia ya guardada en esta cuenta por el mismo monto: el aviso
  /// que llega después (el de la otra app) no es un gasto ni un ingreso nuevo.
  static Future<Map<String, dynamic>?> buscarTransferenciaHecha({
    required int? cuentaId,
    required bool entrada,
    required double monto,
    int ventanaHoras = 3,
  }) async {
    final desde = DateTime.now().subtract(Duration(hours: ventanaHoras)).toIso8601String();
    final r = await _db.query('''
      SELECT m.id, m.descripcion AS nombre, m.monto, c.nombre AS notas
      FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.cuenta_id = ? AND m.tipo = ? AND ABS(m.monto - ?) < 1 AND m.fecha >= ?
      ORDER BY m.id DESC LIMIT 1''', [cuentaId, entrada ? transferIn : transferOut, monto, desde]);
    return r.isEmpty ? null : r.first;
  }

  /// Busca un movimiento reciente, de otra cuenta y sin emparejar, que podría ser
  /// la otra mitad de una transferencia entre cuentas propias.
  /// [nuevoEsIngreso]: el movimiento nuevo es una entrada, se busca una salida (GASTO) previa.
  static Future<Map<String, dynamic>?> buscarParTransferencia({
    required bool nuevoEsIngreso,
    required double monto,
    int? cuentaNuevaId,
    int ventanaMinutos = 60,
  }) async {
    final tipoBuscado = nuevoEsIngreso ? gasto : ingreso;
    final desde = DateTime.now().subtract(Duration(minutes: ventanaMinutos)).toIso8601String();
    final r = await _db.query('''
      SELECT m.*, c.nombre AS cuenta_nombre FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.tipo = ? AND m.origen = 'notificacion' AND m.par_id IS NULL
        AND ABS(m.monto - ?) < 0.5 AND m.fecha >= ? AND (? IS NULL OR m.cuenta_id != ?)
      ORDER BY m.fecha DESC LIMIT 1''', [tipoBuscado, monto, desde, cuentaNuevaId, cuentaNuevaId]);
    return r.isEmpty ? null : r.first;
  }

  /// Convierte un ingreso/gasto ya guardado en transferencia: borra su registro de
  /// ingresos/gastos (no cuenta como ingreso ni gasto real) y empareja ambos lados.
  static Future<void> convertirEnTransferencia({
    required Map<String, dynamic> previo,
    required int cuentaNuevaId,
    required bool nuevoEsIngreso,
    required double monto,
    String? descripcion,
  }) async {
    final refTabla = previo['ref_tabla'] as String?;
    final refId = previo['ref_id'] as int?;
    if (refTabla != null && refId != null && (refTabla == 'ingresos' || refTabla == 'gastos_fijos')) {
      await _db.delete(refTabla, where: 'id = ?', whereArgs: [refId]);
    }
    final nuevo = await registrarMovimiento(
      cuentaId: cuentaNuevaId,
      tipo: nuevoEsIngreso ? transferIn : transferOut,
      monto: monto,
      descripcion: descripcion ?? 'Transferencia entre mis cuentas',
      origen: 'notificacion',
    );
    await _db.update('movimientos_cuenta', {
      'tipo': nuevoEsIngreso ? transferOut : transferIn,
      'ref_tabla': null, 'ref_id': null, 'par_id': nuevo,
    }, where: 'id = ?', whereArgs: [previo['id']]);
    await _db.update('movimientos_cuenta', {'par_id': previo['id']}, where: 'id = ?', whereArgs: [nuevo]);
  }
}
