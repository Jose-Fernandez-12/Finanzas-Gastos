import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/dao/cuentas_dao.dart';
import '../core/database_service.dart';
import '../core/patrimonio_neto.dart';
import 'datos_version_provider.dart';

/// Snapshot actual + serie mensual reconstruida hacia atrás + desglose por rubro.
class DatosPatrimonio {
  final ComponentesPatrimonio actual;
  final List<PuntoPatrimonio> serie;
  final List<({String nombre, double monto})> cuentas;
  final List<({String nombre, double monto})> ahorros;
  final List<({String nombre, double monto})> tarjetas;
  final List<({String nombre, double monto})> porCobrar;

  const DatosPatrimonio({
    required this.actual,
    required this.serie,
    required this.cuentas,
    required this.ahorros,
    required this.tarjetas,
    required this.porCobrar,
  });

  double get variacionUltimoMes => PatrimonioNeto.variacionUltimoMes(serie);
}

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Calcula el patrimonio neto real desde SQLite (SOLO LECTURA).
///
/// Usa `CuentasDao.cuentasConSaldo()`, `bolsillos_ahorro`, `tarjetas_credito`,
/// `cuentas_cobrar` para el snapshot de hoy, y retrocede mes a mes con
/// `movimientos_cuenta`, `aportes_ahorro`, `pagos_cuenta_cobrar`,
/// `compras_tarjeta` y `cuotas_amortizacion` (pagadas).
final patrimonioProvider = FutureProvider.autoDispose<DatosPatrimonio>((ref) async {
  ref.watch(datosVersionProvider);
  final db = DatabaseService.instance;

  final cuentasRows = await CuentasDao.cuentasConSaldo();
  // Las cajitas virtuales (cuenta_id IS NOT NULL) ya están incluidas en el saldo
  // de su cuenta; solo los bolsillos externos suman aparte para evitar doble conteo.
  final ahorrosRows = await db.query(
    'SELECT id, nombre, monto_actual FROM bolsillos_ahorro '
    'WHERE activo = 1 AND cuenta_id IS NULL ORDER BY monto_actual DESC, id',
  );
  final tarjetasRows = await db.query(
    'SELECT id, banco, nombre_tarjeta, cupo_total, cupo_disponible '
    'FROM tarjetas_credito WHERE activa = 1 ORDER BY id',
  );
  final porCobrarRows = await db.query(
    "SELECT id, nombre_deudor, saldo_pendiente FROM cuentas_cobrar "
    "WHERE estado IN ('AL_DIA', 'MORA') AND saldo_pendiente > 0.005 ORDER BY saldo_pendiente DESC, id",
  );

  final desgloseCuentas = [
    for (final r in cuentasRows) (nombre: '${r['nombre']}', monto: _n(r['saldo'])),
  ];
  final desgloseAhorros = [
    for (final r in ahorrosRows) (nombre: '${r['nombre']}', monto: _n(r['monto_actual'])),
  ];
  final desgloseTarjetas = [
    for (final r in tarjetasRows)
      (
        nombre: ('${r['nombre_tarjeta']}').trim().isNotEmpty
            ? '${r['nombre_tarjeta']}'
            : '${r['banco']}',
        monto: (_n(r['cupo_total']) - _n(r['cupo_disponible'])).clamp(0.0, double.infinity),
      ),
  ];
  final desglosePorCobrar = [
    for (final r in porCobrarRows) (nombre: '${r['nombre_deudor']}', monto: _n(r['saldo_pendiente'])),
  ];

  final hoy = ComponentesPatrimonio(
    cuentas: desgloseCuentas.fold(0.0, (s, e) => s + e.monto),
    ahorros: desgloseAhorros.fold(0.0, (s, e) => s + e.monto),
    deudaTarjetas: desgloseTarjetas.fold(0.0, (s, e) => s + e.monto),
    porCobrar: desglosePorCobrar.fold(0.0, (s, e) => s + e.monto),
  );

  // Movimientos históricos para retroceso mensual exacto (12 meses).
  final movsRows = await db.query(
    'SELECT m.tipo, m.monto, m.fecha FROM movimientos_cuenta m '
    'JOIN cuentas c ON c.id = m.cuenta_id WHERE c.activa = 1',
  );
  final aportesRows = await db.query(
    'SELECT a.monto, a.fecha FROM aportes_ahorro a '
    'JOIN bolsillos_ahorro b ON b.id = a.bolsillo_id '
    'WHERE b.activo = 1 AND b.cuenta_id IS NULL',
  );
  // No filtrar cuentas_cobrar por estado: un préstamo cancelado en el mes
  // actual sí tenía saldo pendiente al cierre del mes anterior.
  final pagosCobrarRows = await db.query(
    'SELECT p.monto_pagado, p.fecha_pago FROM pagos_cuenta_cobrar p '
    'JOIN cuentas_cobrar c ON c.id = p.cuenta_id',
  );
  final prestamosRows = await db.query(
    'SELECT monto_total, creado_en FROM cuentas_cobrar',
  );
  final comprasRows = await db.query(
    'SELECT ct.monto_total, ct.fecha_compra FROM compras_tarjeta ct '
    'JOIN tarjetas_credito t ON t.id = ct.tarjeta_id WHERE t.activa = 1',
  );
  final cuotasPagadasRows = await db.query(
    "SELECT q.valor_capital, COALESCE(q.fecha_pago_real, q.fecha_vencimiento) AS fecha "
    'FROM cuotas_amortizacion q '
    'JOIN tarjetas_credito t ON t.id = q.tarjeta_id '
    "WHERE t.activa = 1 AND UPPER(q.estado) = 'PAGADA'",
  );

  final cambiosCuentas = <CambioPatrimonio>[
    for (final r in movsRows)
      if (fechaDe(r['fecha']) case final f?)
        (fecha: f, delta: deltaMovimientoCuenta('${r['tipo']}', _n(r['monto']))),
  ];
  final cambiosAhorros = <CambioPatrimonio>[
    for (final r in aportesRows)
      if (fechaDe(r['fecha']) case final f?) (fecha: f, delta: _n(r['monto'])),
  ];
  final cambiosPorCobrar = <CambioPatrimonio>[
    for (final r in pagosCobrarRows)
      if (fechaDe(r['fecha_pago']) case final f?) (fecha: f, delta: -_n(r['monto_pagado'])),
    for (final r in prestamosRows)
      if (fechaDe(r['creado_en']) case final f?) (fecha: f, delta: _n(r['monto_total'])),
  ];
  final cambiosDeuda = <CambioPatrimonio>[
    for (final r in comprasRows)
      if (fechaDe(r['fecha_compra']) case final f?) (fecha: f, delta: _n(r['monto_total'])),
    for (final r in cuotasPagadasRows)
      if (fechaDe(r['fecha']) case final f?) (fecha: f, delta: -_n(r['valor_capital'])),
  ];

  final serieCompleta = PatrimonioNeto.serieMensual(
    hoy: hoy,
    ahora: DateTime.now(),
    meses: 12,
    cuentas: cambiosCuentas,
    ahorros: cambiosAhorros,
    porCobrar: cambiosPorCobrar,
    deudaTarjetas: cambiosDeuda,
  );

  return DatosPatrimonio(
    actual: hoy,
    serie: PatrimonioNeto.recortarInicioVacio(serieCompleta),
    cuentas: desgloseCuentas,
    ahorros: desgloseAhorros,
    tarjetas: desgloseTarjetas,
    porCobrar: desglosePorCobrar,
  );
});
