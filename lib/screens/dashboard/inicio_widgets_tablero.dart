import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../providers/analytics_tablero_provider.dart';
import '../../widgets/diseno_g.dart';
import '../analytics_screen.dart';
import '../notificaciones/notification_logs_screen.dart';

const _mesesAbrev = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// «Detectamos un gasto» (tablero, `vInicio`): aviso con el último gasto por revisar.
/// Al tocarlo abre el log de notificaciones, donde se registra o se descarta.
class AvisoGastoDetectado extends StatelessWidget {
  final Map<String, dynamic> gasto;
  const AvisoGastoDetectado({super.key, required this.gasto});

  @override
  Widget build(BuildContext context) {
    final comercio = (gasto['comercio_detectado'] ?? gasto['app_label'] ?? 'Notificación').toString();
    final monto = (gasto['monto_detectado'] as num?)?.toDouble() ?? 0;
    final fecha = gasto['creado_en']?.toString() ?? '';
    return GestureDetector(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotificationLogsScreen()),
      ),
      child: GTarjeta(
        child: Row(
          children: [
            const GIcono(Icons.notifications_active_rounded, tono: GTono.alerta),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Detectamos un gasto', style: AppTheme.tituloSeccion),
                  const SizedBox(height: 2),
                  Text(
                    '$comercio · ${formatCOP(monto)}${fecha.isNotEmpty ? ' · $fecha' : ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.cuerpoSecundario,
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
          ],
        ),
      ),
    );
  }
}

/// «Liquidez · últimos 6 meses» (tablero, `vInicio`): línea mensual de ingresos − gastos − cuotas,
/// con la diferencia frente al mes anterior. Usa el historial de Analíticas (solo lectura).
class LiquidezSeisMeses extends ConsumerWidget {
  const LiquidezSeisMeses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(analiticaTableroProvider);
    return async.when(
      loading: () => const SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
      error: (e, st) => const SizedBox.shrink(),
      data: (d) {
        final hs = d.historia;
        if (hs.length < 2) return const SizedBox.shrink();
        final lq = [for (final m in hs) m.liquidez];
        final dl = lq[lq.length - 1] - lq[lq.length - 2];
        final actual = d.mes.liquidez;
        return GestureDetector(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
          child: GTarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const GEtiqueta('Liquidez · últimos 6 meses'),
                          const SizedBox(height: 4),
                          Text(formatCOP(actual), style: AppTheme.tituloSeccion),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (dl >= 0 ? AppTheme.posColor : AppTheme.negColor).withAlpha(30),
                        borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                      ),
                      child: Text(
                        '${dl >= 0 ? '+' : '−'}${formatCOP(dl.abs())} vs ${_mesesAbrev[_mesIndice(hs[hs.length - 2].mes)]}',
                        style: AppTheme.monoStyle(
                          color: dl >= 0 ? AppTheme.posColor : AppTheme.negColor,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 120,
                  child: LineChart(LineChartData(
                    gridData: const FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          // Un título por mes (fl_chart pide posiciones fraccionarias si no se fija).
                          interval: 1,
                          getTitlesWidget: (v, _) {
                            if (v != v.roundToDouble()) return const SizedBox.shrink();
                            final i = v.toInt();
                            if (i < 0 || i >= hs.length) return const SizedBox.shrink();
                            return Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Text(_mesesAbrev[_mesIndice(hs[i].mes)], style: AppTheme.etiqueta),
                            );
                          },
                        ),
                      ),
                    ),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [for (var i = 0; i < lq.length; i++) FlSpot(i.toDouble(), lq[i])],
                        isCurved: false,
                        color: AppTheme.chartHi,
                        barWidth: 3,
                        dotData: const FlDotData(show: true),
                      ),
                    ],
                  )),
                ),
                const SizedBox(height: 6),
                Text('Ver analíticas completas', style: AppTheme.cuerpoSecundario),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// 'yyyy-MM' → índice 0..11.
int _mesIndice(String ym) => int.parse(ym.substring(5, 7)) - 1;
