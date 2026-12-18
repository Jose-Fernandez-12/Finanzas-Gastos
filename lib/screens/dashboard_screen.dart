import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/section_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../models/capacidad_mes.dart';
import '../core/nivel_riesgo.dart';
import '../core/formatters.dart';
import '../core/health_score_calculator.dart';
import '../providers/dashboard_provider.dart';

import '../widgets/health_score_card.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';
import 'ingresos_screen.dart';
import 'gastos_mes_screen.dart';
import 'simulador_financiero_screen.dart';
import '../models/tarjeta_credito.dart';

part 'dashboard/dashboard_widgets.dart';

class DashboardScreen extends ConsumerStatefulWidget {
  final Function(int)? onNavigate;
  const DashboardScreen({super.key, this.onNavigate});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(dashboardProvider);

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: dashboardAsync.when(
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(
          error: err,
          onReintentar: () => ref.refrescarDatos(),
        ),
        data: (response) {
          final data = response['data'] as Map<String, dynamic>;
          final cap = CapacidadMes.fromMap(data['capacidad_crediticia'] as Map<String, dynamic>);
          final pctEndeudamiento = cap.pctEndeudamiento;
          final nivelRiesgo = cap.nivelRiesgo.codigo;
          final liquidez = cap.liquidez;
          final ingresos = cap.ingresos;

          final totales = data['totales'] as Map<String, dynamic>;
          final totalCuentasCobrar = (totales['cuentas_cobrar'] as num).toDouble();
          final totalAhorros = (totales['total_ahorros'] as num).toDouble();

          final proximasCuotas = data['proximas_cuotas'] as List<dynamic>;
          final cuentasMora = data['cuentas_en_mora'] as List<dynamic>;
          final tarjetasData = data['tarjetas'] as List<dynamic>;
          final ahorros = data['ahorros'] as List<dynamic>;

          final HealthScore healthScore = data['health_score'] as HealthScore;



          final gastosDelMes = cap.egresos;
          final pctGastado = cap.fraccionGastada;

          // Plata libre de culpa diaria
          final ahora = DateTime.now();
          final diasRestantes = DateUtils.getDaysInMonth(ahora.year, ahora.month) - ahora.day + 1;
          final plataDiaria = diasRestantes > 0 ? liquidez / diasRestantes : 0.0;

          return RefreshIndicator(
            color: AppTheme.primary,
            onRefresh: () async => ref.refrescarDatos(),
            child: CustomScrollView(
              slivers: [
                // ── Header ─────────────────────────────────────────
                SliverToBoxAdapter(
                  child: _Header(
                    onRefresh: () => ref.refrescarDatos(),
                  ),
                ),

                // ── Alertas de mora ─────────────────────────────────
                if (cuentasMora.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: _MoraAlertBanner(cuentas: cuentasMora),
                    ),
                  ),

                // ── Primer uso: sin ingresos no hay nada que calcular ──
                if (ingresos <= 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: EstadoVacio(
                        icono: Icons.account_balance_wallet_outlined,
                        mensaje: 'Registra tus ingresos del mes para ver cuánto te queda libre, tu nivel de riesgo y tu salud financiera.',
                        accionLabel: 'Registrar ingreso',
                        onAccion: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const IngresosScreen(abrirFormulario: true))),
                      ),
                    ),
                  ),

                // ── Plata libre de culpa ────────────────────────────
                if (ingresos > 0)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _PlataLibreCard(
                      plataDiaria: plataDiaria,
                      gastado: gastosDelMes,
                      libre: liquidez,
                      pctGastado: pctGastado,
                    ),
                  ),
                ),

                // ── Stats rapidos ───────────────────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: Row(
                      children: [
                        Expanded(
                          child: _StatCard(
                            label: 'Ingresos',
                            value: formatCOP(ingresos),
                            color: AppTheme.success,
                            icon: Icons.trending_up_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const IngresosScreen())),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _StatCard(
                            label: 'Gastos',
                            value: formatCOP(gastosDelMes),
                            color: AppTheme.danger,
                            icon: Icons.trending_down_rounded,
                            isNegative: true,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const GastosMesScreen())),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Proximos pagos ──────────────────────────────────
                if (proximasCuotas.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: SectionHeader(
                      title: 'Próximos pagos',
                      actionLabel: 'Ver finanzas',
                      onAction: () => widget.onNavigate?.call(2),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _ProximaCuotaItem(
                          cuota: Map<String, dynamic>.from(proximasCuotas[i]),
                          tarjetas: tarjetasData,
                        ),
                      ),
                      childCount: proximasCuotas.length,
                    ),
                  ),
                ],

                // ── Salud financiera ───────────────────────────────
                if (ingresos > 0)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: HealthScoreCard(
                        healthScore: healthScore,
                        onFactorTap: (factor, subScore) {},
                        onLabTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const SimuladorFinancieroScreen(),
                          ),
                        ),
                      ),
                    ),
                  ),

                // ── Capacidad crediticia mini ───────────────────────
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _CreditMiniCard(
                      pct: pctEndeudamiento,
                      nivel: nivelRiesgo,
                      liquidez: liquidez,
                      cuentasCobrar: totalCuentasCobrar,
                      ahorros: totalAhorros,
                    ),
                  ),
                ),

                // ── Metas de ahorro (preview) ───────────────────────
                if (ahorros.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: SectionHeader(
                      title: 'Metas de ahorro',
                      actionLabel: 'Ver todas',
                      onAction: () => widget.onNavigate?.call(2),
                    ),
                  ),
                  SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (_, i) {
                        final a = Map<String, dynamic>.from(ahorros[i]);
                        final meta = (a['monto_meta'] as num?)?.toDouble() ?? 1.0;
                        final actual = (a['monto_actual'] as num?)?.toDouble() ?? 0.0;
                        final pct = (actual / meta).clamp(0.0, 1.0);
                        return Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          child: _MetaAhorroRow(
                            nombre: a['nombre']?.toString() ?? '',
                            actual: actual,
                            meta: meta,
                            pct: pct,
                          ),
                        );
                      },
                      childCount: ahorros.length,
                    ),
                  ),
                ],

                const SliverToBoxAdapter(child: SizedBox(height: 32)),
              ],
            ),
          );
        },
      ),
    );
  }
}
