import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../providers/logros_provider.dart';


/// Trofeos y misiones · sistema G (tablero Open Design): anillo de progreso,
/// logros en progreso y completados.
class TrofeosScreen extends ConsumerWidget {
  const TrofeosScreen({super.key});

  static const Map<String, IconData> _iconMap = {
    'flag': Icons.flag_rounded,
    'favorite': Icons.favorite_rounded,
    'stars': Icons.stars_rounded,
    'verified': Icons.verified_rounded,
    'savings': Icons.savings_rounded,
    'account_balance': Icons.account_balance_rounded,
    'workspace_premium': Icons.workspace_premium_rounded,
    'lock_open': Icons.lock_open_rounded,
    'water_drop': Icons.water_drop_rounded,
    'credit_score': Icons.credit_score_rounded,
    'emoji_events': Icons.emoji_events_rounded,
    'verified_user': Icons.verified_user_rounded,
    'folder_special': Icons.folder_special_rounded,
    'military_tech': Icons.military_tech_rounded,
    'credit_card': Icons.credit_card_rounded,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logrosAsync = ref.watch(logrosProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: logrosAsync.when(
        skipLoadingOnReload: true,
        loading: () => const EstadoCargando(),
        error: (e, _) => EstadoError(error: e),
        data: (logros) {
          final completados = logros.where((l) => l.completado).toList();
          final pendientes = logros.where((l) => !l.completado).toList();
          final pct = logros.isNotEmpty ? completados.length / logros.length : 0.0;

          return ListView(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
            children: [
              GCabeceraSecundaria(
                titulo: 'Trofeos y misiones',
                tooltipVolver: 'Volver',
                onVolver: () => Navigator.maybePop(context),
              ),
              const SizedBox(height: 8),
              GHero(
                child: Row(
                  children: [
                    SizedBox(
                      width: 72,
                      height: 72,
                      child: CustomPaint(
                        painter: _AnilloPainter(progress: pct, color: AppTheme.primary),
                        child: Center(
                          child: Icon(Icons.emoji_events_rounded, color: AppTheme.primaryTexto, size: 28),
                        ),
                      ),
                    ),
                    const SizedBox(width: 18),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '${completados.length} de ${logros.length}',
                              style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 30, fontWeight: FontWeight.w700),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            completados.length == logros.length && logros.isNotEmpty
                                ? '¡Has completado todas las misiones!'
                                : 'Sigue avanzando para desbloquear más logros.',
                            style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              if (pendientes.isNotEmpty) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: GSeccion(titulo: 'En progreso'),
                ),
                const SizedBox(height: 8),
                GLista(filas: [for (final l in pendientes) _FilaLogro(logro: l, iconMap: _iconMap)]),
              ],

              Padding(
                padding: const EdgeInsets.only(top: 20),
                child: GSeccion(titulo: 'Completados'),
              ),
              const SizedBox(height: 8),
              if (completados.isEmpty)
                GTarjeta(
                  child: Text('Aún no completas logros.', style: TextStyle(fontSize: 14, color: AppTheme.textSecondary)),
                )
              else
                GLista(filas: [for (final l in completados) _FilaLogro(logro: l, iconMap: _iconMap)]),
            ],
          );
        },
      ),
    );
  }
}

/// Fila de un logro: icono, descripción, barra si falta y estado.
class _FilaLogro extends StatelessWidget {
  final LogroEstado logro;
  final Map<String, IconData> iconMap;

  const _FilaLogro({required this.logro, required this.iconMap});

  @override
  Widget build(BuildContext context) {
    final icon = iconMap[logro.icono] ?? Icons.emoji_events_rounded;
    final hecho = logro.completado;
    return GFila(
      leading: GIcono(icon, tono: hecho ? GTono.entrada : GTono.neutral),
      titulo: logro.titulo,
      meta: logro.descripcion,
      trailing: hecho
          ? Icon(Icons.check_circle_rounded, color: AppTheme.posColor, size: 22)
          : Text('${(logro.porcentaje * 100).round()}%',
              style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w700, color: AppTheme.textSecondary)),
    );
  }
}

/// Anillo de progreso del héroe.
class _AnilloPainter extends CustomPainter {
  final double progress;
  final Color color;
  const _AnilloPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width / 2) - 5;

    final bgPaint = Paint()
      ..color = AppTheme.bgCardWarm
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6;
    canvas.drawCircle(center, radius, bgPaint);

    final fgPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      fgPaint,
    );
  }

  @override
  bool shouldRepaint(_AnilloPainter old) => old.progress != progress || old.color != color;
}
