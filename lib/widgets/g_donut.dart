import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/analitica_tablero.dart' show porcentaje;

/// Donut con leyenda (`donutBlock()` del tablero). Sistema G: colores de `AppTheme.chart(i)`
/// llegan por el llamador; la cifra central va en mono.
class GDonut extends StatelessWidget {
  /// (etiqueta, valor, color) por sección.
  final List<(String, double, Color)> items;
  final String centro;
  final String etiquetaCentro;
  final void Function(String label)? onSliceTap;
  const GDonut({
    super.key,
    required this.items,
    required this.centro,
    required this.etiquetaCentro,
    this.onSliceTap,
  });

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (a, i) => a + i.$2);
    return Row(
      children: [
        SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 40,
                startDegreeOffset: -90,
                pieTouchData: PieTouchData(
                  enabled: onSliceTap != null,
                  touchCallback: onSliceTap == null
                      ? null
                      : (event, response) {
                          if (event is! FlTapUpEvent) return;
                          final idx = response?.touchedSection?.touchedSectionIndex ?? -1;
                          if (idx >= 0 && idx < items.length) {
                            onSliceTap!(items[idx].$1);
                          }
                        },
                ),
                sections: [
                  for (final it in items)
                    PieChartSectionData(color: it.$3, value: it.$2, radius: 14, showTitle: false),
                ],
              )),
              IgnorePointer(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  // El hueco mide 80: la cifra se reduce para no pisar el anillo.
                  SizedBox(
                    width: 68,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(centro, style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  ),
                  Text(etiquetaCentro, style: AppTheme.etiqueta),
                ]),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppTheme.espacioLg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: onSliceTap == null ? null : () => onSliceTap!(it.$1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: it.$3, borderRadius: BorderRadius.circular(3)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(it.$1,
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.cuerpoSecundario),
                            ),
                            Text('${porcentaje(it.$2, total)}%',
                                style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
