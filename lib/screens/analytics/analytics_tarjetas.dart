part of '../analytics_screen.dart';

/// Radar de gastos hormiga. Los demás módulos están en `analytics_tablero.dart`.
extension _AnalyticsTarjetas on _AnalyticsScreenState {
  Widget _buildRadarHormigaCard(Map<String, dynamic> radar) {
    final double anual = (radar['total_anual'] as num?)?.toDouble() ?? 0.0;
    final List<dynamic> lista = radar['lista'] as List<dynamic>? ?? [];

    return GTarjeta(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.bug_report_rounded, color: AppTheme.colorGastos, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text('A este ritmo son ${formatCOP(anual)} al año',
                style: TextStyle(color: AppTheme.colorGastos, fontWeight: FontWeight.w700, fontSize: 13))),
          ]),
          const SizedBox(height: 14),
          if (lista.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('¡Excelente! No hemos detectado suscripciones ni gastos hormiga recurrentes.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            )
          else
            ListView.separated(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: lista.length > 5 ? 5 : lista.length,
              separatorBuilder: (_, _) => Divider(color: AppTheme.borderLight, height: 16),
              itemBuilder: (context, idx) {
                final item = lista[idx] as Map<String, dynamic>;
                final nombre = item['nombre'] as String? ?? '';
                final cant = item['cantidad'] as int? ?? 1;
                final tot = (item['total'] as num?)?.toDouble() ?? 0.0;
                final an = (item['anualizado'] as num?)?.toDouble() ?? 0.0;
                return Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.colorDeudas)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(nombre, style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('$cant registro${cant > 1 ? 's' : ''} en los últimos 90 días', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                    ])),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(formatCOP(tot), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                      Text('${formatCOP(an)} / año', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary, letterSpacing: -0.2),
    );
  }
}
