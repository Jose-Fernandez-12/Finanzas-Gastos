import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/analytics_provider.dart';
import '../providers/analytics_profile_provider.dart';

import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import 'dart:math' as math;
import 'reporte_detallado_screen.dart';
import '../widgets/common_widgets.dart';
import '../providers/proyeccion_capacidad_provider.dart';
import '../widgets/diseno_g.dart';
import '../widgets/dialogo_g.dart';
import '../widgets/modal_g.dart';
import '../widgets/forma_g.dart';
import 'analytics/analytics_tablero.dart';

part 'analytics/analytics_tarjetas.dart';
part 'analytics/analytics_categorias_perfiles.dart';

class AnalyticsScreen extends ConsumerStatefulWidget {
  const AnalyticsScreen({super.key});

  @override
  ConsumerState<AnalyticsScreen> createState() => _AnalyticsScreenState();
}

class _AnalyticsScreenState extends ConsumerState<AnalyticsScreen> {
  String _selectedMonth = mesActual();
  List<dynamic> _gastosDelMes = [];
  double _mesIngresos = 0.0;
  double _mesEgresos = 0.0;
  bool _loadingGastos = false;
  double _pctAbonoExtra = 0.0;
  double _abonoSimulador = 200000.0;
  bool _simuladorAvalancha = true;
  String _proyeccionSelectedMonth = sumMonths(mesActual(), 1);
  int _proyeccionOffset = 1;

  Map<String, dynamic>? _lastProviderData;
  Map<String, dynamic>? _lastAdvData;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _fetchGastosDelMes();

    });
  }

  Future<void> _fetchGastosDelMes({bool silently = false}) async {
    if (!silently) setState(() => _loadingGastos = true);
    try {
      final rGastos = await LocalRepository.instance.getGastosFijos(mes: _selectedMonth);
      final List<dynamic> gastos = rGastos['data'] ?? [];
      double totalGastos = 0.0;
      for (var g in gastos) { totalGastos += (g['monto'] as num?)?.toDouble() ?? 0.0; }

      final rIngresos = await LocalRepository.instance.getIngresos(mes: _selectedMonth);
      final List<dynamic> ingresos = rIngresos['data'] ?? [];
      double totalIngresos = 0.0;
      for (var i in ingresos) { totalIngresos += (i['monto'] as num?)?.toDouble() ?? 0.0; }

      if (mounted) {
        setState(() {
          _gastosDelMes = gastos;
          _mesIngresos = totalIngresos;
          _mesEgresos = totalGastos;
        });
      }
    } catch (e) {
      debugPrint("Error loading data for analytics month $_selectedMonth: $e");
    } finally {
      if (mounted && !silently) setState(() => _loadingGastos = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final analyticsAsync = ref.watch(analyticsProvider(_pctAbonoExtra));
    final advancedAsync = ref.watch(advancedAnalyticsProvider((mes: _selectedMonth, abonoExtra: _abonoSimulador)));
    final profileState = ref.watch(analyticsProfileProvider);

    // Extraemos el valor actual y guardamos el último conocido.
    // Al cambiar un parámetro (ej. _abonoSimulador), Riverpod crea un provider nuevo sin datos previos.
    // Usamos el caché local para no perder la vista.
    if (analyticsAsync.hasValue) _lastProviderData = analyticsAsync.value;
    if (advancedAsync.hasValue) _lastAdvData = advancedAsync.value;

    final providerData = analyticsAsync.value ?? _lastProviderData;
    final advData = advancedAsync.value ?? _lastAdvData;
    final isReloading = analyticsAsync.isLoading || advancedAsync.isLoading;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Cabecera de G: perfil activo y personalizar ───────
          Padding(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 0),
            child: GCabeceraSecundaria(
              titulo: 'Analíticas Pro',
              tooltipVolver: 'Volver',
              onVolver: () => Navigator.maybePop(context),
              accion: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildProfileSelector(profileState),
                  GIconoBoton(
                    icono: Icons.tune_rounded,
                    tooltip: 'Personalizar vista',
                    onTap: () => _showCustomizeSheet(context, profileState),
                  ),
                ],
              ),
            ),
          ),
      Expanded(child: _loadingGastos
          ? Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : providerData == null
              ? Center(child: CircularProgressIndicator(color: AppTheme.primary))
              : Column(
                  children: [
                    // Indicador de recarga discreto (sin destruir la UI)
                    if (isReloading)
                      LinearProgressIndicator(
                        backgroundColor: AppTheme.borderLight,
                        color: AppTheme.primary,
                        minHeight: 2,
                      ),
                    Expanded(
                      child: profileState.perfilActivoId == 'perfil_reporte'
                          ? const ReporteDetalladoView()
                          : _buildContent(providerData, advData, profileState.modulosActivos),
                    ),
                  ],
                ),
      ),
        ],
      ),
    );
  }

  Widget _buildProfileSelector(AnalyticsProfileState profileState) {
    return PopupMenuButton<String>(
      onSelected: (id) {
        ref.read(analyticsProfileProvider.notifier).seleccionarPerfil(id);
      },
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc)),
      color: AppTheme.bgCard,
      itemBuilder: (context) => [
        ...profileState.perfiles.map((p) => PopupMenuItem<String>(
          value: p.id,
          child: Row(
            children: [
              Icon(
                p.id == profileState.perfilActivoId ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                color: p.id == profileState.perfilActivoId ? AppTheme.primary : AppTheme.textMuted,
                size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(p.nombre, style: TextStyle(
                color: p.id == profileState.perfilActivoId ? AppTheme.primary : AppTheme.textPrimary,
                fontWeight: p.id == profileState.perfilActivoId ? FontWeight.w700 : FontWeight.normal,
                fontSize: 13,
              ))),
              if (p.esPorDefecto)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: AppTheme.secondary.withAlpha(30), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                  child: Text('default', style: TextStyle(color: AppTheme.secondary, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        )),
        const PopupMenuDivider(),
        PopupMenuItem<String>(
          value: '__manage__',
          child: Row(
            children: [
              Icon(Icons.manage_accounts_rounded, color: AppTheme.primary, size: 18),
              SizedBox(width: 10),
              Text('Gestionar Perfiles', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w600, fontSize: 13)),
            ],
          ),
          onTap: () => _showManageProfilesSheet(context, profileState),
        ),
      ],
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppTheme.primary.withAlpha(15),
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: AppTheme.primary.withAlpha(60)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.layers_rounded, color: AppTheme.primary, size: 15),
            const SizedBox(width: 5),
            Text(
              profileState.perfilActivo.nombre,
              style: TextStyle(color: AppTheme.primaryTexto, fontSize: 12, fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: 3),
            Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.primary, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(Map<String, dynamic> provider, Map<String, dynamic>? adv, Set<String> modulos) {
    final historical = [
      {'label': _selectedMonth, 'ingresos': _mesIngresos, 'egresos': _mesEgresos}
    ];
    final proyeccion = provider['proyeccion'] as List<dynamic>? ?? [];

    final double deudaTarjetas = (provider['deuda_tarjetas'] as num?)?.toDouble() ?? 0.0;
    final double cuentasPorCobrar = (provider['cuentas_por_cobrar'] as num?)?.toDouble() ?? 0.0;
    final double endeudamientoPct = (deudaTarjetas + cuentasPorCobrar) > 0
        ? (deudaTarjetas / (deudaTarjetas + cuentasPorCobrar) * 100)
        : 0.0;
    final String nivelRiesgo = endeudamientoPct > 60 ? 'Alto' : endeudamientoPct > 35 ? 'Medio' : 'Bajo';

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildMonthSelector(),
          const SizedBox(height: 16),

          // Módulos del tablero Open Design (solo lectura, datos derivados)
          const BloqueAnaliticaTablero(),
          const SizedBox(height: 20),
          const _SectionTitle(title: 'Más análisis'),
          const SizedBox(height: 10),

          // Alerta de estrés siempre visible (banner)
          if (adv != null && adv['estres'] != null) ...[
            _buildAlertaEstresBanner(adv['estres'] as Map<String, dynamic>),
            const SizedBox(height: 16),
          ],

          // Termómetro
          if (modulos.contains(AnalyticsModuleIds.termometro) && adv != null && adv['termometro'] != null) ...[
            GestureDetector(
              onTap: () {},
              child: _buildTermometroCard(adv['termometro'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Calendario de estrés detallado
          if (modulos.contains(AnalyticsModuleIds.estresCash) && adv != null && adv['estres'] != null) ...[
            const _SectionTitle(title: 'Calendario de Estrés de Efectivo'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildCalendarioEstresCard(adv['estres'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Endeudamiento
          if (modulos.contains(AnalyticsModuleIds.endeudamiento)) ...[
            const _SectionTitle(title: 'Estado de Endeudamiento'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildEndeudamientoCard(endeudamientoPct, nivelRiesgo, provider),
            ),
            const SizedBox(height: 20),
          ],
          
          // Proyección de Capacidad Crediticia
          const _SectionTitle(title: 'Proyección de Capacidad Crediticia'),
          const SizedBox(height: 10),
          _buildProyeccionCapacidadModule(),
          const SizedBox(height: 20),

          // Días de esclavitud financiera
          if (modulos.contains(AnalyticsModuleIds.esclavitudFinanciera) && adv != null && adv['dias_esclavitud'] != null) ...[
            const _SectionTitle(title: 'Días de Trabajo vs Obligaciones'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildEsclavitudFinancieraCard(adv['dias_esclavitud'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Interés quemado
          if (modulos.contains(AnalyticsModuleIds.interesQuemado) && adv != null && adv['interes_quemado'] != null) ...[
            const _SectionTitle(title: 'Interés Quemado (Dinero al Banco)'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildInteresQuemadoCard(adv['interes_quemado'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Resumen cards
          if (modulos.contains(AnalyticsModuleIds.resumenCards)) ...[
            GestureDetector(
              onTap: () {},
              child: _buildResumenCards(_mesIngresos, _mesEgresos),
            ),
            const SizedBox(height: 20),
          ],

          // Eficiencia de ahorro
          if (modulos.contains(AnalyticsModuleIds.eficienciaAhorro) && adv != null && adv['eficiencia_ahorro'] != null) ...[
            const _SectionTitle(title: 'Eficiencia de Ahorro'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildEficienciaAhorroCard(adv['eficiencia_ahorro'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Dependencia por tarjeta
          if (modulos.contains(AnalyticsModuleIds.dependenciaTarjetas) && adv != null && adv['dependencia_tarjetas'] != null) ...[
            const _SectionTitle(title: 'Dependencia por Tarjeta / Banco'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildDependenciaTarjetasCard(adv['dependencia_tarjetas'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Radar hormiga
          if (modulos.contains(AnalyticsModuleIds.radarHormiga) && adv != null && adv['radar_hormiga'] != null) ...[
            const _SectionTitle(title: 'Radar de Gastos Hormiga & Pequeñas Fugas'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildRadarHormigaCard(adv['radar_hormiga'] as Map<String, dynamic>),
            ),
            const SizedBox(height: 20),
          ],

          // Flujo de caja
          if (modulos.contains(AnalyticsModuleIds.flujoCaja)) ...[
            const _SectionTitle(title: 'Flujo de Caja'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildBarChart(historical),
            ),
            const SizedBox(height: 20),
          ],

          // Simulador
          if (modulos.contains(AnalyticsModuleIds.simuladorPagos) && adv != null && adv['simulador'] != null) ...[
            const _SectionTitle(title: 'Simulador Inteligente de Pagos'),
            const SizedBox(height: 10),
            if ((adv['simulador']['deudas'] as List).isNotEmpty)
              GestureDetector(
                onTap: () {},
                child: _buildSimuladorDeudaCard(adv['simulador'] as Map<String, dynamic>),
              )
            else
              _buildEmptySimulador(),
            const SizedBox(height: 20),
          ],

          // Camino a cero deuda
          if (modulos.contains(AnalyticsModuleIds.caminoDeuda) && proyeccion.isNotEmpty) ...[
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _SectionTitle(title: 'Camino a Cero Deuda'),
                const SizedBox(height: 10),
                _buildAbonoExtraSlider(provider['mesLibreDeDeuda']?.toString() ?? 'pronto'),
                const SizedBox(height: 16),
                GestureDetector(
                  onTap: () {},
                  child: _buildLineChart(proyeccion, provider['mesLibreDeDeuda']?.toString() ?? 'pronto'),
                ),
              ],
            ),
            const SizedBox(height: 20),
          ],

          // Categorías
          if (modulos.contains(AnalyticsModuleIds.categorias)) ...[
            const _SectionTitle(title: 'Gastos por Categoría'),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {},
              child: _buildCategoriasCard(),
            ),
            const SizedBox(height: 20),
          ],

          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildProyeccionCapacidadModule() {
    final proyeccionAsync = ref.watch(proyeccionCapacidadProvider(_proyeccionSelectedMonth));
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: Icon(Icons.chevron_left_rounded, color: AppTheme.primary),
                onPressed: _proyeccionOffset > 1
                    ? () {
                        setState(() {
                          _proyeccionOffset--;
                          _proyeccionSelectedMonth = sumMonths(mesActual(), _proyeccionOffset);
                        });
                      }
                    : null,
              ),
              Text(
                formatMes(_proyeccionSelectedMonth),
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary),
              ),
              IconButton(
                icon: Icon(Icons.chevron_right_rounded, color: AppTheme.primary),
                onPressed: _proyeccionOffset < 6
                    ? () {
                        setState(() {
                          _proyeccionOffset++;
                          _proyeccionSelectedMonth = sumMonths(mesActual(), _proyeccionOffset);
                        });
                      }
                    : null,
              ),
            ],
          ),
          const SizedBox(height: 16),
          proyeccionAsync.when(
            data: (data) {
              return CapacidadCrediticiaCard(
                pct: data['porcentaje_endeudamiento'] as double,
                nivel: data['nivel_riesgo'] as String,
                liquidez: data['liquidez_disponible'] as double,
                sinIngresos: data['sin_ingresos'] == true,
              );
            },
            loading: () => Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))),
            error: (e, st) => Center(child: Padding(padding: EdgeInsets.all(20), child: Text('Error al cargar proyección.', style: TextStyle(color: AppTheme.colorGastos)))),
          ),
        ],
      ),
    );
  }

  // ─── Selector de mes ────────────────────────────────────────────────────────

  void _showMonthPicker() {
    final now = DateTime.now();
    final List<String> monthsList = [];
    for (int i = 0; i < 12; i++) {
      final d = DateTime(now.year, now.month - i, 1);
      final year = d.year;
      final month = d.month.toString().padLeft(2, '0');
      monthsList.add('$year-$month');
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return FormaCaja(
          clave: 'sheet',
          fondo: AppTheme.bgCard,
          radio: AppTheme.radiusSheet,
          superiorSolo: true,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('Selecciona un Mes', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppTheme.textPrimary)),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: monthsList.length,
                    itemBuilder: (context, idx) {
                      final mStr = monthsList[idx];
                      final isSelected = mStr == _selectedMonth;
                      return ListTile(
                        title: Text(
                          formatMes(mStr),
                          style: TextStyle(
                            color: isSelected ? AppTheme.primary : AppTheme.textPrimary,
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        trailing: isSelected ? Icon(Icons.check_rounded, color: AppTheme.primary) : null,
                        onTap: () {
                          Navigator.pop(context);
                          setState(() { _selectedMonth = mStr; });
                          _fetchGastosDelMes();
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMonthSelector() {
    return Align(
      alignment: Alignment.centerLeft,
      child: InkWell(
        onTap: _showMonthPicker,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.bgCard,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(color: AppTheme.borderLight),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.event_rounded, size: 16, color: AppTheme.textSecondary),
              const SizedBox(width: 8),
              Text(formatMes(_selectedMonth), style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.textPrimary)),
              const SizedBox(width: 8),
              Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: AppTheme.textMuted),
            ],
          ),
        ),
      ),
    );
  }

  // ─── Banner alerta estrés ───────────────────────────────────────────────────

  Widget _buildAlertaEstresBanner(Map<String, dynamic> estres) {
    final bool alerta = estres['alerta'] as bool? ?? false;
    final String msg = estres['mensaje'] as String? ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: alerta ? AppTheme.colorDeudas.withAlpha(20) : AppTheme.secondary.withAlpha(20),
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: alerta ? AppTheme.colorDeudas : AppTheme.secondary, width: 1.2),
      ),
      child: Row(
        children: [
          Icon(alerta ? Icons.warning_amber_rounded : Icons.check_circle_outline_rounded,
              color: alerta ? AppTheme.colorDeudas : AppTheme.secondary, size: 26),
          const SizedBox(width: 12),
          Expanded(child: Text(msg, style: TextStyle(
            color: alerta ? AppTheme.colorDeudas : AppTheme.textPrimary,
            fontSize: 12, fontWeight: FontWeight.w600, height: 1.35,
          ))),
        ],
      ),
    );
  }

  // ─── Simulador ──────────────────────────────────────────────────────────────

  Widget _buildSimuladorDeudaCard(Map<String, dynamic> sim) {
    final avalancha = sim['avalancha'] as Map<String, dynamic>?;
    final bola = sim['bola_nieve'] as Map<String, dynamic>?;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: _buildSimuladorTab('Avalancha (Ahorro Interés)', _simuladorAvalancha, () {
                setState(() => _simuladorAvalancha = true);
              })),
              const SizedBox(width: 10),
              Expanded(child: _buildSimuladorTab('Bola de Nieve (Victoria Rápida)', !_simuladorAvalancha, () {
                setState(() => _simuladorAvalancha = false);
              })),
            ],
          ),
          const SizedBox(height: 18),
          Text('Simula un abono extra este mes:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildSimuladorChip('\$100k', 100000.0),
                const SizedBox(width: 8),
                _buildSimuladorChip('\$200k', 200000.0),
                const SizedBox(width: 8),
                _buildSimuladorChip('\$500k', 500000.0),
                const SizedBox(width: 8),
                _buildSimuladorChip('\$1M', 1000000.0),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_simuladorAvalancha && avalancha != null)
            _buildSimuladorResultado(
              titulo: 'Recomendación Avalancha',
              subtitulo: 'Pagar a la deuda de mayor interés (${avalancha['top_deuda']['banco']})',
              destacado: 'Ahorro proyectado en intereses: ${formatCOP(avalancha['ahorro_estimado'])}',
              razon: avalancha['razon'] ?? '',
              color: AppTheme.colorDeudas,
            )
          else if (!_simuladorAvalancha && bola != null)
            _buildSimuladorResultado(
              titulo: 'Recomendación Bola de Nieve',
              subtitulo: 'Liquidar o reducir la menor deuda (${bola['top_deuda']['banco']})',
              destacado: 'Meses ganados: ¡${bola['meses_ganados']} cuotas antes de lo previsto!',
              razon: bola['razon'] ?? '',
              color: AppTheme.primary,
            )
          else
            Text('No hay deudas de tarjeta activas para simular.', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _buildEmptySimulador() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusCc), border: Border.all(color: AppTheme.borderLight)),
      child: Row(
        children: [
          Icon(Icons.check_circle_outline_rounded, color: AppTheme.secondary, size: 24),
          SizedBox(width: 12),
          Expanded(child: Text('¡Excelente! No tienes compras de tarjeta con cuotas activas pendientes para simular abonos extra.',
              style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, height: 1.3))),
        ],
      ),
    );
  }

  Widget _buildSimuladorTab(String label, bool active, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: active ? AppTheme.primary.withAlpha(25) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: active ? AppTheme.primary : AppTheme.borderLight, width: active ? 1.5 : 1),
        ),
        child: Text(label, textAlign: TextAlign.center,
            style: TextStyle(color: active ? AppTheme.primary : AppTheme.textSecondary, fontWeight: active ? FontWeight.w700 : FontWeight.w500, fontSize: 11)),
      ),
    );
  }

  Widget _buildSimuladorChip(String label, double val) {
    final active = _abonoSimulador == val;
    return InkWell(
      onTap: () => setState(() => _abonoSimulador = val),
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
        decoration: BoxDecoration(
          color: active ? AppTheme.primary : AppTheme.bgCanvas,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(color: active ? AppTheme.primary : AppTheme.borderLight),
        ),
        child: Text(label, style: TextStyle(color: active ? AppTheme.onPrimary : AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildSimuladorResultado({required String titulo, required String subtitulo, required String destacado, required String razon, required Color color}) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: color.withAlpha(15), borderRadius: BorderRadius.circular(AppTheme.radiusCc), border: Border.all(color: color.withAlpha(60))),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(titulo, style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 4),
          Text(subtitulo, style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 12)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(color: color.withAlpha(25), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
            child: Text(destacado, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
          ),
          const SizedBox(height: 8),
          Text(razon, style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, height: 1.3)),
        ],
      ),
    );
  }

  // ─── Camino a Cero Deuda ────────────────────────────────────────────────────

  Widget _buildAbonoExtraSlider(String mesLibre) {
    return StatefulBuilder(
      builder: (context, setStateSlider) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: AppTheme.bgCard,
            borderRadius: BorderRadius.circular(AppTheme.radiusCc),
            border: Border.all(color: AppTheme.borderLight),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Abono Extra (% de Liquidez)', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                  Text('${_pctAbonoExtra.toInt()}%', style: TextStyle(color: AppTheme.secondary, fontWeight: FontWeight.bold)),
                ],
              ),
              SliderTheme(
                data: SliderThemeData(
                  activeTrackColor: AppTheme.secondary,
                  inactiveTrackColor: AppTheme.secondary.withAlpha(40),
                  thumbColor: AppTheme.secondary,
                  overlayColor: AppTheme.secondary.withAlpha(20),
                  trackHeight: 4,
                ),
                child: Slider(
                  value: _pctAbonoExtra,
                  min: 0,
                  max: 100,
                  divisions: 20,
                  onChanged: (val) { setStateSlider(() => _pctAbonoExtra = val); },
                  onChangeEnd: (val) { 
                    setState(() { _pctAbonoExtra = val; }); 

                  },
                ),
              ),
              Text('Destina un porcentaje de tu dinero libre al pago acelerado de tus deudas para calcular cuándo terminarías de pagar.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLineChart(List<dynamic> data, String mesLibre) {
    double maxY = 0;
    for (var d in data) {
      double deuda = (d['deuda_restante'] as num).toDouble();
      maxY = math.max(maxY, deuda);
    }
    if (maxY == 0) maxY = 10000;

    List<FlSpot> spots = [];
    for (int i = 0; i < data.length; i++) {
      spots.add(FlSpot(i.toDouble(), (data[i]['deuda_restante'] as num).toDouble()));
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Proyección estimada', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              Text('Libre de deuda: $mesLibre', style: TextStyle(color: AppTheme.secondary, fontWeight: FontWeight.bold, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY * 1.1,
                lineTouchData: LineTouchData(
                  enabled: true,
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => AppTheme.textPrimary,
                    getTooltipItems: (touchedSpots) => touchedSpots.map((spot) =>
                        LineTooltipItem(formatCOP(spot.y), TextStyle(color: AppTheme.bgCard, fontWeight: FontWeight.bold))).toList(),
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  bottomTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true,
                    interval: math.max(1.0, (data.length / 6).floorToDouble()),
                    getTitlesWidget: (value, meta) {
                      if (value != value.toInt() || value.toInt() < 0 || value.toInt() >= data.length) return const SizedBox.shrink();
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(data[value.toInt()]['label'], style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                      );
                    },
                  )),
                  leftTitles: AxisTitles(sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 36,
                    getTitlesWidget: (val, meta) =>
                        Text('\$${(val / 1000).toStringAsFixed(1)}k', style: TextStyle(color: AppTheme.textMuted, fontSize: 10)),
                  )),
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                ),
                gridData: FlGridData(show: true, drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.grid, strokeWidth: 1)),
                borderData: FlBorderData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    color: AppTheme.colorDeudas,
                    barWidth: 3,
                    isStrokeCapRound: true,
                    dotData: const FlDotData(show: true),
                    belowBarData: BarAreaData(show: true, color: AppTheme.colorDeudas.withAlpha(20)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

}
