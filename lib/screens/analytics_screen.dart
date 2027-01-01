import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/analytics_provider.dart';
import '../providers/analytics_profile_provider.dart';

import '../core/theme.dart';
import '../core/formatters.dart';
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
  double _abonoSimulador = 200000.0;
  bool _simuladorAvalancha = true;
  String _proyeccionSelectedMonth = sumMonths(mesActual(), 1);
  int _proyeccionOffset = 1;

  Map<String, dynamic>? _lastAdvData;

  @override
  Widget build(BuildContext context) {
    final advancedAsync = ref.watch(advancedAnalyticsProvider(_abonoSimulador));
    final profileState = ref.watch(analyticsProfileProvider);

    // Al cambiar el abono, Riverpod crea un provider nuevo sin datos previos:
    // se conserva el último resultado para no perder la vista.
    if (advancedAsync.hasValue) _lastAdvData = advancedAsync.value;
    final advData = advancedAsync.value ?? _lastAdvData;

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
          Expanded(
            child: profileState.perfilActivoId == 'perfil_reporte'
                ? const ReporteDetalladoView(embebido: true)
                : _buildContent(advData, profileState.modulosActivos),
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
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                profileState.perfilActivo.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: AppTheme.primaryTexto, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 3),
            Icon(Icons.keyboard_arrow_down_rounded, color: AppTheme.primary, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildContent(Map<String, dynamic>? adv, Set<String> modulos) {
    final radar = adv?['radar_hormiga'] as Map<String, dynamic>?;
    final simulador = adv?['simulador'] as Map<String, dynamic>?;
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildMonthSelector(),
          const SizedBox(height: 16),
          BloqueAnaliticaTablero(mes: _selectedMonth, modulos: modulos),

          const SizedBox(height: 8),
          const _SectionTitle(title: 'Proyección de capacidad crediticia'),
          const SizedBox(height: 10),
          _buildProyeccionCapacidadModule(),
          const SizedBox(height: 20),

          if (modulos.contains(AnalyticsModuleIds.radarHormiga) && radar != null) ...[
            const _SectionTitle(title: 'Radar de gastos hormiga'),
            const SizedBox(height: 10),
            _buildRadarHormigaCard(radar),
            const SizedBox(height: 20),
          ],

          if (modulos.contains(AnalyticsModuleIds.simuladorPagos) && simulador != null) ...[
            const _SectionTitle(title: 'Simulador de pagos'),
            const SizedBox(height: 10),
            if ((simulador['deudas'] as List).isNotEmpty) _buildSimuladorDeudaCard(simulador) else _buildEmptySimulador(),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }

  Widget _buildProyeccionCapacidadModule() {
    final proyeccionAsync = ref.watch(proyeccionCapacidadProvider(_proyeccionSelectedMonth));
    return GTarjeta(
      padding: const EdgeInsets.all(16),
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
            skipLoadingOnReload: true,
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
        child: GTarjeta(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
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

  // ─── Simulador ──────────────────────────────────────────────────────────────

  Widget _buildSimuladorDeudaCard(Map<String, dynamic> sim) {
    final avalancha = sim['avalancha'] as Map<String, dynamic>?;
    final bola = sim['bola_nieve'] as Map<String, dynamic>?;

    return GTarjeta(
      padding: const EdgeInsets.all(20),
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
}
