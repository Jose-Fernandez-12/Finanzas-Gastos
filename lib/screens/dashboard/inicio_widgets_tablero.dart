import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/balance_mes.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/theme.dart';
import '../../providers/analytics_tablero_provider.dart';
import '../../providers/datos_version_provider.dart';
import '../../providers/gastos_revisar_provider.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/modal_g.dart';
import '../analytics_screen.dart';
import '../notificaciones/notification_logs_screen.dart';

const _mesesAbrev = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Héroe de Inicio: lo que hay hoy en las cuentas y de dónde sale. Las líneas
/// siempre suman la cifra grande; el detalle está en «Salidas del mes».
class HeroDisponible extends StatelessWidget {
  final BalanceMes balance;
  final int diasRestantes;
  const HeroDisponible({super.key, required this.balance, required this.diasRestantes});

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final negativo = b.disponible < 0;

    Widget linea(String texto, double monto, [Color? color]) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(color: color ?? AppTheme.heroMuted, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(texto, style: TextStyle(fontSize: 14, color: AppTheme.heroMuted))),
              const SizedBox(width: 8),
              Text(
                '${monto < 0 ? '−' : '+'}${formatCOP(monto.abs())}',
                style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 14, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const GEtiqueta('Disponible hoy'),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${negativo ? '−' : ''}${formatCOP(b.disponible.abs())}',
            style: AppTheme.monoStyle(
              color: negativo ? AppTheme.negColor : AppTheme.heroNum,
              fontSize: 36,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text('en tus cuentas', style: TextStyle(fontSize: 14, color: AppTheme.heroMuted)),
        const SizedBox(height: 16),
        GReparto(partes: [
          (b.otrasSalidas, AppTheme.segGastos),
          (b.pagosTarjeta, AppTheme.segCuotas),
          if (b.aportesAhorro >= 1) (b.aportesAhorro, AppTheme.posColor),
          (b.disponible > 0 ? b.disponible : 0, AppTheme.segLibre),
        ]),
        const SizedBox(height: 8),
        if (b.apertura.abs() >= 1) linea('Tenías al empezar', b.apertura),
        if (b.cobrosRecibidos >= 1) ...[
          linea('Ingresos', b.entradas - b.cobrosRecibidos),
          linea('Cobros recibidos', b.cobrosRecibidos),
        ] else
          linea('Ingresos', b.entradas),
        linea('Gastos', -b.otrasSalidas, AppTheme.segGastos),
        linea('Pagos de tarjeta', -b.pagosTarjeta, AppTheme.segCuotas),
        if (b.aportesAhorro >= 1) linea('Aportes a ahorros', -b.aportesAhorro, AppTheme.posColor),
        const SizedBox(height: 8),
        Container(height: 1, color: AppTheme.borderSoft),
        const SizedBox(height: 10),
        if (b.porPagar >= 1) ...[
          Text('Falta por pagar este mes: ${formatCOP(b.porPagar)}',
              style: TextStyle(fontSize: 13, color: AppTheme.heroMuted)),
          const SizedBox(height: 4),
        ],
        Text('Libre por día: ${formatCOP(b.libreDiario(diasRestantes))} hasta fin de mes',
            style: TextStyle(fontSize: 13, color: AppTheme.heroMuted)),
      ],
    );
  }
}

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

/// «Balance por mes» (tablero, `vInicio`): línea mensual de ingresos − gastos − cuotas,
/// con la diferencia frente al mes anterior. Solo cuenta meses con datos: con uno no hay
/// nada que comparar y no se muestra.
class LiquidezSeisMeses extends ConsumerWidget {
  const LiquidezSeisMeses({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(analiticaTableroProvider(mesActual()));
    return async.when(
      skipLoadingOnReload: true,
      loading: () => const SizedBox.shrink(),
      error: (e, st) => const SizedBox.shrink(),
      data: (d) {
        final hs = d.historia;
        if (hs.length < 2) return const SizedBox.shrink();
        final lq = [for (final m in hs) m.liquidez];
        final dl = lq[lq.length - 1] - lq[lq.length - 2];
        final actual = d.mes.liquidez;
        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: GTarjeta(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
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
                          GEtiqueta('Balance por mes · últimos ${hs.length}'),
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

/// Gastos que parecen rechazados o repetidos, para quitarlos o confirmarlos.
class AvisoGastosRevisar extends ConsumerWidget {
  const AvisoGastosRevisar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(gastosRevisarProvider).value ?? const [];
    if (lista.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GAviso(
        icono: Icons.rule_rounded,
        tono: GTono.alerta,
        titulo: lista.length == 1 ? '1 gasto por revisar' : '${lista.length} gastos por revisar',
        meta: lista.length == 1 ? lista.first.nombre : 'Podrían estar rechazados o repetidos',
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => const _HojaRevisar(),
        ),
      ),
    );
  }
}

class _HojaRevisar extends ConsumerWidget {
  const _HojaRevisar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lista = ref.watch(gastosRevisarProvider).value ?? const [];
    Future<void> resolver(Future<void> accion) async {
      final ultimo = lista.length == 1;
      final nav = Navigator.of(context);
      await accion;
      ref.refrescarDatos();
      if (ultimo) nav.pop();
    }

    return GHoja(
      titulo: 'Gastos por revisar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final g in lista) ...[
            Row(children: [
              Expanded(child: Text(g.nombre, style: AppTheme.cuerpo.copyWith(fontWeight: FontWeight.w600))),
              const SizedBox(width: 12),
              GCifra(formatCOP(g.monto), tamano: 15),
            ]),
            const SizedBox(height: 4),
            Text(g.motivo.texto, style: AppTheme.cuerpoSecundario),
            const SizedBox(height: AppTheme.espacioMd),
            GAcciones(
              textoSecundario: 'Es correcto',
              onSecundario: () => resolver(marcarGastoCorrecto(g.id)),
              textoPrincipal: 'Quitar gasto',
              onPrincipal: () => resolver(LocalRepository.instance.deleteGastoFijo(g.id)),
            ),
            const SizedBox(height: AppTheme.espacioLg),
          ],
        ],
      ),
    );
  }
}
