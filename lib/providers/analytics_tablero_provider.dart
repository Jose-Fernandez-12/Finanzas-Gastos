import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/analitica_tablero.dart';
import '../core/database_service.dart';
import '../core/formatters.dart';
import '../core/health_score_calculator.dart';
import '../core/resumen_mensual.dart';
import 'datos_version_provider.dart';

/// Datos de Analíticas para un mes, leídos de la base (SOLO LECTURA).
class AnaliticaTableroDatos {
  final ResumenMes mes;

  /// [mes] contando la nómina que falta por llegar (igual a [mes] si no falta).
  final ResumenMes previsto;
  final double nominaPendiente;

  /// Hasta 6 meses terminando en [mes], desde el primero con datos.
  final List<ResumenMes> historia;
  final List<CategoriaGasto> categorias; // todos los gastos
  final List<CategoriaGasto> categoriasHabituales; // sin los extraordinarios
  final List<CategoriaGasto> categoriasConTarjeta; // gastos + compras_tarjeta del mes
  final List<CategoriaGasto> categoriasHabitualesConTarjeta; // habituales + compras_tarjeta del mes
  final double totalComprasTarjetaMes;
  final List<Map<String, dynamic>> extraordinarios;
  final HealthScore salud;
  final double endeudamiento;
  final double comprometido;

  /// Capital pendiente por mes de vencimiento.
  final Map<String, double> capitalPorMes;

  /// Próximo mes con cuotas pendientes (null si no hay deuda) y lo que trae.
  final String? mesCuotas;
  final List<CargaBanco> bancos;
  final double interesMesCuotas;
  final double interesPendiente;

  /// Días hasta fin de mes, hoy incluido; 0 si [mes] no es el actual.
  final int diasRestantes;

  const AnaliticaTableroDatos({
    required this.mes,
    ResumenMes? previsto,
    this.nominaPendiente = 0,
    required this.historia,
    required this.categorias,
    required this.categoriasHabituales,
    this.categoriasConTarjeta = const [],
    this.categoriasHabitualesConTarjeta = const [],
    this.totalComprasTarjetaMes = 0,
    required this.extraordinarios,
    required this.salud,
    required this.endeudamiento,
    required this.comprometido,
    required this.capitalPorMes,
    required this.mesCuotas,
    required this.bancos,
    required this.interesMesCuotas,
    required this.interesPendiente,
    required this.diasRestantes,
  }) : previsto = previsto ?? mes;
}

double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

/// Analíticas del mes ('yyyy-MM'). Las cifras del mes salen de [ResumenMensual],
/// igual que Inicio y el reporte.
final analiticaTableroProvider = FutureProvider.autoDispose.family<AnaliticaTableroDatos, String>((ref, mes) async {
  ref.watch(datosVersionProvider);
  final db = DatabaseService.instance;
  final resumen = ResumenMensual.instance;

  ResumenMes desdeCap(String m, Map<String, dynamic> c, {String ingresos = 'ingresos_mes'}) => ResumenMes(
        mes: m,
        ingresos: _num(c[ingresos]),
        gastos: _num(c['total_gastos_fijos']) + _num(c['total_suscripciones']),
        extraordinarios: _num(c['gastos_extraordinarios']),
        cuotas: _num(c['cuotas_tarjetas_mes']),
      );

  final caps = <String, Map<String, dynamic>>{
    for (var k = 5; k >= 0; k--) sumMonths(mes, -k): await resumen.capacidad(sumMonths(mes, -k)),
  };
  // Las suscripciones se estiman en cualquier mes, y una cuota puede ser de un
  // extracto anterior a que se usara la app: ninguna prueba que el mes tenga datos.
  final conDatos = caps.entries
      .skipWhile((e) => _num(e.value['ingresos_mes']) + _num(e.value['total_gastos_fijos']) <= 0)
      .map((e) => desdeCap(e.key, e.value))
      .toList();
  final cap = caps[mes]!;
  final gastos = await resumen.gastosDelMes(mes);
  final comprasTarjetaMes = await db.query(
    "SELECT c.categoria_id, COALESCE(cg.nombre, 'Otros') AS categoria_nombre, c.monto_total AS monto "
    "FROM compras_tarjeta c "
    "JOIN tarjetas_credito t ON t.id = c.tarjeta_id "
    "LEFT JOIN categorias_gasto cg ON cg.id = c.categoria_id "
    "WHERE t.activa = 1 AND substr(c.fecha_compra, 1, 7) = ?",
    [mes],
  );
  bool noEsAutoTc(Map<String, dynamic> g) => !'${g['notas'] ?? ''}'.startsWith('Auto-detectado · TC ');
  final totalComprasTarjetaMes = comprasTarjetaMes.fold<double>(0, (a, c) => a + _num(c['monto']));

  final cuotas = await db.query(
    "SELECT strftime('%Y-%m', q.fecha_vencimiento) AS mes, t.id AS tarjeta_id, t.banco, t.nombre_tarjeta, "
    "t.cupo_total, t.cupo_disponible, SUM(q.valor_capital) AS capital, SUM(q.valor_interes) AS interes, "
    "SUM(q.valor_cuota) AS cuota FROM cuotas_amortizacion q JOIN tarjetas_credito t ON t.id = q.tarjeta_id "
    "WHERE t.activa = 1 AND UPPER(q.estado) <> 'PAGADA' GROUP BY 1, t.id ORDER BY 1, cuota DESC",
  );
  final capital = <String, double>{};
  for (final q in cuotas) {
    capital['${q['mes']}'] = (capital['${q['mes']}'] ?? 0) + _num(q['capital']);
  }
  final mesCuotas = cuotas.isEmpty ? null : '${cuotas.first['mes']}';
  final proximas = [for (final q in cuotas) if (q['mes'] == mesCuotas) q];

  final hoy = DateTime.now();
  return AnaliticaTableroDatos(
    mes: desdeCap(mes, cap),
    previsto: desdeCap(mes, cap, ingresos: 'ingresos_previstos'),
    nominaPendiente: _num(cap['nomina_pendiente']),
    historia: conDatos,
    categorias: CategoriaGasto.agrupar(gastos.filas),
    categoriasHabituales: CategoriaGasto.agrupar(gastos.habituales),
    categoriasConTarjeta: CategoriaGasto.agrupar([
      ...gastos.filas.where(noEsAutoTc),
      ...comprasTarjetaMes,
    ]),
    categoriasHabitualesConTarjeta: CategoriaGasto.agrupar([
      ...gastos.habituales.where(noEsAutoTc),
      ...comprasTarjetaMes,
    ]),
    totalComprasTarjetaMes: totalComprasTarjetaMes,
    extraordinarios: gastos.extraordinarios,
    salud: calculateHealthScore({'capacidad_crediticia': cap, 'totales': await resumen.totales()}),
    endeudamiento: _num(cap['porcentaje_endeudamiento']),
    comprometido: _num(cap['porcentaje_comprometido']),
    capitalPorMes: capital,
    mesCuotas: mesCuotas,
    bancos: [
      for (final q in proximas)
        CargaBanco(
          // «Nu Tarjeta de Credito» ya lleva el banco: no repetirlo.
          '${q['nombre_tarjeta']}'.toLowerCase().startsWith('${q['banco']}'.toLowerCase())
              ? '${q['nombre_tarjeta']}'
              : '${q['banco']} ${q['nombre_tarjeta']}'.trim(),
          _num(q['cuota']),
          porcentaje(_num(q['cupo_total']) - _num(q['cupo_disponible']), _num(q['cupo_total'])).toDouble(),
        ),
    ],
    interesMesCuotas: proximas.fold(0, (a, q) => a + _num(q['interes'])),
    interesPendiente: cuotas.fold(0, (a, q) => a + _num(q['interes'])),
    diasRestantes: mes == mesActual() ? DateTime(hoy.year, hoy.month + 1, 0).day - hoy.day + 1 : 0,
  );
});
