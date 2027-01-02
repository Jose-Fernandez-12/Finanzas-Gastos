import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/formatters.dart';
import '../core/insights_accionables.dart';
import '../core/theme.dart';
import '../models/tarjeta_credito.dart';
import '../providers/datos_version_provider.dart';
import '../providers/insights_provider.dart';
import '../screens/ahorros_screen.dart';
import '../screens/cuentas/bandeja_aclarar_screen.dart';
import '../screens/flujo_caja_screen.dart';
import '../screens/suscripciones_screen.dart';
import '../screens/tarjetas/tarjeta_detalle_screen.dart';
import 'diseno_g.dart';

/// Tarjetas compactas de hallazgos accionables para Inicio (máximo 3 visibles).
class InsightsCards extends ConsumerWidget {
  const InsightsCards({super.key});

  static (IconData, GTono) _estilo(TipoInsight tipo) => switch (tipo) {
        TipoInsight.facturaAlta => (Icons.credit_card_rounded, GTono.alerta),
        TipoInsight.tcSinUsoManejo => (Icons.money_off_rounded, GTono.salida),
        TipoInsight.porAclarar => (Icons.help_outline_rounded, GTono.alerta),
        TipoInsight.suscripcionPendiente => (Icons.autorenew_rounded, GTono.tarjeta),
        TipoInsight.metaSobrecuota => (Icons.savings_outlined, GTono.entrada),
      };

  Future<void> _abrirAccion(
    BuildContext context,
    WidgetRef ref,
    InsightAccionable insight,
  ) async {
    Widget? destino;
    switch (insight.tipo) {
      case TipoInsight.facturaAlta:
        destino = const FlujoCajaScreen();
      case TipoInsight.tcSinUsoManejo:
        if (insight.payload != null) {
          destino = TarjetaDetalleScreen(
            tarjeta: TarjetaCredito.fromMap(insight.payload!),
          );
        }
      case TipoInsight.porAclarar:
        destino = const BandejaAclararScreen();
      case TipoInsight.suscripcionPendiente:
        destino = const SuscripcionesScreen();
      case TipoInsight.metaSobrecuota:
        destino = const AhorrosScreen();
        if (insight.montoSugerido != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cuota sugerida: ${formatCOP(insight.montoSugerido!)}'),
              duration: const Duration(seconds: 4),
            ),
          );
        }
    }
    if (destino == null) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => destino!));
    if (context.mounted) ref.refrescarDatos();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(insightsProvider);
    final insights = async.value;
    if (insights == null || insights.isEmpty) return const SizedBox.shrink();

    final visibles = insights.take(3).toList();
    final extra = insights.length - visibles.length;

    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: GSeccion(titulo: 'Por atender')),
              if (extra > 0)
                Text(
                  '+$extra más',
                  style: AppTheme.etiqueta.copyWith(color: AppTheme.textMuted),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final insight in visibles) ...[
            _TarjetaInsight(
              insight: insight,
              estilo: _estilo(insight.tipo),
              onTap: () => _abrirAccion(context, ref, insight),
              onDismiss: () => ref
                  .read(insightsDescartadosProvider.notifier)
                  .descartar(insight.id),
            ),
            if (insight != visibles.last) const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

class _TarjetaInsight extends StatelessWidget {
  final InsightAccionable insight;
  final (IconData, GTono) estilo;
  final VoidCallback onTap;
  final VoidCallback onDismiss;

  const _TarjetaInsight({
    required this.insight,
    required this.estilo,
    required this.onTap,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      onTap: onTap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GIcono(estilo.$1, tono: estilo.$2, tamano: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  insight.titulo,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  insight.detalle,
                  style: AppTheme.cuerpoSecundario.copyWith(fontSize: 12.5),
                ),
                const SizedBox(height: 6),
                Text(
                  '${insight.accionLabel} →',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryTexto,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Descartar',
            visualDensity: VisualDensity.compact,
            padding: const EdgeInsets.all(6),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: Icon(Icons.close_rounded, size: 18, color: AppTheme.textMuted),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}
