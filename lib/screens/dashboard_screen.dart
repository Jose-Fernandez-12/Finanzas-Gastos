import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/balance_mes.dart';
import '../core/formatters.dart';
import '../core/health_score_calculator.dart';
import '../core/nivel_riesgo.dart';
import '../core/theme.dart';
import '../models/capacidad_mes.dart';
import '../models/tarjeta_credito.dart';
import '../providers/dashboard_provider.dart';
import '../providers/datos_version_provider.dart';
import '../providers/inicio_alertas_provider.dart';
import '../widgets/diseno_g.dart';
import '../widgets/estados.dart';
import '../widgets/insights_cards.dart';
import 'ahorros_screen.dart';
import 'analytics_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'cuentas_screen.dart';
import 'dashboard/inicio_widgets_tablero.dart';
import 'flujo_caja_screen.dart';
import 'gastos_mes_screen.dart';
import 'gastos_screen.dart';
import 'ingresos_screen.dart';
import 'patrimonio_screen.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';

/// Inicio · sistema G (tablero Open Design): cabecera, héroe blanco con el
/// reparto del ingreso, tiles de riesgo y salud, próximas cuotas y metas.
class DashboardScreen extends ConsumerStatefulWidget {
  final Function(int)? onNavigate;
  const DashboardScreen({super.key, this.onNavigate});

  @override
  ConsumerState<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends ConsumerState<DashboardScreen> {
  Future<void> _verSalidas(BuildContext context) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const GastosMesScreen()));
    // Desde ahí se pueden aclarar correcciones y editar gastos.
    if (mounted) ref.refrescarDatos();
  }

  /// Cada cifra del héroe abre su vista; las tarjetas son la pestaña Finanzas.
  Future<void> _abrirDestino(DestinoHero destino) async {
    final Widget vista;
    switch (destino) {
      case DestinoHero.tarjetas:
        widget.onNavigate?.call(2);
        return;
      case DestinoHero.cuentas:
        vista = const CuentasScreen();
      case DestinoHero.ingresos:
        vista = const IngresosScreen();
      case DestinoHero.gastos:
        vista = const GastosScreen();
      case DestinoHero.cobros:
        vista = const CuentasCobrarScreen();
      case DestinoHero.ahorros:
        vista = const AhorrosScreen();
    }
    await Navigator.push(context, MaterialPageRoute(builder: (_) => vista));
    if (mounted) ref.refrescarDatos();
  }

  @override
  Widget build(BuildContext context) {
    final dashboardAsync = ref.watch(dashboardProvider);
    final gastoDetectado = ref.watch(gastoDetectadoPendienteProvider).value;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: dashboardAsync.when(
        skipLoadingOnReload: true,
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(
          error: err,
          onReintentar: () => ref.refrescarDatos(),
        ),
        data: (response) {
          final data = response['data'] as Map<String, dynamic>;
          final cap = CapacidadMes.fromMap(data['capacidad_crediticia'] as Map<String, dynamic>);
          final totales = data['totales'] as Map<String, dynamic>;
          final totalCuentasCobrar = (totales['cuentas_cobrar'] as num).toDouble();
          final totalAhorros = (totales['total_ahorros'] as num).toDouble();

          final proximasCuotas = data['proximas_cuotas'] as List<dynamic>;
          final cuentasMora = data['cuentas_en_mora'] as List<dynamic>;
          final tarjetasData = data['tarjetas'] as List<dynamic>;
          final ahorros = data['ahorros'] as List<dynamic>;
          final HealthScore healthScore = data['health_score'] as HealthScore;
          final balance = data['balance'] as BalanceMes?;

          final ingresos = cap.ingresos;
          final nominaPendiente = balance?.nominaPendiente ?? cap.nominaPendiente;
          final liquidez = cap.liquidez;
          final cuotas = cap.cuotasTarjetas;
          final gastos = cap.egresos - cuotas;
          final libre = liquidez > 0 ? liquidez : 0.0;

          // Plata libre por día hasta fin de mes.
          final ahora = DateTime.now();
          final diasRestantes = DateUtils.getDaysInMonth(ahora.year, ahora.month) - ahora.day + 1;
          final plataDiaria = diasRestantes > 0 ? (liquidez + cap.nominaPendiente) / diasRestantes : 0.0;

          final pctGastos = ingresos > 0 ? (gastos / ingresos).clamp(0.0, 1.0) : 0.0;
          final pctCuotas = ingresos > 0 ? (cuotas / ingresos).clamp(0.0, 1.0) : 0.0;

          return RefreshIndicator(
            color: AppTheme.primary,
            onRefresh: () async => ref.refrescarDatos(),
            child: ListView(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 8, 16, 32),
              children: [
                _Cabecera(onRefresh: () => ref.refrescarDatos()),
                const SizedBox(height: 12),

                // ── Hero: dinero disponible y de dónde sale ──────────
                GHero(
                  child: balance != null
                      ? HeroDisponible(balance: balance, onAbrir: _abrirDestino)
                      : ingresos <= 0
                      ? EstadoVacio(
                          icono: Icons.account_balance_wallet_outlined,
                          mensaje: 'Registra tus ingresos del mes para ver cuánto te queda libre, tu nivel de riesgo y tu salud financiera.',
                          accionLabel: 'Registrar ingreso',
                          onAccion: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const IngresosScreen(abrirFormulario: true))),
                        )
                      : _Hero(
                          liquidez: liquidez,
                          ingresos: ingresos,
                          gastos: gastos,
                          cuotas: cuotas,
                          libre: libre,
                          pctGastos: pctGastos,
                          pctCuotas: pctCuotas,
                          plataDiaria: plataDiaria,
                          extraordinarios: cap.extraordinarios,
                        ),
                ),

                // ── Gasto detectado por revisar (como el tablero) ────
                if (gastoDetectado != null) ...[
                  const SizedBox(height: 12),
                  AvisoGastoDetectado(gasto: gastoDetectado),
                ],

                const AvisoFlujoCaja(),
                const AvisoGastosRevisar(),
                const InsightsCards(),

                // ── Alertas de mora ──────────────────────────────────
                if (cuentasMora.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  GSeccion(titulo: 'Por cobrar en mora'),
                  const SizedBox(height: 8),
                  GLista(filas: [
                    for (final c in cuentasMora)
                      GFila(
                        leading: GIcono(Icons.warning_amber_rounded, tono: GTono.alerta),
                        titulo: Map<String, dynamic>.from(c)['nombre_deudor']?.toString() ?? '',
                        meta: 'Cuenta en mora',
                        trailing: GCifra(
                          formatCOP((Map<String, dynamic>.from(c)['saldo_pendiente'] as num).toDouble()),
                          color: AppTheme.negColor,
                        ),
                      ),
                  ]),
                ],

                if (cap.ingresosPrevistos > 0) ...[
                  // ── Tiles: endeudamiento y salud ─────────────────────
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _TileEndeudamiento(
                            pct: cap.pctEndeudamiento,
                            nivel: cap.nivelRiesgo,
                            onTap: () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => const AnalyticsScreen()))
                                .then((_) { if (mounted) ref.refrescarDatos(); }),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _TileSalud(
                            score: healthScore.score,
                            etiqueta: healthScore.label,
                            onTap: () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => const AnalyticsScreen())),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ingresos > 0) const LiquidezSeisMeses(),
                  const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: GEstadistica(
                            etiqueta: nominaPendiente >= 1 ? 'Ingresos previstos' : 'Ingresos',
                            valor: formatCOP(balance?.entradasPrevistas ?? cap.ingresosPrevistos),
                            color: AppTheme.posColor,
                            tamano: 18,
                            onTap: () => Navigator.push(context,
                                MaterialPageRoute(builder: (_) => const IngresosScreen())),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GEstadistica(
                            etiqueta: balance == null
                                ? 'Gastos y cuotas'
                                : balance.porPagar >= 1
                                    ? 'Salidas previstas'
                                    : 'Salidas',
                            valor: formatCOP(balance?.salidasPrevistas ?? cap.egresos),
                            color: AppTheme.negColor,
                            tamano: 18,
                            onTap: () => _verSalidas(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  _TileEndeudamiento(
                    pct: cap.pctEndeudamiento,
                    nivel: cap.nivelRiesgo,
                    onTap: () => Navigator.push(context,
                        MaterialPageRoute(builder: (_) => const AnalyticsScreen()))
                        .then((_) { if (mounted) ref.refrescarDatos(); }),
                  ),
                ],

                const SizedBox(height: 12),
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: GEstadistica(
                          etiqueta: 'Por cobrar',
                          valor: formatCOP(totalCuentasCobrar),
                          tamano: 18,
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()))
                              .then((_) { if (mounted) ref.refrescarDatos(); }),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: GEstadistica(
                          etiqueta: 'Ahorros',
                          valor: formatCOP(totalAhorros),
                          tamano: 18,
                          onTap: () => Navigator.push(context,
                              MaterialPageRoute(builder: (_) => const AhorrosScreen()))
                              .then((_) { if (mounted) ref.refrescarDatos(); }),
                        ),
                      ),
                    ],
                  ),
                ),

                const TarjetaPatrimonioNeto(),

                // ── Próximas cuotas ──────────────────────────────────
                if (proximasCuotas.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  GSeccion(
                    titulo: 'Próximas cuotas',
                    accionLabel: 'Ver todas',
                    onAccion: () => widget.onNavigate?.call(2),
                  ),
                  const SizedBox(height: 8),
                  GLista(filas: [
                    for (final c in proximasCuotas)
                      _FilaCuota(
                        cuota: Map<String, dynamic>.from(c),
                        tarjetas: tarjetasData,
                      ),
                  ]),
                ],

                // ── Metas de ahorro ──────────────────────────────────
                if (ahorros.isNotEmpty) ...[
                  const SizedBox(height: 20),
                  GSeccion(
                    titulo: 'Metas de ahorro',
                    accionLabel: 'Ver todas',
                    onAccion: () => widget.onNavigate?.call(2),
                  ),
                  const SizedBox(height: 8),
                  for (final a in ahorros) ...[
                    _MetaAhorro(a: Map<String, dynamic>.from(a)),
                    const SizedBox(height: 8),
                  ],
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

// ── Cabecera ────────────────────────────────────────────────────────────────

class _Cabecera extends StatelessWidget {
  final VoidCallback onRefresh;
  const _Cabecera({required this.onRefresh});

  static const _dias = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
  static const _meses = [
    'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
    'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
  ];

  @override
  Widget build(BuildContext context) {
    final ahora = DateTime.now();
    final hora = ahora.hour;
    final saludo = hora < 12 ? 'Buenos días' : hora < 18 ? 'Buenas tardes' : 'Buenas noches';
    final fecha = '${_dias[ahora.weekday - 1]}, ${ahora.day} de ${_meses[ahora.month - 1]}';

    return GCabecera(
      padding: const EdgeInsets.only(top: 8, bottom: 12),
      eyebrow: fecha[0].toUpperCase() + fecha.substring(1),
      titulo: saludo,
      accion: GIconoBoton(icono: Icons.refresh_rounded, onTap: onRefresh, tooltip: 'Actualizar datos'),
    );
  }
}

// ── Hero ────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  final double liquidez;
  final double ingresos;
  final double gastos;
  final double cuotas;
  final double libre;
  final double pctGastos;
  final double pctCuotas;
  final double plataDiaria;
  final double extraordinarios;

  const _Hero({
    required this.liquidez,
    required this.ingresos,
    required this.gastos,
    required this.cuotas,
    required this.libre,
    required this.pctGastos,
    required this.pctCuotas,
    required this.plataDiaria,
    required this.extraordinarios,
  });

  @override
  Widget build(BuildContext context) {
    final negativo = liquidez < 0;
    final pctLibre = (100 - (pctGastos + pctCuotas) * 100).clamp(0.0, 100.0).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GEtiqueta('Balance del mes'),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            '${negativo ? '−' : ''}${formatCOP(liquidez.abs())}',
            style: AppTheme.monoStyle(
              color: negativo ? AppTheme.negColor : AppTheme.heroNum,
              fontSize: 36,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          negativo
              ? 'Este mes sale más de lo que entra'
              : 'de ${formatCOP(ingresos)} que entraron este mes',
          style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
        ),
        const SizedBox(height: 16),
        GReparto(partes: [
          (gastos, AppTheme.segGastos),
          (cuotas, AppTheme.segCuotas),
          (libre, AppTheme.segLibre),
        ]),
        const SizedBox(height: 12),
        Row(
          children: [
            _Leyenda(color: AppTheme.segGastos, etiqueta: 'Gastos', valor: formatCOP(gastos), pct: (pctGastos * 100).round()),
            _Leyenda(color: AppTheme.segCuotas, etiqueta: 'Cuotas', valor: formatCOP(cuotas), pct: (pctCuotas * 100).round()),
            _Leyenda(color: AppTheme.segLibre, etiqueta: 'Libre', valor: formatCOP(libre), pct: pctLibre),
          ],
        ),
        const SizedBox(height: 12),
        Container(height: 1, color: AppTheme.borderSoft),
        const SizedBox(height: 10),
        Text(
          'Libre por día: ${formatCOP(plataDiaria < 0 ? 0 : plataDiaria)} hasta fin de mes',
          style: TextStyle(fontSize: 13, color: AppTheme.heroMuted),
        ),
        if (extraordinarios > 0) ...[
          const SizedBox(height: 4),
          Text(
            'Gasto habitual ${formatCOP(gastos - extraordinarios)} · extraordinario ${formatCOP(extraordinarios)}',
            style: TextStyle(fontSize: 13, color: AppTheme.heroMuted),
          ),
        ],
      ],
    );
  }
}

class _Leyenda extends StatelessWidget {
  final Color color;
  final String etiqueta;
  final String valor;
  final int pct;

  const _Leyenda({required this.color, required this.etiqueta, required this.valor, required this.pct});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 6),
              Flexible(
                child: Text('$etiqueta · $pct%',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: AppTheme.heroMuted)),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(valor,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              // Dentro del héroe: tinta del héroe (no el texto de la app), para que se lea sobre su fondo.
              style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 14, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

// ── Tiles ───────────────────────────────────────────────────────────────────

class _TileEndeudamiento extends StatelessWidget {
  final double pct;
  final NivelRiesgo nivel;
  final VoidCallback? onTap;

  const _TileEndeudamiento({required this.pct, required this.nivel, this.onTap});

  @override
  Widget build(BuildContext context) {
    final tono = switch (nivel) {
      NivelRiesgo.bajo => GTono.entrada,
      NivelRiesgo.medio => GTono.alerta,
      NivelRiesgo.alto => GTono.salida,
    };
    return GTarjeta(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GEtiqueta('Endeudamiento'),
          const SizedBox(height: 6),
          GCifra('${pct.round()}%', tamano: 26, peso: FontWeight.w700),
          const SizedBox(height: 8),
          GPildora('Riesgo ${nivel.label}', tono: tono),
        ],
      ),
    );
  }
}

class _TileSalud extends StatelessWidget {
  final int score;
  final String etiqueta;
  final VoidCallback onTap;

  const _TileSalud({required this.score, required this.etiqueta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _TileTocable(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GEtiqueta('Salud financiera'),
          const SizedBox(height: 8),
          Row(
            children: [
              SizedBox(
                width: 44,
                height: 44,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CircularProgressIndicator(
                      value: (score / 100).clamp(0.0, 1.0),
                      strokeWidth: 5,
                      strokeCap: StrokeCap.round,
                      backgroundColor: AppTheme.bgCardWarm,
                      color: AppTheme.primary,
                    ),
                    Text('$score', style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(etiqueta,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tarjeta blanca tocable (para tiles que llevan a otra pantalla).
class _TileTocable extends StatelessWidget {
  final Widget child;
  final VoidCallback onTap;

  const _TileTocable({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GTarjeta(onTap: onTap, child: child);
  }
}

// ── Próximas cuotas ─────────────────────────────────────────────────────────

class _FilaCuota extends ConsumerWidget {
  final Map<String, dynamic> cuota;
  final List<dynamic> tarjetas;

  const _FilaCuota({required this.cuota, required this.tarjetas});

  static const _mesesCorto = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final fechaStr = cuota['fecha_vencimiento']?.toString() ?? '';
    final fecha = DateTime.tryParse(fechaStr);
    final esHoy = fechaStr.startsWith(DateTime.now().toIso8601String().substring(0, 10));
    final valor = (cuota['valor_cuota'] as num).toDouble();

    return GFila(
      leading: SizedBox(
        width: 48,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppTheme.bgCardWarm, borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(fecha == null ? '–' : '${fecha.day}',
                  style: AppTheme.monoStyle(fontSize: 18, fontWeight: FontWeight.w700)),
              Text(fecha == null ? '' : _mesesCorto[fecha.month - 1],
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
            ],
          ),
        ),
      ),
      titulo: cuota['compra_descripcion']?.toString() ?? '',
      meta: cuota['nombre_tarjeta']?.toString() ?? cuota['banco']?.toString() ?? '',
      trailing: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          GCifra(formatCOP(valor)),
          Text(
            esHoy ? 'Hoy' : formatFecha(fechaStr),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: esHoy ? AppTheme.negColor : AppTheme.textMuted,
            ),
          ),
        ],
      ),
      chevron: true,
      onTap: () {
        final tId = cuota['tarjeta_id'] as int?;
        if (tId == null) return;
        final idx = tarjetas.indexWhere((t) => (t as Map<String, dynamic>)['id'] == tId);
        if (idx == -1) return;
        final tarjetaObj = TarjetaCredito.fromMap(Map<String, dynamic>.from(tarjetas[idx] as Map));
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => TarjetaDetalleScreen(tarjeta: tarjetaObj)),
        ).then((_) => ref.refrescarDatos());
      },
    );
  }
}

// ── Metas ───────────────────────────────────────────────────────────────────

class _MetaAhorro extends StatelessWidget {
  final Map<String, dynamic> a;

  const _MetaAhorro({required this.a});

  @override
  Widget build(BuildContext context) {
    final meta = (a['meta_monto'] as num?)?.toDouble() ?? 0.0;
    final actual = (a['monto_actual'] as num?)?.toDouble() ?? 0.0;
    final pct = meta > 0 ? (actual / meta).clamp(0.0, 1.0) : 0.0;
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(a['nombre']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
              ),
              Text('${(pct * 100).round()}%', style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 4),
          Text('${formatCOP(actual)} de ${formatCOP(meta)}',
              style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
          const SizedBox(height: 10),
          GBarra(valor: pct, color: AppTheme.posColor, semantica: 'Avance de la meta'),
        ],
      ),
    );
  }
}
