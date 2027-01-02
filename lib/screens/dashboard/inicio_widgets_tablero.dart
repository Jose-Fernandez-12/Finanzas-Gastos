import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/balance_mes.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/proximos_pagos.dart';
import '../../core/theme.dart';
import '../../providers/analytics_tablero_provider.dart';
import '../../providers/datos_version_provider.dart';
import '../../providers/gastos_revisar_provider.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/modal_g.dart';
import '../analytics_screen.dart';
import '../notificaciones/notification_logs_screen.dart';

const _mesesAbrev = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Vista a la que lleva cada cifra del héroe.
enum DestinoHero { cuentas, ingresos, gastos, tarjetas, cobros, ahorros }

/// Héroe de Inicio: lo que hay hoy en las cuentas y de dónde sale. Las cifras
/// grandes de la cuadrícula siempre cuadran con «Disponible hoy»; «de X» y la barra
/// dicen cuánto se espera en el mes. Cada cifra abre su propia vista ([onAbrir]).
class HeroDisponible extends StatelessWidget {
  final BalanceMes balance;
  final void Function(DestinoHero destino)? onAbrir;
  const HeroDisponible({super.key, required this.balance, this.onAbrir});

  @override
  Widget build(BuildContext context) {
    final b = balance;
    final negativo = b.disponible < 0;
    VoidCallback? abrir(DestinoHero d) => onAbrir == null ? null : () => onAbrir!(d);
    final datos = [
      // Sin movimientos sería la misma cifra de «Disponible hoy».
      if (b.apertura.abs() >= 1 && (b.apertura - b.disponible).abs() >= 1)
        _DatoHero(
          icono: Icons.flag_rounded,
          etiqueta: 'Al empezar',
          monto: b.apertura,
          color: AppTheme.heroMuted,
          onTap: abrir(DestinoHero.cuentas),
        ),
      _DatoHero(
        icono: Icons.south_west_rounded,
        etiqueta: 'Ingresos',
        monto: b.entradas - b.cobrosRecibidos,
        previsto: b.entradasPrevistas - b.cobrosRecibidos,
        color: AppTheme.posColor,
        onTap: abrir(DestinoHero.ingresos),
      ),
      _DatoHero(
        icono: Icons.north_east_rounded,
        etiqueta: 'Gastos',
        monto: b.otrasSalidas,
        previsto: b.gastosPrevistos,
        color: AppTheme.segGastos,
        onTap: abrir(DestinoHero.gastos),
      ),
      _DatoHero(
        icono: Icons.credit_card_rounded,
        etiqueta: 'Tarjeta',
        monto: b.pagosTarjeta,
        previsto: b.pagosTarjetaPrevistos,
        color: AppTheme.segCuotas,
        onTap: abrir(DestinoHero.tarjetas),
      ),
      if (b.cobrosRecibidos >= 1)
        _DatoHero(
          icono: Icons.people_alt_rounded,
          etiqueta: 'Cobros',
          monto: b.cobrosRecibidos,
          color: AppTheme.posColor,
          onTap: abrir(DestinoHero.cobros),
        ),
      if (b.aportesAhorro >= 1)
        _DatoHero(
          icono: Icons.savings_rounded,
          etiqueta: 'Aportes',
          monto: b.aportesAhorro,
          color: AppTheme.posColor,
          onTap: abrir(DestinoHero.ahorros),
        ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: abrir(DestinoHero.cuentas),
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            child: SizedBox(
              width: double.infinity,
              child: Column(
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
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        // Con un número impar, la primera celda ocupa toda la fila.
        for (var i = 0; i < datos.length; i += i == 0 && datos.length.isOdd ? 1 : 2) ...[
          if (i > 0) const SizedBox(height: 10),
          if (i == 0 && datos.length.isOdd)
            datos[i]
          else
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: datos[i]),
                  const SizedBox(width: 10),
                  Expanded(child: datos[i + 1]),
                ],
              ),
            ),
        ],
      ],
    );
  }
}

/// Celda del héroe: lo que ya pasó y, si falta algo del mes, cuánto se espera.
class _DatoHero extends StatelessWidget {
  final IconData icono;
  final String etiqueta;
  final double monto;
  final double previsto;
  final Color color;
  final VoidCallback? onTap;

  const _DatoHero({
    required this.icono,
    required this.etiqueta,
    required this.monto,
    this.previsto = 0,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final falta = previsto - monto >= 1;
    final radio = BorderRadius.circular(AppTheme.radiusSm);
    return Material(
      color: AppTheme.heroFg.withAlpha(12),
      borderRadius: radio,
      child: InkWell(
        onTap: onTap,
        borderRadius: radio,
        child: Padding(padding: const EdgeInsets.all(12), child: _contenido(falta)),
      ),
    );
  }

  Widget _contenido(bool falta) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Icon(icono, size: 16, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              etiqueta,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 13, color: AppTheme.heroMuted),
            ),
          ),
        ],
      ),
      const SizedBox(height: 6),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          '${monto < 0 ? '−' : ''}${formatCOP(monto.abs())}',
          style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      if (falta) ...[
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text('de ${formatCOP(previsto)}', style: TextStyle(fontSize: 12, color: AppTheme.heroMuted)),
        ),
        const SizedBox(height: 8),
        GBarra(valor: monto / previsto, color: color, fondo: color.withAlpha(50), semantica: '$etiqueta del mes'),
      ],
    ],
  );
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
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationLogsScreen())),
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
                  child: LineChart(
                    LineChartData(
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
                    ),
                  ),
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
            Row(
              children: [
                Expanded(
                  child: Text(g.nombre, style: AppTheme.cuerpo.copyWith(fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 12),
                GCifra(formatCOP(g.monto), tamano: 15),
              ],
            ),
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

/// Próximos pagos de tarjeta: una fila por extracto, con su total y cuánto falta.
class ProximosPagos extends StatelessWidget {
  final List<ProximoPago> pagos;
  final ValueChanged<int> onAbrir;
  const ProximosPagos({super.key, required this.pagos, required this.onAbrir});

  @override
  Widget build(BuildContext context) {
    final hoy = DateTime.now();
    return GLista(
      filas: [
        for (final p in pagos)
          GFila(
            leading: _Fecha(fecha: p.fecha, urgente: p.fecha.difference(hoy).inDays < 5),
            titulo: p.tarjeta,
            meta:
                '${p.compras.length == 1 ? p.compras.single : '${p.compras.length} cuotas'} · ${cuantoFalta(p.fecha, hoy)}',
            trailing: GCifra(formatCOP(p.monto), peso: FontWeight.w700),
            chevron: true,
            onTap: () => onAbrir(p.tarjetaId),
          ),
      ],
    );
  }
}

/// Día y mes en un cuadro; en ámbar si el pago está cerca.
class _Fecha extends StatelessWidget {
  final DateTime fecha;
  final bool urgente;
  const _Fecha({required this.fecha, required this.urgente});

  @override
  Widget build(BuildContext context) {
    final partes = formatDiaMes(fecha).split(' ');
    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: urgente ? AppTheme.warnSoft : AppTheme.bgCardWarm,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            partes.first,
            style: AppTheme.monoStyle(
              color: urgente ? AppTheme.warnColor : AppTheme.textPrimary,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            partes.last,
            style: TextStyle(fontSize: 12, color: urgente ? AppTheme.warnColor : AppTheme.textMuted),
          ),
        ],
      ),
    );
  }
}
