import 'dart:math' as math;

import 'package:sqflite/sqflite.dart' show DatabaseExecutor;

import 'balance_mes.dart';
import 'dao/cuentas_dao.dart';
import 'dao/reglas_comercio_dao.dart';
import 'database_service.dart';

/// Tipo de movimiento pendiente por aclarar en la bandeja de conciliación.
enum TipoPendienteAclarar { gasto, ingreso, ajuste }

/// Movimiento pendiente por identificar, dividir, marcar como 4×1000 o absorber.
class ItemPorAclarar {
  final int id;
  final TipoPendienteAclarar tipo;
  final double monto;
  final String descripcion;
  final String fecha;
  final String mesReferencia;
  final int? cuentaId;
  final String? cuentaNombre;
  final bool exentaGmf;
  final int? movimientoId;
  final int? categoriaId;
  final String? notas;
  final double salidasRecientes;
  final bool posibleGmf;

  const ItemPorAclarar({
    required this.id,
    required this.tipo,
    required this.monto,
    required this.descripcion,
    required this.fecha,
    required this.mesReferencia,
    this.cuentaId,
    this.cuentaNombre,
    this.exentaGmf = true,
    this.movimientoId,
    this.categoriaId,
    this.notas,
    this.salidasRecientes = 0,
    this.posibleGmf = false,
  });

  bool get esMicroAjuste => monto.abs() < ConciliacionService.umbralMicroAjusteCop;

  bool get esSalida =>
      tipo == TipoPendienteAclarar.gasto ||
      (tipo == TipoPendienteAclarar.ajuste && monto < 0);

  bool get puedeDividir =>
      tipo != TipoPendienteAclarar.ajuste &&
      movimientoId != null &&
      cuentaId != null &&
      monto > 0;
}

/// Una parte hija resultante de dividir (Split) un movimiento en 2+ registros.
class ParteSplit {
  final String nombre;
  final double monto;
  final int? categoriaId;
  final int esFijo;

  const ParteSplit({
    required this.nombre,
    required this.monto,
    this.categoriaId,
    this.esFijo = 0,
  });
}

/// Lógica de conciliación bancaria: bandeja "Por aclarar", etiquetado con reglas
/// aprendidas, división exacta (Split), detección de 4×1000 (GMF) y absorción
/// de micro-ajustes (< $500) sin distorsionar gráficas ni saldos.
class ConciliacionService {
  ConciliacionService._();
  static final ConciliacionService instance = ConciliacionService._();

  static const double toleranciaSplitCop = 0.5;
  static const double umbralMicroAjusteCop = 500.0;
  static const double tasaGmf = 0.004;
  static const String descAjusteMicro = 'Ajuste bancario / centavos';
  static const String descAjusteCentavos = 'Ajuste de centavos';
  static const String nombreGmf = 'Impuesto 4×1000 (GMF)';

  DatabaseService get _db => DatabaseService.instance;

  /// Determina si [monto] coincide con el 4×1000 (0.4%) de [salidasRecientes]
  /// en una cuenta gravada (`!exentaGmf`), con margen de ±15% o ±50 COP.
  static bool esPosibleGmf({
    required double monto,
    required bool exentaGmf,
    required double salidasRecientes,
  }) {
    if (exentaGmf || salidasRecientes <= 0 || monto <= 0) return false;
    final esperado = salidasRecientes * tasaGmf;
    final margen = math.max(50.0, esperado * 0.15);
    return (monto - esperado).abs() <= margen;
  }

  /// Lista todos los movimientos pendientes por aclarar:
  /// - Gastos `"Sin identificar"` (`activo = 1`) vinculados a `movimientos_cuenta`.
  /// - Ingresos `"Sin identificar"` vinculados a `movimientos_cuenta`.
  /// - Movimientos `AJUSTE` sin aclarar (excluyendo `'Saldo inicial'` y ajustes
  ///   de centavos ya absorbidos).
  Future<List<ItemPorAclarar>> obtenerPendientes() async {
    final gastosRows = await _db.query('''
      SELECT
        g.id,
        g.nombre AS descripcion,
        g.monto,
        g.categoria_id,
        g.mes_referencia,
        g.notas,
        m.id AS mov_id,
        m.cuenta_id,
        m.fecha AS mov_fecha,
        c.nombre AS cuenta_nombre,
        COALESCE(c.exenta_gmf, 1) AS exenta_gmf
      FROM gastos_fijos g
      JOIN movimientos_cuenta m
        ON m.ref_tabla = 'gastos_fijos' AND m.ref_id = g.id
      LEFT JOIN cuentas c ON c.id = m.cuenta_id
      WHERE g.activo = 1 AND g.nombre = ?
      ORDER BY m.fecha DESC, g.id DESC
    ''', [sinIdentificar]);

    final ingresosRows = await _db.query('''
      SELECT
        i.id,
        i.descripcion,
        i.monto,
        i.categoria_id,
        COALESCE(NULLIF(i.mes_referencia, ''), substr(i.fecha, 1, 7)) AS mes_referencia,
        i.notas,
        m.id AS mov_id,
        m.cuenta_id,
        m.fecha AS mov_fecha,
        c.nombre AS cuenta_nombre,
        COALESCE(c.exenta_gmf, 1) AS exenta_gmf
      FROM ingresos i
      JOIN movimientos_cuenta m
        ON m.ref_tabla = 'ingresos' AND m.ref_id = i.id
      LEFT JOIN cuentas c ON c.id = m.cuenta_id
      WHERE i.descripcion = ?
      ORDER BY m.fecha DESC, i.id DESC
    ''', [sinIdentificar]);

    final ajustesRows = await _db.query('''
      SELECT
        m.id,
        m.descripcion,
        m.monto,
        m.cuenta_id,
        m.fecha AS mov_fecha,
        c.nombre AS cuenta_nombre,
        COALESCE(c.exenta_gmf, 1) AS exenta_gmf
      FROM movimientos_cuenta m
      LEFT JOIN cuentas c ON c.id = m.cuenta_id
      WHERE m.tipo = ?
        AND COALESCE(m.descripcion, '') != 'Saldo inicial'
        AND COALESCE(m.descripcion, '') != ?
        AND COALESCE(m.descripcion, '') != ?
        AND COALESCE(m.origen, '') != 'micro_ajuste'
      ORDER BY m.fecha DESC, m.id DESC
    ''', [CuentasDao.ajuste, descAjusteMicro, descAjusteCentavos]);

    final items = <ItemPorAclarar>[];

    for (final r in gastosRows) {
      final fecha = '${r['mov_fecha'] ?? ''}';
      final dia = _soloFecha(fecha);
      final mesRef = '${r['mes_referencia'] ?? ''}'.isNotEmpty
          ? '${r['mes_referencia']}'
          : _mesDeFecha(dia);
      final cuentaId = (r['cuenta_id'] as num?)?.toInt();
      final movId = (r['mov_id'] as num?)?.toInt();
      final monto = (r['monto'] as num).toDouble();
      final exentaGmf = (r['exenta_gmf'] as num? ?? 1).toInt() != 0;
      final gmfInfo = await _evaluarGmf(
        cuentaId: cuentaId,
        movIdExcluir: movId,
        fechaIso: dia,
        monto: monto,
        exentaGmf: exentaGmf,
      );
      items.add(ItemPorAclarar(
        id: (r['id'] as num).toInt(),
        tipo: TipoPendienteAclarar.gasto,
        monto: monto,
        descripcion: '${r['descripcion'] ?? sinIdentificar}',
        fecha: dia,
        mesReferencia: mesRef,
        cuentaId: cuentaId,
        cuentaNombre: r['cuenta_nombre'] as String?,
        exentaGmf: exentaGmf,
        movimientoId: movId,
        categoriaId: (r['categoria_id'] as num?)?.toInt(),
        notas: r['notas'] as String?,
        salidasRecientes: gmfInfo.salidasBase,
        posibleGmf: gmfInfo.coincide,
      ));
    }

    for (final r in ingresosRows) {
      final fecha = '${r['mov_fecha'] ?? ''}';
      final dia = _soloFecha(fecha);
      final mesRef = '${r['mes_referencia'] ?? ''}'.isNotEmpty
          ? '${r['mes_referencia']}'
          : _mesDeFecha(dia);
      items.add(ItemPorAclarar(
        id: (r['id'] as num).toInt(),
        tipo: TipoPendienteAclarar.ingreso,
        monto: (r['monto'] as num).toDouble(),
        descripcion: '${r['descripcion'] ?? sinIdentificar}',
        fecha: dia,
        mesReferencia: mesRef,
        cuentaId: (r['cuenta_id'] as num?)?.toInt(),
        cuentaNombre: r['cuenta_nombre'] as String?,
        exentaGmf: (r['exenta_gmf'] as num? ?? 1).toInt() != 0,
        movimientoId: (r['mov_id'] as num?)?.toInt(),
        categoriaId: (r['categoria_id'] as num?)?.toInt(),
        notas: r['notas'] as String?,
      ));
    }

    for (final r in ajustesRows) {
      final fecha = '${r['mov_fecha'] ?? ''}';
      final dia = _soloFecha(fecha);
      final mesRef = _mesDeFecha(dia);
      final cuentaId = (r['cuenta_id'] as num?)?.toInt();
      final movId = (r['id'] as num).toInt();
      final monto = (r['monto'] as num).toDouble();
      final exentaGmf = (r['exenta_gmf'] as num? ?? 1).toInt() != 0;
      final gmfInfo = monto < 0
          ? await _evaluarGmf(
              cuentaId: cuentaId,
              movIdExcluir: movId,
              fechaIso: dia,
              monto: monto.abs(),
              exentaGmf: exentaGmf,
            )
          : (salidasBase: 0.0, coincide: false);
      final descRaw = '${r['descripcion'] ?? ''}'.trim();
      items.add(ItemPorAclarar(
        id: movId,
        tipo: TipoPendienteAclarar.ajuste,
        monto: monto,
        descripcion: descRaw.isEmpty ? 'Ajuste sin identificar' : descRaw,
        fecha: dia,
        mesReferencia: mesRef,
        cuentaId: cuentaId,
        cuentaNombre: r['cuenta_nombre'] as String?,
        exentaGmf: exentaGmf,
        movimientoId: movId,
        salidasRecientes: gmfInfo.salidasBase,
        posibleGmf: gmfInfo.coincide,
      ));
    }

    items.sort((a, b) {
      final cmp = b.fecha.compareTo(a.fecha);
      return cmp != 0 ? cmp : b.id.compareTo(a.id);
    });
    return items;
  }

  Future<({double salidasBase, bool coincide})> _evaluarGmf({
    required int? cuentaId,
    required int? movIdExcluir,
    required String fechaIso,
    required double monto,
    required bool exentaGmf,
  }) async {
    if (exentaGmf || cuentaId == null || monto <= 0 || fechaIso.length < 10) {
      return (salidasBase: 0.0, coincide: false);
    }
    final salidas = await _db.query('''
      SELECT id, monto FROM movimientos_cuenta
      WHERE cuenta_id = ?
        AND tipo IN (?, ?)
        AND (? IS NULL OR id != ?)
        AND date(substr(fecha, 1, 10)) BETWEEN date(?, '-3 days') AND date(?, '+1 day')
    ''', [
      cuentaId,
      CuentasDao.gasto,
      CuentasDao.transferOut,
      movIdExcluir,
      movIdExcluir,
      fechaIso,
      fechaIso,
    ]);
    if (salidas.isEmpty) return (salidasBase: 0.0, coincide: false);

    final totalSalidas = salidas.fold<double>(
      0.0,
      (s, r) => s + ((r['monto'] as num?)?.toDouble() ?? 0.0),
    );
    if (esPosibleGmf(monto: monto, exentaGmf: false, salidasRecientes: totalSalidas)) {
      return (salidasBase: totalSalidas, coincide: true);
    }
    for (final r in salidas) {
      final individual = (r['monto'] as num?)?.toDouble() ?? 0.0;
      if (esPosibleGmf(monto: monto, exentaGmf: false, salidasRecientes: individual)) {
        return (salidasBase: individual, coincide: true);
      }
    }
    return (salidasBase: totalSalidas, coincide: false);
  }

  /// Renombra y categoriza un pendiente, actualizando también su
  /// `movimientos_cuenta.descripcion` y opcionalmente guardando una regla en
  /// `reglas_comercio` de forma atómica.
  Future<void> renombrarYCategorizar({
    required ItemPorAclarar item,
    required String nuevoNombre,
    required int categoriaId,
    bool guardarRegla = false,
    String? patronRegla,
    int? esFijo,
    String? notas,
  }) async {
    final nombre = nuevoNombre.trim();
    if (nombre.isEmpty) {
      throw ArgumentError.value(nuevoNombre, 'nuevoNombre', 'El nombre no puede estar vacío');
    }
    final ahora = DateTime.now().toIso8601String();

    await _db.transaction((txn) async {
      late final String tipoRegla;
      int? cuentaRegla = item.cuentaId;

      if (item.tipo == TipoPendienteAclarar.gasto) {
        tipoRegla = 'gasto';
        final valores = <String, Object?>{
          'nombre': nombre,
          'categoria_id': categoriaId,
          'actualizado_en': ahora,
          'es_fijo': ?esFijo,
          'notas': ?notas,
        };
        await txn.update('gastos_fijos', valores, where: 'id = ?', whereArgs: [item.id]);
        await txn.update(
          'movimientos_cuenta',
          {'descripcion': nombre},
          where: "ref_tabla = 'gastos_fijos' AND ref_id = ?",
          whereArgs: [item.id],
        );
      } else if (item.tipo == TipoPendienteAclarar.ingreso) {
        tipoRegla = 'ingreso';
        final valores = <String, Object?>{
          'descripcion': nombre,
          'categoria_id': categoriaId,
          'actualizado_en': ahora,
          'es_fijo': ?esFijo,
          'notas': ?notas,
        };
        await txn.update('ingresos', valores, where: 'id = ?', whereArgs: [item.id]);
        await txn.update(
          'movimientos_cuenta',
          {'descripcion': nombre},
          where: "ref_tabla = 'ingresos' AND ref_id = ?",
          whereArgs: [item.id],
        );
      } else {
        final mov = (await txn.query(
          'movimientos_cuenta',
          where: 'id = ? AND tipo = ?',
          whereArgs: [item.id, CuentasDao.ajuste],
          limit: 1,
        ))
            .firstOrNull;
        if (mov == null) {
          throw StateError('El ajuste ya no existe o ya fue aclarado');
        }
        final monto = (mov['monto'] as num).toDouble();
        if (monto.abs() < 0.005) {
          throw StateError('El ajuste tiene monto cero');
        }
        final esIngreso = monto > 0;
        tipoRegla = esIngreso ? 'ingreso' : 'gasto';
        cuentaRegla = (mov['cuenta_id'] as num).toInt();
        final dia = _soloFecha('${mov['fecha'] ?? item.fecha}');
        final mesRef = _mesDeFecha(dia);
        final montoAbs = monto.abs();
        final notaFinal = notas ?? 'Aclarado desde bandeja';

        if (esIngreso) {
          final nuevoId = await txn.insert('ingresos', {
            'categoria_id': categoriaId,
            'descripcion': nombre,
            'monto': montoAbs,
            'es_fijo': esFijo ?? 0,
            'fecha': dia,
            'mes_referencia': mesRef,
            'notas': notaFinal,
          });
          await txn.update(
            'movimientos_cuenta',
            {
              'tipo': CuentasDao.ingreso,
              'monto': montoAbs,
              'descripcion': nombre,
              'ref_tabla': 'ingresos',
              'ref_id': nuevoId,
            },
            where: 'id = ?',
            whereArgs: [item.id],
          );
        } else {
          final diaPago = int.tryParse(dia.length >= 10 ? dia.substring(8, 10) : '') ?? 1;
          final nuevoId = await txn.insert('gastos_fijos', {
            'categoria_id': categoriaId,
            'nombre': nombre,
            'monto': montoAbs,
            'dia_pago': diaPago.clamp(1, 31),
            'es_fijo': esFijo ?? 0,
            'mes_referencia': mesRef,
            'fecha_ultimo_pago': dia,
            'notas': notaFinal,
          });
          await txn.update(
            'movimientos_cuenta',
            {
              'tipo': CuentasDao.gasto,
              'monto': montoAbs,
              'descripcion': nombre,
              'ref_tabla': 'gastos_fijos',
              'ref_id': nuevoId,
            },
            where: 'id = ?',
            whereArgs: [item.id],
          );
        }
      }

      if (guardarRegla) {
        final patron = (patronRegla ?? nombre).trim();
        if (patron.isNotEmpty &&
            ReglasComercioDao.normalizarPatron(patron) !=
                ReglasComercioDao.normalizarPatron(sinIdentificar)) {
          await _upsertReglaEnTxn(
            txn,
            patron: patron,
            tipo: tipoRegla,
            categoriaId: categoriaId,
            cuentaId: cuentaRegla,
            esFijo: esFijo ?? 0,
          );
        }
      }
    });
  }

  /// Reemplaza atómicamente 1 gasto/ingreso `"Sin identificar"` (y su único
  /// `movimientos_cuenta`) por 2+ registros hijos compartiendo `cuenta_id`,
  /// `fecha` y `mes_referencia`. Exige `|SUM(partes) - original| < 0.5 COP`.
  Future<List<int>> dividirRegistro({
    required ItemPorAclarar item,
    required List<ParteSplit> partes,
    bool guardarReglas = false,
  }) async {
    if (item.tipo == TipoPendienteAclarar.ajuste) {
      throw ArgumentError('No se puede dividir un ajuste sin registro vinculado');
    }
    if (partes.length < 2) {
      throw ArgumentError('Debes dividir el movimiento en al menos 2 partes');
    }
    for (final p in partes) {
      if (p.nombre.trim().isEmpty) {
        throw ArgumentError('Cada parte del split debe tener un nombre');
      }
      if (p.monto <= 0) {
        throw ArgumentError('Cada parte del split debe tener un monto mayor a 0');
      }
    }

    final sumaPartes = partes.fold<double>(0.0, (s, p) => s + p.monto);
    if ((sumaPartes - item.monto).abs() >= toleranciaSplitCop) {
      throw ArgumentError(
        'La suma de las partes (${sumaPartes.toStringAsFixed(2)}) no coincide con el monto original (${item.monto.toStringAsFixed(2)})',
      );
    }

    final esIngreso = item.tipo == TipoPendienteAclarar.ingreso;
    final tabla = esIngreso ? 'ingresos' : 'gastos_fijos';
    final tipoMov = esIngreso ? CuentasDao.ingreso : CuentasDao.gasto;
    final tipoRegla = esIngreso ? 'ingreso' : 'gasto';
    final ahora = DateTime.now().toIso8601String();

    return _db.transaction((txn) async {
      final origRows = await txn.query(
        tabla,
        where: esIngreso ? 'id = ?' : 'id = ? AND activo = 1',
        whereArgs: [item.id],
        limit: 1,
      );
      if (origRows.isEmpty) {
        throw StateError('El registro original ya no existe');
      }
      final orig = origRows.first;
      final montoOriginal = (orig['monto'] as num).toDouble();
      if ((sumaPartes - montoOriginal).abs() >= toleranciaSplitCop) {
        throw ArgumentError(
          'La suma de las partes (${sumaPartes.toStringAsFixed(2)}) no coincide con el monto en base (${montoOriginal.toStringAsFixed(2)})',
        );
      }

      final movs = await txn.query(
        'movimientos_cuenta',
        where: 'ref_tabla = ? AND ref_id = ?',
        whereArgs: [tabla, item.id],
      );
      if (movs.length != 1) {
        throw StateError('Se esperaba exactamente 1 movimiento de cuenta vinculado y se encontraron ${movs.length}');
      }
      final movOrig = movs.first;
      final cuentaId = (movOrig['cuenta_id'] as num).toInt();
      final movFecha = '${movOrig['fecha']}';
      final origen = '${movOrig['origen'] ?? 'correccion'}';
      final catDefault = (orig['categoria_id'] as num?)?.toInt() ??
          await _categoriaDefault(txn, esIngreso: esIngreso);
      final mesRef = '${orig['mes_referencia'] ?? ''}'.isNotEmpty
          ? '${orig['mes_referencia']}'
          : _mesDeFecha(_soloFecha(movFecha));
      final notasBase = (orig['notas'] as String?)?.trim();
      final notaSplit = (notasBase != null && notasBase.isNotEmpty)
          ? '$notasBase · Split #${item.id}'
          : 'Dividido desde #${item.id}';

      if (esIngreso) {
        await txn.delete('ingresos', where: 'id = ?', whereArgs: [item.id]);
      } else {
        await txn.update(
          'gastos_fijos',
          {'activo': 0, 'actualizado_en': ahora},
          where: 'id = ?',
          whereArgs: [item.id],
        );
      }
      await txn.delete('movimientos_cuenta', where: 'id = ?', whereArgs: [movOrig['id']]);

      final nuevosIds = <int>[];
      final fechaSolo = esIngreso
          ? '${orig['fecha'] ?? _soloFecha(movFecha)}'
          : '${orig['fecha_ultimo_pago'] ?? _soloFecha(movFecha)}';
      final diaPago = (orig['dia_pago'] as num?)?.toInt() ??
          (int.tryParse(_soloFecha(movFecha).length >= 10
                  ? _soloFecha(movFecha).substring(8, 10)
                  : '') ??
              1);

      for (final p in partes) {
        final nombreLimpio = p.nombre.trim();
        final catId = p.categoriaId ?? catDefault;
        final int nuevoId;
        if (esIngreso) {
          nuevoId = await txn.insert('ingresos', {
            'categoria_id': catId,
            'descripcion': nombreLimpio,
            'monto': p.monto,
            'es_fijo': p.esFijo,
            'fecha': fechaSolo,
            'mes_referencia': mesRef,
            'notas': notaSplit,
          });
        } else {
          nuevoId = await txn.insert('gastos_fijos', {
            'categoria_id': catId,
            'nombre': nombreLimpio,
            'monto': p.monto,
            'dia_pago': diaPago.clamp(1, 31),
            'es_fijo': p.esFijo,
            'mes_referencia': mesRef,
            'fecha_ultimo_pago': fechaSolo,
            'notas': notaSplit,
          });
        }
        await txn.insert('movimientos_cuenta', {
          'cuenta_id': cuentaId,
          'tipo': tipoMov,
          'monto': p.monto,
          'descripcion': nombreLimpio,
          'fecha': movFecha,
          'origen': origen,
          'ref_tabla': tabla,
          'ref_id': nuevoId,
        });
        nuevosIds.add(nuevoId);

        if (guardarReglas &&
            ReglasComercioDao.normalizarPatron(nombreLimpio) !=
                ReglasComercioDao.normalizarPatron(sinIdentificar)) {
          await _upsertReglaEnTxn(
            txn,
            patron: nombreLimpio,
            tipo: tipoRegla,
            categoriaId: catId,
            cuentaId: cuentaId,
            esFijo: p.esFijo,
          );
        }
      }
      return nuevosIds;
    });
  }

  /// Etiqueta un posible cobro de GMF como `"Impuesto 4×1000 (GMF)"`.
  Future<void> marcarComoGmf(ItemPorAclarar item) async {
    if (!item.esSalida || item.monto.abs() <= 0) {
      throw ArgumentError('Solo las salidas pueden marcarse como 4×1000 (GMF)');
    }
    final catId = await _categoriaGmfId();
    await renombrarYCategorizar(
      item: item,
      nuevoNombre: nombreGmf,
      categoriaId: catId,
      guardarRegla: false,
      notas: 'GMF 4×1000 · ${item.cuentaNombre ?? 'cuenta'}',
    );
  }

  /// Convierte un micro-ajuste (`|monto| < 500`) en un movimiento `AJUSTE`
  /// `'Ajuste bancario / centavos'` y desactiva/elimina el registro espurio en
  /// `gastos_fijos` / `ingresos`, preservando el saldo exacto de la cuenta.
  Future<void> absorberMicroAjuste(ItemPorAclarar item) async {
    if (item.monto.abs() >= umbralMicroAjusteCop) {
      throw ArgumentError(
        'Solo se pueden absorber micro-ajustes menores a \$${umbralMicroAjusteCop.toStringAsFixed(0)}',
      );
    }
    final ahora = DateTime.now().toIso8601String();

    await _db.transaction((txn) async {
      if (item.tipo == TipoPendienteAclarar.ajuste) {
        final updated = await txn.update(
          'movimientos_cuenta',
          {
            'descripcion': descAjusteMicro,
            'origen': 'micro_ajuste',
          },
          where: 'id = ? AND tipo = ?',
          whereArgs: [item.id, CuentasDao.ajuste],
        );
        if (updated == 0) {
          throw StateError('El ajuste ya no existe');
        }
        return;
      }

      final esIngreso = item.tipo == TipoPendienteAclarar.ingreso;
      final tabla = esIngreso ? 'ingresos' : 'gastos_fijos';
      final origRows = await txn.query(
        tabla,
        where: esIngreso ? 'id = ?' : 'id = ? AND activo = 1',
        whereArgs: [item.id],
        limit: 1,
      );
      if (origRows.isEmpty) {
        throw StateError('El registro ya no existe');
      }

      final movs = await txn.query(
        'movimientos_cuenta',
        where: 'ref_tabla = ? AND ref_id = ?',
        whereArgs: [tabla, item.id],
      );
      for (final m in movs) {
        final montoMov = (m['monto'] as num).toDouble();
        final montoFirmado = esIngreso ? montoMov.abs() : -montoMov.abs();
        await txn.update(
          'movimientos_cuenta',
          {
            'tipo': CuentasDao.ajuste,
            'monto': montoFirmado,
            'descripcion': descAjusteMicro,
            'origen': 'micro_ajuste',
            'ref_tabla': null,
            'ref_id': null,
          },
          where: 'id = ?',
          whereArgs: [m['id']],
        );
      }

      if (esIngreso) {
        await txn.delete('ingresos', where: 'id = ?', whereArgs: [item.id]);
      } else {
        await txn.update(
          'gastos_fijos',
          {'activo': 0, 'actualizado_en': ahora},
          where: 'id = ?',
          whereArgs: [item.id],
        );
      }
    });
  }

  Future<int> _categoriaGmfId() async {
    final rows = await _db.query(
      "SELECT id FROM categorias_gasto WHERE activa = 1 "
      "ORDER BY (LOWER(nombre) LIKE '%impuesto%' OR LOWER(nombre) LIKE '%financ%' OR LOWER(nombre) LIKE '%bancar%') DESC, "
      "nombre LIKE 'Otro%' DESC, id ASC LIMIT 1",
    );
    if (rows.isNotEmpty && rows.first['id'] != null) {
      return (rows.first['id'] as num).toInt();
    }
    return _db.categoriaGastoOtrosId();
  }

  Future<int> _categoriaDefault(DatabaseExecutor txn, {required bool esIngreso}) async {
    final tabla = esIngreso ? 'categorias_ingreso' : 'categorias_gasto';
    final rows = await txn.rawQuery(
      "SELECT id FROM $tabla WHERE activa = 1 ORDER BY nombre LIKE 'Otro%' DESC, id ASC LIMIT 1",
    );
    if (rows.isNotEmpty && rows.first['id'] != null) {
      return (rows.first['id'] as num).toInt();
    }
    return esIngreso ? 4 : 7;
  }

  Future<void> _upsertReglaEnTxn(
    DatabaseExecutor txn, {
    required String patron,
    required String tipo,
    int? categoriaId,
    int? cuentaId,
    int? esFijo,
  }) async {
    final patronNorm = ReglasComercioDao.normalizarPatron(patron);
    if (patronNorm.isEmpty) return;
    await txn.rawInsert(
      '''
      INSERT INTO reglas_comercio (patron, tipo, categoria_id, cuenta_id, es_fijo, actualizado_en)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(patron) DO UPDATE SET
        tipo = excluded.tipo,
        categoria_id = excluded.categoria_id,
        cuenta_id = excluded.cuenta_id,
        es_fijo = excluded.es_fijo,
        actualizado_en = excluded.actualizado_en
      ''',
      [patronNorm, tipo.trim(), categoriaId, cuentaId, esFijo, DateTime.now().toIso8601String()],
    );
  }

  static String _soloFecha(String raw) {
    final t = raw.trim();
    if (t.length >= 10) return t.substring(0, 10);
    return t;
  }

  static String _mesDeFecha(String dia) {
    if (dia.length >= 7) return dia.substring(0, 7);
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }
}
