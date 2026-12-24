import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analitica_tablero.dart';
import '../core/database_service.dart';
import '../core/formatters.dart';

/// Datos de Analíticas del tablero para el mes actual, leídos de la base (SOLO LECTURA).
class AnaliticaTableroDatos {
  final ResumenMes mes;
  final List<ResumenMes> historia; // 6 meses, el último es el actual
  final List<CategoriaGasto> categorias;
  final List<CompraAbierta> compras;
  final List<CargaBanco> bancos;
  final double deudaTarjetas;
  final double cupoTotal;
  final bool mora;
  final double interesMes;
  final int diasRestantes;

  const AnaliticaTableroDatos({
    required this.mes,
    required this.historia,
    required this.categorias,
    required this.compras,
    required this.bancos,
    required this.deudaTarjetas,
    required this.cupoTotal,
    required this.mora,
    required this.interesMes,
    required this.diasRestantes,
  });
}

/// Lee los datos del tablero de Analíticas. Usa las mismas reglas de `AnalyticsDao`:
/// `ingresos` (mes o fijos), `gastos_fijos` (activos, mes o fijos, sin «Cuota TC:»)
/// y `cuotas_amortizacion` por mes de vencimiento.
/// No hay tabla de abonos a tarjeta: `abonos` queda en 0 (el tablero lo mostraría igual sin datos).
final analiticaTableroProvider = FutureProvider.autoDispose<AnaliticaTableroDatos>((ref) async {
  final db = DatabaseService.instance;
  final actual = mesActual();
  final meses = [for (var k = 5; k >= 0; k--) sumMonths(actual, -k)];

  Future<double> _num(String sql, [List<dynamic>? args]) async {
    final r = await db.query(sql, args);
    if (r.isEmpty) return 0;
    return (r.first.values.first as num?)?.toDouble() ?? 0;
  }

  final historia = <ResumenMes>[];
  for (final m in meses) {
    final ing = await _num(
      "SELECT COALESCE(SUM(monto), 0) FROM ingresos WHERE mes_referencia = ? OR es_fijo = 1",
      [m],
    );
    final gas = await _num(
      "SELECT COALESCE(SUM(monto), 0) FROM gastos_fijos WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%'",
      [m],
    );
    final cuo = await _num(
      "SELECT COALESCE(SUM(valor_cuota), 0) FROM cuotas_amortizacion WHERE strftime('%Y-%m', fecha_vencimiento) = ?",
      [m],
    );
    historia.add(ResumenMes(mes: m, ingresos: ing, gastos: gas, cuotas: cuo));
  }
  final mesActualRes = historia.last;

  final catRows = await db.query(
    "SELECT COALESCE(cg.nombre, 'Otros') AS nombre, SUM(g.monto) AS total "
    "FROM gastos_fijos g LEFT JOIN categorias_gasto cg ON cg.id = g.categoria_id "
    "WHERE g.activo = 1 AND (g.es_fijo = 1 OR g.mes_referencia = ?) AND g.nombre NOT LIKE 'Cuota TC:%' "
    "GROUP BY COALESCE(cg.nombre, 'Otros') ORDER BY total DESC",
    [actual],
  );
  final categorias = [
    for (final r in catRows)
      CategoriaGasto(r['nombre'].toString(), (r['total'] as num?)?.toDouble() ?? 0),
  ];

  // Compras con capital pendiente: saldo (suma de capital pendiente) y cuota del próximo vencimiento.
  final compraRows = await db.query(
    "SELECT c.id AS compra_id, t.id AS tarjeta_id, t.banco, t.nombre_tarjeta, t.cupo_total, t.cupo_disponible, "
    "(SELECT COALESCE(SUM(x.valor_capital), 0) FROM cuotas_amortizacion x WHERE x.compra_id = c.id AND UPPER(x.estado) <> 'PAGADA') AS saldo, "
    "(SELECT x.valor_cuota FROM cuotas_amortizacion x WHERE x.compra_id = c.id AND UPPER(x.estado) <> 'PAGADA' ORDER BY x.numero_cuota LIMIT 1) AS cuota "
    "FROM compras_tarjeta c JOIN tarjetas_credito t ON t.id = c.tarjeta_id AND t.activa = 1",
  );
  final compras = <CompraAbierta>[];
  final bancoMap = <int, ({String nombre, double cuota, double cupo, double deuda})>{};
  var deudaTotal = 0.0;
  var cupoTotal = 0.0;
  final tarjetasVistas = <int>{};
  for (final r in compraRows) {
    final saldo = (r['saldo'] as num?)?.toDouble() ?? 0;
    final cuota = (r['cuota'] as num?)?.toDouble() ?? 0;
    final tId = (r['tarjeta_id'] as num).toInt();
    if (tarjetasVistas.add(tId)) {
      final total = (r['cupo_total'] as num?)?.toDouble() ?? 0;
      final disp = (r['cupo_disponible'] as num?)?.toDouble() ?? 0;
      cupoTotal += total;
      deudaTotal += total - disp;
      bancoMap[tId] = (
        nombre: '${r['banco']} ${r['nombre_tarjeta']}'.trim(),
        cuota: 0,
        cupo: total,
        deuda: total - disp,
      );
    }
    if (saldo > 0) {
      compras.add(CompraAbierta(saldo: saldo, cuota: cuota));
      final b = bancoMap[tId]!;
      bancoMap[tId] = (nombre: b.nombre, cuota: b.cuota + cuota, cupo: b.cupo, deuda: b.deuda);
    }
  }
  final bancos = [
    for (final b in bancoMap.values)
      if (b.cuota > 0) CargaBanco(b.nombre, b.cuota, porcentaje(b.deuda, b.cupo).toDouble()),
  ];

  final mora = (await _num("SELECT COUNT(*) FROM cuentas_cobrar WHERE UPPER(estado) = 'MORA'")) > 0;
  final interes = await _num(
    "SELECT COALESCE(SUM(valor_interes), 0) FROM cuotas_amortizacion WHERE strftime('%Y-%m', fecha_vencimiento) = ?",
    [actual],
  );

  final hoy = DateTime.now();
  final diasMes = DateTime(hoy.year, hoy.month + 1, 0).day;
  final restantes = diasMes - hoy.day + 1;

  return AnaliticaTableroDatos(
    mes: mesActualRes,
    historia: historia,
    categorias: categorias,
    compras: compras,
    bancos: bancos,
    deudaTarjetas: deudaTotal,
    cupoTotal: cupoTotal,
    mora: mora,
    interesMes: interes,
    diasRestantes: restantes,
  );
});
