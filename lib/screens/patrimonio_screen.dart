import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../core/patrimonio_neto.dart';
import '../core/theme.dart';
import '../providers/datos_version_provider.dart';
import '../providers/patrimonio_provider.dart';
import '../widgets/diseno_g.dart';
import '../widgets/estados.dart';

const _mesesCorto = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

String _etiquetaMes(DateTime m) => '${_mesesCorto[m.month - 1]} ${m.year % 100}';

String _conSigno(double v) => '${v < 0 ? '−' : v > 0 ? '+' : ''}${formatCOP(v.abs())}';

String _monto(double v) => '${v < 0 ? '−' : ''}${formatCOP(v.abs())}';

void abrirPatrimonio(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const PatrimonioScreen()));

/// Tarjeta compacta de Inicio con acceso a [PatrimonioScreen].
class TarjetaPatrimonioNeto extends ConsumerWidget {
  const TarjetaPatrimonioNeto({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(patrimonioProvider);
    final datos = async.value;
    if (datos == null) return const SizedBox.shrink();

    final a = datos.actual;
    final variacion = datos.variacionUltimoMes;
    final negativo = a.liquidoNeto < 0;

    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GTarjeta(
        onTap: () => abrirPatrimonio(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                const Expanded(child: GEtiqueta('Patrimonio neto')),
                if (variacion.abs() >= 1)
                  GPildora(
                    '${_conSigno(variacion)} mes',
                    tono: variacion > 0 ? GTono.entrada : GTono.salida,
                  ),
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted, size: 20),
              ],
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: GCifra(
                _monto(a.liquidoNeto),
                tamano: 26,
                peso: FontWeight.w700,
                color: negativo ? AppTheme.negColor : AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              a.porCobrar > 0.5
                  ? 'Líquido neto · Con cartera: ${_monto(a.totalConCartera)}'
                  : 'Cuentas + ahorros − deuda de tarjetas',
              style: AppTheme.cuerpoSecundario,
            ),
          ],
        ),
      ),
    );
  }
}

/// Pantalla de patrimonio neto real: separa líquido vs cartera, gráfica mensual y desglose.
class PatrimonioScreen extends ConsumerStatefulWidget {
  const PatrimonioScreen({super.key});

  @override
  ConsumerState<PatrimonioScreen> createState() => _PatrimonioScreenState();
}

class _PatrimonioScreenState extends ConsumerState<PatrimonioScreen> {
  bool _mostrarCartera = true;

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(patrimonioProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: async.when(
        skipLoadingOnReload: true,
        loading: () => const EstadoCargando(),
        error: (e, _) => EstadoError(error: e, onReintentar: () => ref.refrescarDatos()),
        data: (d) => _contenido(d),
      ),
    );
  }

  Widget _contenido(DatosPatrimonio d) {
    final a = d.actual;
    final variacion = d.variacionUltimoMes;
    final negLiquido = a.liquidoNeto < 0;

    return RefreshIndicator(
      color: AppTheme.primary,
      onRefresh: () async => ref.refrescarDatos(),
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
        children: [
          GCabeceraSecundaria(
            titulo: 'Patrimonio neto',
            tooltipVolver: 'Volver',
            onVolver: () => Navigator.maybePop(context),
          ),
          const SizedBox(height: 8),
          GHero(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const GEtiqueta('Patrimonio líquido neto'),
                const SizedBox(height: 6),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    _monto(a.liquidoNeto),
                    style: AppTheme.monoStyle(
                      color: negLiquido ? AppTheme.negColor : AppTheme.heroNum,
                      fontSize: 34,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Cuentas + ahorros − deuda de tarjetas',
                  style: TextStyle(fontSize: 13, color: AppTheme.heroMuted),
                ),
                if (variacion.abs() >= 1) ...[
                  const SizedBox(height: 10),
                  GPildora(
                    '${_conSigno(variacion)} frente al mes pasado',
                    tono: variacion > 0 ? GTono.entrada : GTono.salida,
                    icono: variacion > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                  ),
                ],
                const SizedBox(height: 14),
                Container(height: 1, color: AppTheme.borderSoft),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Patrimonio total con cartera',
                            style: TextStyle(fontSize: 13, color: AppTheme.heroMuted),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _monto(a.totalConCartera),
                            style: AppTheme.monoStyle(
                              color: a.totalConCartera < 0 ? AppTheme.negColor : AppTheme.heroFg,
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('Por cobrar', style: TextStyle(fontSize: 12, color: AppTheme.heroMuted)),
                        Text(
                          '+${formatCOP(a.porCobrar)}',
                          style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          // Resumen en 2x2: Cuentas / Ahorros / Deuda TC / Por cobrar
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: GEstadistica(
                    etiqueta: 'Cuentas',
                    valor: _monto(a.cuentas),
                    color: a.cuentas < 0 ? AppTheme.negColor : AppTheme.posColor,
                    tamano: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GEstadistica(
                    etiqueta: 'Ahorros',
                    valor: formatCOP(a.ahorros),
                    color: AppTheme.posColor,
                    tamano: 18,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: GEstadistica(
                    etiqueta: 'Deuda tarjetas',
                    valor: a.deudaTarjetas > 0 ? '−${formatCOP(a.deudaTarjetas)}' : formatCOP(0),
                    color: a.deudaTarjetas > 0 ? AppTheme.negColor : AppTheme.textPrimary,
                    tamano: 18,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GEstadistica(
                    etiqueta: 'Por cobrar',
                    valor: formatCOP(a.porCobrar),
                    color: AppTheme.textPrimary,
                    tamano: 18,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          GSeccion(
            titulo: 'Evolución mensual',
            accionLabel: _mostrarCartera ? 'Ocultar cartera' : 'Ver con cartera',
            onAccion: () => setState(() => _mostrarCartera = !_mostrarCartera),
          ),
          const SizedBox(height: 8),
          GTarjeta(
            padding: const EdgeInsets.fromLTRB(12, 16, 26, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 16,
                  runSpacing: 6,
                  children: [
                    _LeyendaLinea(color: AppTheme.chartHi, texto: 'Líquido neto'),
                    if (_mostrarCartera)
                      _LeyendaLinea(color: AppTheme.posColor, texto: 'Total con cartera', punteada: true),
                  ],
                ),
                const SizedBox(height: 14),
                _GraficaPatrimonio(serie: d.serie, mostrarCartera: _mostrarCartera),
                const SizedBox(height: 8),
                Text(
                  'Reconstruido hacia atrás desde tus saldos de hoy sin duplicar transferencias, aportes ni cobros.',
                  style: AppTheme.cuerpoSecundario,
                ),
              ],
            ),
          ),
          if (d.cuentas.isNotEmpty) ...[
            const SizedBox(height: 20),
            const GSeccion(titulo: 'Cuentas'),
            const SizedBox(height: 8),
            _DesgloseLista(items: d.cuentas, icono: Icons.account_balance_rounded, tono: GTono.entrada),
          ],
          if (d.ahorros.isNotEmpty) ...[
            const SizedBox(height: 20),
            const GSeccion(titulo: 'Ahorros'),
            const SizedBox(height: 8),
            _DesgloseLista(items: d.ahorros, icono: Icons.savings_rounded, tono: GTono.entrada),
          ],
          if (d.tarjetas.isNotEmpty) ...[
            const SizedBox(height: 20),
            const GSeccion(titulo: 'Deuda en tarjetas'),
            const SizedBox(height: 8),
            _DesgloseLista(
              items: d.tarjetas,
              icono: Icons.credit_card_rounded,
              tono: GTono.salida,
              esDeuda: true,
            ),
          ],
          if (d.porCobrar.isNotEmpty) ...[
            const SizedBox(height: 20),
            const GSeccion(titulo: 'Cartera por cobrar'),
            const SizedBox(height: 8),
            _DesgloseLista(items: d.porCobrar, icono: Icons.people_outline_rounded, tono: GTono.neutral),
          ],
        ],
      ),
    );
  }
}

class _DesgloseLista extends StatelessWidget {
  final List<({String nombre, double monto})> items;
  final IconData icono;
  final GTono tono;
  final bool esDeuda;

  const _DesgloseLista({
    required this.items,
    required this.icono,
    required this.tono,
    this.esDeuda = false,
  });

  @override
  Widget build(BuildContext context) {
    return GLista(
      filas: [
        for (final item in items)
          GFila(
            leading: GIcono(icono, tono: esDeuda && item.monto <= 0.5 ? GTono.neutral : tono),
            titulo: item.nombre,
            trailing: GCifra(
              esDeuda && item.monto > 0.5 ? '−${formatCOP(item.monto)}' : _monto(item.monto),
              color: esDeuda && item.monto > 0.5
                  ? AppTheme.negColor
                  : item.monto < 0
                      ? AppTheme.negColor
                      : null,
            ),
          ),
      ],
    );
  }
}

class _LeyendaLinea extends StatelessWidget {
  final Color color;
  final String texto;
  final bool punteada;

  const _LeyendaLinea({required this.color, required this.texto, this.punteada = false});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 3,
          decoration: BoxDecoration(
            color: punteada ? color.withAlpha(180) : color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 6),
        Text(texto, style: AppTheme.etiqueta),
      ],
    );
  }
}

class _GraficaPatrimonio extends StatelessWidget {
  final List<PuntoPatrimonio> serie;
  final bool mostrarCartera;

  const _GraficaPatrimonio({required this.serie, required this.mostrarCartera});

  @override
  Widget build(BuildContext context) {
    if (serie.isEmpty) {
      return SizedBox(
        height: 120,
        child: Center(child: Text('Sin historial suficiente aún.', style: AppTheme.cuerpoSecundario)),
      );
    }

    final valores = <double>[
      for (final p in serie) p.valores.liquidoNeto,
      if (mostrarCartera)
        for (final p in serie) p.valores.totalConCartera,
    ];
    final maxV = math.max(0.0, valores.reduce(math.max));
    final minV = math.min(0.0, valores.reduce(math.min));
    final rango = math.max(1.0, maxV - minV);
    final pasoX = serie.length <= 4 ? 1.0 : (serie.length / 4).ceilToDouble();

    return SizedBox(
      height: 190,
      child: LineChart(
        LineChartData(
          minX: 0,
          maxX: math.max(1, serie.length - 1).toDouble(),
          minY: minV - rango * 0.08,
          maxY: maxV + rango * 0.1,
          gridData: const FlGridData(show: false),
          borderData: FlBorderData(show: false),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              if (minV < 0)
                HorizontalLine(y: 0, color: AppTheme.negColor.withAlpha(130), strokeWidth: 1, dashArray: [4, 4]),
            ],
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 58,
                interval: rango / 3,
                getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                    ? const SizedBox.shrink()
                    : Text(formatCorto(v), maxLines: 1, style: AppTheme.etiqueta),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 28,
                interval: pasoX,
                getTitlesWidget: (v, meta) {
                  final i = v.round();
                  if (i < 0 || i >= serie.length || (v - i).abs() > 0.01) {
                    return const SizedBox.shrink();
                  }
                  return SideTitleWidget(
                    axisSide: meta.axisSide,
                    space: 6,
                    fitInside: SideTitleFitInsideData.fromTitleMeta(meta),
                    child: Text(_etiquetaMes(serie[i].mes), maxLines: 1, style: AppTheme.etiqueta),
                  );
                },
              ),
            ),
          ),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              fitInsideHorizontally: true,
              fitInsideVertically: true,
              getTooltipColor: (_) => AppTheme.textPrimary,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${_etiquetaMes(serie[s.x.toInt()].mes)} · ${s.barIndex == 0 ? 'Líquido' : 'Con cartera'}\n${_monto(s.y)}',
                    TextStyle(color: AppTheme.bgCard, fontWeight: FontWeight.w600, fontSize: 12),
                  ),
              ],
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: [for (final (i, p) in serie.indexed) FlSpot(i.toDouble(), p.valores.liquidoNeto)],
              isCurved: true,
              preventCurveOverShooting: true,
              color: AppTheme.chartHi,
              barWidth: 3,
              dotData: FlDotData(show: serie.length <= 6),
              belowBarData: BarAreaData(show: true, color: AppTheme.chartHi.withAlpha(26)),
            ),
            if (mostrarCartera)
              LineChartBarData(
                spots: [for (final (i, p) in serie.indexed) FlSpot(i.toDouble(), p.valores.totalConCartera)],
                isCurved: true,
                preventCurveOverShooting: true,
                color: AppTheme.posColor,
                barWidth: 2,
                dashArray: [6, 4],
                dotData: FlDotData(show: serie.length <= 6),
              ),
          ],
        ),
      ),
    );
  }
}
