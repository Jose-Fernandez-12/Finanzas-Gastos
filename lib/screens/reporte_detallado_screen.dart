import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import '../widgets/g_donut.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/nivel_riesgo.dart';
import '../core/nomina_prevista.dart';
import '../providers/dashboard_provider.dart';
import '../core/csv_exporter.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/pdf_report_generator.dart';
import '../core/analitica_tablero.dart' show porcentaje;
import '../providers/analytics_tablero_provider.dart';
import '../providers/patrimonio_provider.dart';

const _mesesAbrev = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Reporte detallado · sistema G, con el orden del tablero: descargar PDF, ingresos frente a
/// egresos (donut), tarjetas, metas de ahorro, deudores en mora y cuotas de 45 días.
/// La liquidez a fin de mes se conserva como resumen propio de la app.
class ReporteDetalladoView extends ConsumerWidget {
  final bool embebido;
  const ReporteDetalladoView({super.key, this.embebido = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: dashboardAsync.when(
        skipLoadingOnReload: true,
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(error: err),
        data: (response) {
          final data = response['data'] as Map<String, dynamic>;
          final cap = data['capacidad_crediticia'] as Map<String, dynamic>;

          final ingresos = (cap['ingresos_mes'] as num).toDouble();
          final gastosFijos = (cap['total_gastos_fijos'] as num).toDouble();
          final cuotasTarj = (cap['cuotas_tarjetas_mes'] as num).toDouble();
          final suscripciones = (cap['total_suscripciones'] as num?)?.toDouble() ?? 0.0;
          final totalEgresos = gastosFijos + cuotasTarj + suscripciones;
          final liquidez = (cap['liquidez_disponible'] as num).toDouble();
          final pctEndeudamiento = (cap['porcentaje_endeudamiento'] as num).toDouble();

          final nominaPendiente = (cap['nomina_pendiente'] as num?)?.toDouble() ?? 0.0;

          final totales = data['totales'] as Map<String, dynamic>;
          final totalDeudaTarjetas = (totales['deuda_tarjetas'] as num).toDouble();

          final proximasCuotas = data['proximas_cuotas'] as List<dynamic>;
          final ahorros = data['ahorros'] as List<dynamic>;
          final cuentasMora = data['cuentas_en_mora'] as List<dynamic>;
          final tarjetasData = data['tarjetas'] as List<dynamic>;
          final libre = liquidez > 0 ? liquidez : 0.0;

          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              embebido ? 12 : MediaQuery.of(context).padding.top + 4,
              16,
              100,
            ),
            children: [
              if (!embebido) ...[
                GCabeceraSecundaria(
                  titulo: 'Reporte detallado',
                  tooltipVolver: 'Volver',
                  onVolver: () => Navigator.maybePop(context),
                ),
                const SizedBox(height: 8),
              ],

              // Descargar PDF + Exportar CSV
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: AppTheme.onPrimary,
                        minimumSize: const Size.fromHeight(52),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                      ),
                      onPressed: () async {
                        final enriquecido = Map<String, dynamic>.from(data);
                        try {
                          enriquecido['cuentas'] = await CuentasDao.cuentasConSaldo();
                        } catch (_) {}
                        try {
                          final pat = await ref.read(patrimonioProvider.future);
                          enriquecido['patrimonio_neto'] = {
                            'liquido_neto': pat.actual.liquidoNeto,
                            'total_con_cartera': pat.actual.totalConCartera,
                            'cuentas': pat.actual.cuentas,
                            'ahorros': pat.actual.ahorros,
                            'deuda_tarjetas': pat.actual.deudaTarjetas,
                            'por_cobrar': pat.actual.porCobrar,
                          };
                        } catch (_) {}
                        try {
                          final tab = await ref.read(analiticaTableroProvider(mesActual()).future);
                          enriquecido['categorias'] = [
                            for (final c in tab.categorias) {'nombre': c.nombre, 'valor': c.valor},
                          ];
                        } catch (_) {}
                        if (context.mounted) {
                          await PdfReportGenerator.generateAndSaveReport(context, enriquecido);
                        }
                      },
                      icon: const Icon(Icons.picture_as_pdf_rounded),
                      label: const Text('Descargar PDF', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textPrimary,
                        minimumSize: const Size.fromHeight(52),
                        side: BorderSide(color: AppTheme.borderStrong),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                      ),
                      onPressed: () => CsvExporter.generarYCompartir(context),
                      icon: const Icon(Icons.table_chart_outlined),
                      label: const Text('Exportar CSV', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                    ),
                  ),
                ],
              ),

              // 1. Ingresos frente a egresos (donut: gastos, cuotas, suscripciones y libre)
              _Seccion(titulo: 'Ingresos frente a egresos'),
              GTarjeta(
                child: ingresos > 0
                    ? GDonut(
                        centro: '${porcentaje(libre, ingresos)}%',
                        etiquetaCentro: 'libre',
                        items: [
                          ('Gastos', gastosFijos, AppTheme.chart(3)),
                          ('Cuotas y abonos', cuotasTarj, AppTheme.chart(4)),
                          if (suscripciones > 0) ('Suscripciones', suscripciones, AppTheme.chart(5)),
                          ('Libre', libre, AppTheme.chartHi),
                        ],
                      )
                    : Text('Aún no hay ingresos este mes.', style: AppTheme.cuerpoSecundario),
              ),

              // 2. Liquidez a fin de mes (resumen propio de la app)
              const SizedBox(height: 12),
              GHero(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GEtiqueta('Liquidez a fin de mes'),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        formatCOP(liquidez),
                        style: AppTheme.monoStyle(
                          color: liquidez < 0 ? AppTheme.negColor : AppTheme.heroFg,
                          fontSize: 34,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(child: _Dato(etiqueta: 'Ingresos', valor: formatCOP(ingresos), color: AppTheme.posColor)),
                        Expanded(child: _Dato(etiqueta: 'Egresos', valor: formatCOP(totalEgresos), color: AppTheme.negColor)),
                      ],
                    ),
                    const SizedBox(height: 14),
                    GPildora(
                      'Endeudamiento ${pctEndeudamiento.toStringAsFixed(1)}%',
                      tono: switch (NivelRiesgo.desdePorcentaje(pctEndeudamiento)) {
                        NivelRiesgo.alto => GTono.salida,
                        NivelRiesgo.medio => GTono.alerta,
                        NivelRiesgo.bajo => GTono.entrada,
                      },
                      icono: Icons.analytics_outlined,
                    ),
                    if (nominaPendiente > 0) ...[
                      const SizedBox(height: 6),
                      Text(notaNomina(nominaPendiente), style: AppTheme.cuerpoSecundario),
                    ],
                  ],
                ),
              ),

              // 3. Análisis de tarjetas
              if (tarjetasData.isNotEmpty) ...[
                _Seccion(titulo: 'Análisis de tarjetas', meta: 'Deuda ${formatCOP(totalDeudaTarjetas)}'),
                for (final t in tarjetasData)
                  _FilaTarjeta(mapa: Map<String, dynamic>.from(t)),
              ],

              // 4. Metas de ahorro (con barra, como el tablero)
              if (ahorros.isNotEmpty) ...[
                _Seccion(titulo: 'Metas de ahorro'),
                for (final a in ahorros)
                  _FilaMeta(mapa: Map<String, dynamic>.from(a)),
              ],

              // 5. Atención: deudores en mora (solo si hay)
              if (cuentasMora.isNotEmpty) ...[
                _Seccion(titulo: 'Atención: deudores en mora'),
                GLista(filas: [
                  for (final m in cuentasMora)
                    GFila(
                      leading: const GIcono(Icons.warning_amber_rounded, tono: GTono.alerta),
                      titulo: '${Map<String, dynamic>.from(m)['nombre_deudor']}',
                      meta: 'En mora',
                      trailing: GCifra(
                        formatCOP((Map<String, dynamic>.from(m)['saldo_pendiente'] as num).toDouble()),
                        color: AppTheme.negColor,
                        tamano: 15,
                        peso: FontWeight.w700,
                      ),
                    ),
                ]),
              ],

              // 6. Cuotas · próximos 45 días
              _Seccion(
                titulo: 'Cuotas · próximos 45 días',
                meta: formatCOP(proximasCuotas.fold<double>(
                    0, (s, c) => s + (Map<String, dynamic>.from(c)['valor_cuota'] as num).toDouble())),
              ),
              if (proximasCuotas.isEmpty)
                Text('No hay cuotas en los próximos 45 días.', style: AppTheme.cuerpoSecundario)
              else
                GLista(filas: [
                  for (final c in proximasCuotas) _FilaCuota(mapa: Map<String, dynamic>.from(c)),
                ]),
            ],
          );
        },
      ),
    );
  }
}

class _Seccion extends StatelessWidget {
  final String titulo;
  final String? meta;
  const _Seccion({required this.titulo, this.meta});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 8),
      child: Row(
        children: [
          Expanded(child: GSeccion(titulo: titulo)),
          if (meta != null)
            Text(meta!, style: AppTheme.monoStyle(fontSize: 14, color: AppTheme.textMuted)),
        ],
      ),
    );
  }
}

class _FilaTarjeta extends StatelessWidget {
  final Map<String, dynamic> mapa;
  const _FilaTarjeta({required this.mapa});

  @override
  Widget build(BuildContext context) {
    final cupoTotal = (mapa['cupo_total'] as num).toDouble();
    final cupoDispo = (mapa['cupo_disponible'] as num).toDouble();
    final deuda = cupoTotal - cupoDispo;
    final pct = cupoTotal > 0 ? (deuda / cupoTotal).clamp(0.0, 1.0) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GTarjeta(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('${mapa['nombre_tarjeta']}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                ),
                Text('${(pct * 100).round()}%', style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            GBarra(valor: pct, color: pct > 0.5 ? AppTheme.warnColor : AppTheme.primary, semantica: 'Uso del cupo'),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(child: Text('Deuda ${formatCOP(deuda)}', style: AppTheme.cuerpoSecundario)),
                Text('Disponible ${formatCOP(cupoDispo)}', style: AppTheme.cuerpoSecundario),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Meta de ahorro con barra de avance y su monto (`.li` de metas del tablero).
class _FilaMeta extends StatelessWidget {
  final Map<String, dynamic> mapa;
  const _FilaMeta({required this.mapa});

  @override
  Widget build(BuildContext context) {
    final meta = ((mapa['meta_monto'] ?? mapa['meta']) as num?)?.toDouble() ?? 0;
    final actual = (mapa['monto_actual'] as num?)?.toDouble() ?? 0;
    final nombreRaw = mapa['nombre']?.toString().trim();
    final nombreFallback = mapa['nombre_bolsillo']?.toString().trim();
    final titulo = (nombreRaw != null && nombreRaw.isNotEmpty)
        ? nombreRaw
        : (nombreFallback != null && nombreFallback.isNotEmpty ? nombreFallback : 'Ahorro');
    final pct = meta > 0 ? (actual / meta) : 0.0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GTarjeta(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                ),
                Text('${(pct * 100).round()}%', style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 8),
            GBarra(valor: pct.clamp(0.0, 1.0), color: AppTheme.posColor, semantica: 'Avance de la meta'),
            const SizedBox(height: 6),
            Text(
              meta > 0
                  ? '${formatCOP(actual)} de ${formatCOP(meta)}'
                  : (actual > 0 ? '${formatCOP(actual)} · Sin meta' : 'Sin meta'),
              style: AppTheme.cuerpoSecundario,
            ),
          ],
        ),
      ),
    );
  }
}

/// Cuota de los próximos 45 días con el día del vencimiento en bloque (`.date` del tablero).
class _FilaCuota extends StatelessWidget {
  final Map<String, dynamic> mapa;
  const _FilaCuota({required this.mapa});

  @override
  Widget build(BuildContext context) {
    final fecha = DateTime.tryParse(mapa['fecha_vencimiento']?.toString() ?? '');
    final valor = (mapa['valor_cuota'] as num).toDouble();
    return GFila(
      leading: SizedBox(
        width: 36,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(fecha != null ? '${fecha.day}' : '–', style: AppTheme.monoStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            Text(fecha != null ? _mesesAbrev[fecha.month - 1] : '', style: AppTheme.etiqueta),
          ],
        ),
      ),
      titulo: '${mapa['compra_descripcion'] ?? 'Cuota'}',
      meta: '${mapa['nombre_tarjeta']} · cuota ${mapa['numero_cuota']}',
      trailing: GCifra(formatCOP(valor), tamano: 15, peso: FontWeight.w700),
    );
  }
}

class _Dato extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color color;
  const _Dato({required this.etiqueta, required this.valor, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GEtiqueta(etiqueta),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: GCifra(valor, color: color, tamano: 17, peso: FontWeight.w700),
        ),
      ],
    );
  }
}
