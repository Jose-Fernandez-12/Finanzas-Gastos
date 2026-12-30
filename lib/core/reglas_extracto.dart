import 'dart:math' as math;

import 'database_service.dart';

/// Mes ('yyyy-MM') del extracto que cobra una cuota: el del último corte antes
/// de su fecha límite. Con corte el 20, lo que vence el 1 de enero es de diciembre.
String mesDeExtracto(String vencimiento, int diaCorte) {
  final v = DateTime.parse(vencimiento.substring(0, 10));
  final m = v.day > diaCorte ? v : DateTime(v.year, v.month - 1);
  return '${m.year}-${m.month.toString().padLeft(2, '0')}';
}

typedef CuotaExtracto = ({int tarjetaId, int diaCorte, String vencimiento, String? pagada, double valor});
typedef PagoTarjetaHecho = ({int tarjetaId, String fecha, double monto});

/// Días que una cuota pudo marcarse a mano antes de registrar su pago.
const margenPago = 3;

/// ¿La cuota pagada el día [cuota] pudo saldarse con el pago del día [pago]?
bool esDelPago(String cuota, String pago) {
  final dias = _dia(pago).difference(_dia(cuota)).inDays;
  return dias >= 0 && dias <= margenPago;
}

DateTime _dia(String f) =>
    DateTime.utc(int.parse(f.substring(0, 4)), int.parse(f.substring(5, 7)), int.parse(f.substring(8, 10)));

/// Lo que costaron las tarjetas en cada mes de extracto.
///
/// Una cuota adelantada cuenta en el mes en que se pagó. Si un pago fue mayor que
/// las cuotas que saldó (comisiones, abono extra), la diferencia va en el mismo mes.
Map<String, double> cuotasPorExtracto(List<CuotaExtracto> cuotas, List<PagoTarjetaHecho> pagos) {
  String mesDe(CuotaExtracto c) {
    final propio = mesDeExtracto(c.vencimiento, c.diaCorte);
    final pagada = c.pagada?.substring(0, 7);
    return pagada != null && pagada.compareTo(propio) < 0 ? pagada : propio;
  }

  final total = <String, double>{};
  for (final c in cuotas) {
    total.update(mesDe(c), (v) => v + c.valor, ifAbsent: () => c.valor);
  }
  for (final p in pagos) {
    final suyas = [
      for (final c in cuotas)
        if (c.tarjetaId == p.tarjetaId && c.pagada != null && esDelPago(c.pagada!, p.fecha)) c,
    ];
    final extra = p.monto - suyas.fold<double>(0, (a, c) => a + c.valor);
    if (extra < 1) continue;
    final mes = suyas.isEmpty
        ? p.fecha.substring(0, 7)
        : suyas.map(mesDe).reduce((a, b) => a.compareTo(b) >= 0 ? a : b);
    total.update(mes, (v) => v + extra, ifAbsent: () => extra);
  }
  return total;
}

/// [cuotasPorExtracto] de las tarjetas activas.
Future<Map<String, double>> cargarCuotasPorExtracto() async {
  final db = DatabaseService.instance;
  final cuotas = await db.query(
      "SELECT q.tarjeta_id, t.fecha_corte, q.fecha_vencimiento, q.valor_cuota, "
      "CASE WHEN UPPER(q.estado) = 'PAGADA' THEN q.fecha_pago_real END AS pagada "
      'FROM cuotas_amortizacion q JOIN tarjetas_credito t ON t.id = q.tarjeta_id WHERE t.activa = 1');
  final pagos = await db.query(
      "SELECT m.ref_id, m.fecha, m.monto FROM movimientos_cuenta m JOIN tarjetas_credito t ON t.id = m.ref_id "
      "WHERE m.ref_tabla = 'tarjetas_credito' AND m.tipo = 'GASTO' AND t.activa = 1");
  return cuotasPorExtracto([
    for (final q in cuotas)
      (
        tarjetaId: q['tarjeta_id'] as int,
        diaCorte: math.max(1, (q['fecha_corte'] as num).toInt()),
        vencimiento: '${q['fecha_vencimiento']}',
        pagada: q['pagada'] as String?,
        valor: (q['valor_cuota'] as num).toDouble(),
      ),
  ], [
    for (final p in pagos) (tarjetaId: p['ref_id'] as int, fecha: '${p['fecha']}', monto: (p['monto'] as num).toDouble()),
  ]);
}
