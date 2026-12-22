import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/dashboard_provider.dart';
import '../core/pdf_report_generator.dart';

/// Reporte detallado · sistema G: liquidez de fin de mes, balance de ingresos y
/// egresos, tarjetas, cuotas, ahorros y cuentas por cobrar. Exporta a PDF.
class ReporteDetalladoView extends ConsumerWidget {
  const ReporteDetalladoView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: dashboardAsync.when(
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(error: err),
        data: (response) {
          final data = response['data'] as Map<String, dynamic>;
          final cap = data['capacidad_crediticia'] as Map<String, dynamic>;

          final ingresos = (cap['ingresos_mes'] as num).toDouble();
          final gastosFijos = (cap['total_gastos_fijos'] as num).toDouble();
          final cuotasTarj = (cap['cuotas_tarjetas_mes'] as num).toDouble();
          final totalEgresos = gastosFijos + cuotasTarj;
          final liquidez = (cap['liquidez_disponible'] as num).toDouble();
          final pctEndeudamiento = (cap['porcentaje_endeudamiento'] as num).toDouble();

          final totales = data['totales'] as Map<String, dynamic>;
          final totalAhorros = (totales['total_ahorros'] as num).toDouble();
          final totalCuentasCobrar = (totales['cuentas_cobrar'] as num).toDouble();
          final deudaTarjetas = (totales['deuda_tarjetas'] as num).toDouble();

          final proximasCuotas = data['proximas_cuotas'] as List<dynamic>;
          final ahorros = data['ahorros'] as List<dynamic>;
          final cuentasMora = data['cuentas_en_mora'] as List<dynamic>;
          final tarjetasData = data['tarjetas'] as List<dynamic>;

          return Stack(
            children: [
              ListView(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 100),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Reporte detallado',
                    tooltipVolver: 'Volver',
                    onVolver: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(height: 8),

                  // 1. Resumen ejecutivo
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
                              color: liquidez < 0 ? AppTheme.negColor : AppTheme.textPrimary,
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
                        Row(
                          children: [
                            GPildora(
                              'Endeudamiento ${pctEndeudamiento.toStringAsFixed(1)}%',
                              tono: pctEndeudamiento > 60
                                  ? GTono.salida
                                  : pctEndeudamiento > 40
                                      ? GTono.alerta
                                      : GTono.entrada,
                              icono: Icons.analytics_outlined,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // 2. Balance ingresos vs egresos
                  if (ingresos > 0 || totalEgresos > 0) ...[
                    _Seccion(titulo: 'Ingresos frente a egresos'),
                    GTarjeta(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          GReparto(partes: [
                            (ingresos, AppTheme.posColor),
                            (totalEgresos, AppTheme.negColor),
                          ]),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _Clave(color: AppTheme.posColor, texto: 'Ingresos'),
                              const SizedBox(width: 16),
                              _Clave(color: AppTheme.negColor, texto: 'Egresos'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  // 3. Tarjetas
                  if (tarjetasData.isNotEmpty) ...[
                    _Seccion(titulo: 'Tarjetas', meta: 'Deuda ${formatCOP(deudaTarjetas)}'),
                    GLista(filas: [
                      for (final t in tarjetasData)
                        _FilaTarjeta(mapa: Map<String, dynamic>.from(t)),
                    ]),
                  ],

                  // 4. Próximas cuotas
                  if (proximasCuotas.isNotEmpty) ...[
                    _Seccion(titulo: 'Próximas cuotas (45 días)'),
                    GLista(filas: [
                      for (final c in proximasCuotas)
                        GFila(
                          leading: const GIcono(Icons.receipt_long_rounded),
                          titulo: '${Map<String, dynamic>.from(c)['compra_descripcion'] ?? 'Cuota'}',
                          meta: '${Map<String, dynamic>.from(c)['nombre_tarjeta']} · cuota ${Map<String, dynamic>.from(c)['numero_cuota']} · vence ${formatFecha(Map<String, dynamic>.from(c)['fecha_vencimiento']?.toString())}',
                          trailing: GCifra(
                            formatCOP((Map<String, dynamic>.from(c)['valor_cuota'] as num).toDouble()),
                            tamano: 15,
                            peso: FontWeight.w700,
                          ),
                        ),
                    ]),
                  ],

                  // 5. Ahorros
                  if (ahorros.isNotEmpty) ...[
                    _Seccion(titulo: 'Ahorros', meta: formatCOP(totalAhorros)),
                    GLista(filas: [
                      for (final a in ahorros)
                        GFila(
                          leading: const GIcono(Icons.savings_rounded, tono: GTono.entrada),
                          titulo: '${Map<String, dynamic>.from(a)['nombre_bolsillo'] ?? 'Ahorro'}',
                          meta: (Map<String, dynamic>.from(a)['meta'] as num?) != null &&
                                  ((Map<String, dynamic>.from(a)['meta'] as num).toDouble() > 0)
                              ? 'Meta ${formatCOP((Map<String, dynamic>.from(a)['meta'] as num).toDouble())}'
                              : null,
                          trailing: GCifra(
                            formatCOP((Map<String, dynamic>.from(a)['monto_actual'] as num).toDouble()),
                            tamano: 15,
                            peso: FontWeight.w700,
                          ),
                        ),
                    ]),
                  ],

                  // 6. Cuentas por cobrar
                  if (totalCuentasCobrar != 0 || cuentasMora.isNotEmpty) ...[
                    _Seccion(titulo: 'Cuentas por cobrar', meta: formatCOP(totalCuentasCobrar)),
                    if (cuentasMora.isNotEmpty)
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
                      ])
                    else
                      GTarjeta(
                        child: Text('Ningún deudor en mora.', style: TextStyle(fontSize: 14, color: AppTheme.textSecondary)),
                      ),
                  ],
                ],
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 16,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: AppTheme.onPrimary,
                    minimumSize: const Size.fromHeight(52),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                  ),
                  onPressed: () => PdfReportGenerator.generateAndSaveReport(context, data),
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Descargar PDF', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ),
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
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
          GBarra(valor: pct, color: AppTheme.primary, semantica: 'Uso del cupo'),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text('Deuda ${formatCOP(deuda)}', style: TextStyle(fontSize: 13, color: AppTheme.textSecondary))),
              Text('Disponible ${formatCOP(cupoDispo)}', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
            ],
          ),
        ],
      ),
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

class _Clave extends StatelessWidget {
  final Color color;
  final String texto;
  const _Clave({required this.color, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(texto, style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
      ],
    );
  }
}
