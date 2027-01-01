import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/nivel_riesgo.dart';
import '../core/resumen_mensual.dart';
import '../core/formatters.dart';
import '../core/health_score_calculator.dart';
import '../providers/dashboard_provider.dart';


/// Laboratorio financiero · sistema G: simula una compra o crédito y compara
/// el health score, el endeudamiento y la cuota antes y después.
class SimuladorFinancieroScreen extends ConsumerStatefulWidget {
  const SimuladorFinancieroScreen({super.key});

  @override
  ConsumerState<SimuladorFinancieroScreen> createState() => _SimuladorFinancieroScreenState();
}

class _SimuladorFinancieroScreenState extends ConsumerState<SimuladorFinancieroScreen> {
  double _montoCredito = 0;
  double _tasaInteres = 2.0; // % mensual
  int _plazoMeses = 12;
  bool _haSimulado = false;

  HealthScore? _scoreActual;
  HealthScore? _scoreSimulado;
  double _pctActual = 0;
  double _pctSimulado = 0;
  double _cuotaMensualSimulada = 0;
  double _ingresosActuales = 0;
  double _liquidezSimulada = 0;

  @override
  Widget build(BuildContext context) {
    final dashAsync = ref.watch(dashboardProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: dashAsync.when(
        skipLoadingOnReload: true,
        loading: () => const EstadoCargando(),
        error: (e, _) => EstadoError(error: e),
        data: (response) {
          final data = response['data'] as Map<String, dynamic>;
          return _buildBody(data);
        },
      ),
    );
  }

  Widget _buildBody(Map<String, dynamic> data) {
    return ListView(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
      children: [
        GCabeceraSecundaria(
          titulo: 'Laboratorio financiero',
          tooltipVolver: 'Volver',
          onVolver: () => Navigator.maybePop(context),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Simula antes de decidir', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
              const SizedBox(height: 4),
              Text(
                'Mueve los controles y mira cómo una compra a crédito cambia tu mes.',
                style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        GTarjeta(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Control(
                etiqueta: 'Monto del crédito o compra',
                valor: formatCOP(_montoCredito),
                child: Slider(
                  value: _montoCredito,
                  min: 0,
                  max: 50000000,
                  divisions: 100,
                  activeColor: AppTheme.primary,
                  label: formatCOP(_montoCredito),
                  onChanged: (v) => setState(() {
                    _montoCredito = v;
                    _haSimulado = false;
                  }),
                ),
              ),
              const SizedBox(height: 16),
              _Control(
                etiqueta: 'Plazo',
                valor: '$_plazoMeses ${_plazoMeses == 1 ? 'mes' : 'meses'}',
                child: Slider(
                  value: _plazoMeses.toDouble(),
                  min: 1,
                  max: 48,
                  divisions: 47,
                  activeColor: AppTheme.primary,
                  onChanged: (v) => setState(() {
                    _plazoMeses = v.round();
                    _haSimulado = false;
                  }),
                ),
              ),
              const SizedBox(height: 16),
              _Control(
                etiqueta: 'Tasa mensual',
                valor: '${_tasaInteres.toStringAsFixed(2)}%',
                child: Slider(
                  value: _tasaInteres,
                  min: 0,
                  max: 4,
                  divisions: 400,
                  activeColor: AppTheme.primary,
                  onChanged: (v) => setState(() {
                    _tasaInteres = v;
                    _haSimulado = false;
                  }),
                ),
              ),
            ],
          ),
        ),

        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
            ),
            onPressed: _montoCredito > 0 ? () => _simular(ref) : null,
            child: const Text('Simular impacto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          ),
        ),

        if (_haSimulado && _scoreActual != null && _scoreSimulado != null) ...[
          const SizedBox(height: 20),
          GSeccion(titulo: 'Resultado'),
          const SizedBox(height: 8),
          _buildResultCard(),
          const SizedBox(height: 12),
          GTarjeta(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                _buildComparisonRow('Health score', _scoreActual!.score.toDouble(), _scoreSimulado!.score.toDouble(), suffix: '/100'),
                Divider(height: 24, color: AppTheme.borderSoft),
                _buildComparisonRow('Endeudamiento', _pctActual, _pctSimulado, suffix: '%', menorEsMejor: true),
                Divider(height: 24, color: AppTheme.borderSoft),
                _buildComparisonRow('Cuota nueva', 0, _cuotaMensualSimulada, suffix: '', isCurrency: true, menorEsMejor: true),
              ],
            ),
          ),
        ],
      ],
    );
  }

  void _simular(WidgetRef ref) {
    final dashData = ref.read(dashboardProvider).value;
    if (dashData == null) return;

    final data = dashData['data'] as Map<String, dynamic>;
    final cap = data['capacidad_crediticia'] as Map<String, dynamic>;
    final ingresos = (cap['ingresos_mes'] as num).toDouble();
    final gastosFijos = (cap['total_gastos_fijos'] as num).toDouble();
    final cuotasTarj = (cap['cuotas_tarjetas_mes'] as num).toDouble();
    final pctEndeudamiento = (cap['porcentaje_endeudamiento'] as num).toDouble();

    final totales = data['totales'] as Map<String, dynamic>;
    final deudaTarjetas = (totales['deuda_tarjetas'] as num).toDouble();
    final totalAhorros = (totales['total_ahorros'] as num).toDouble();

    // Calcular cuota mensual del nuevo crédito (fórmula de amortización francesa)
    final tasaMensual = _tasaInteres / 100;
    double cuotaMensual;
    if (tasaMensual > 0) {
      cuotaMensual = _montoCredito * (tasaMensual * math.pow(1 + tasaMensual, _plazoMeses)) /
          (math.pow(1 + tasaMensual, _plazoMeses) - 1);
    } else {
      cuotaMensual = _montoCredito / _plazoMeses;
    }

    // Score actual
    _scoreActual = calculateHealthScore(data);
    _pctActual = pctEndeudamiento;

    // Datos simulados: sumar la nueva deuda y la nueva cuota
    final newCuotasTarj = cuotasTarj + cuotaMensual;
    final newDeudaTarjetas = deudaTarjetas + _montoCredito;
    final suscripciones = (cap['total_suscripciones'] as num?)?.toDouble() ?? 0.0;
    final newLiquidez = ingresos - gastosFijos - newCuotasTarj - suscripciones;
    final newPctEndeudamiento = ResumenMensual.endeudamiento(cuotas: newCuotasTarj, ingresos: ingresos);

    final dataSimulado = {
      'capacidad_crediticia': {
        'ingresos_mes': ingresos,
        'total_gastos_fijos': gastosFijos,
        'cuotas_tarjetas_mes': newCuotasTarj,
        'total_suscripciones': suscripciones,
        'liquidez_disponible': newLiquidez,
        'porcentaje_endeudamiento': newPctEndeudamiento,
        'nivel_riesgo': NivelRiesgo.desdePorcentaje(newPctEndeudamiento).codigo,
      },
      'balance': data['balance'],
      'totales': {
        'deuda_tarjetas': newDeudaTarjetas,
        'cuentas_cobrar': (totales['cuentas_cobrar'] as num?)?.toDouble() ?? 0.0,
        'total_ahorros': totalAhorros,
      },
      'tarjetas': data['tarjetas'],
      'cuentas_en_mora': data['cuentas_en_mora'],
    };

    _scoreSimulado = calculateHealthScore(dataSimulado);
    _pctSimulado = newPctEndeudamiento;
    _cuotaMensualSimulada = cuotaMensual;
    _ingresosActuales = ingresos;
    _liquidezSimulada = newLiquidez;

    setState(() => _haSimulado = true);
  }

  Widget _buildResultCard() {
    if (_ingresosActuales <= 0) {
      return GTarjeta(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const GIcono(Icons.info_outline_rounded, tono: GTono.alerta, tamano: 44),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: GPildora('Sin datos de ingresos', tono: GTono.alerta),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Registra tus ingresos del mes para evaluar si esta cuota de ${formatCOP(_cuotaMensualSimulada)} es viable.',
                    style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final diff = _scoreSimulado!.score - _scoreActual!.score;
    final isGood = diff >= 0 &&
        _scoreSimulado!.score > 0 &&
        _pctSimulado <= 40 &&
        _liquidezSimulada >= 0;
    final tono = isGood ? GTono.entrada : GTono.salida;
    final String detalleScore = diff > 0
        ? 'subiría de ${_scoreActual!.score} a ${_scoreSimulado!.score} puntos'
        : diff < 0
            ? 'caería de ${_scoreActual!.score} a ${_scoreSimulado!.score} puntos'
            : 'se mantiene en ${_scoreSimulado!.score} puntos';
    final String mensaje;
    if (!isGood && _liquidezSimulada < 0) {
      mensaje = 'Tu health score $detalleScore, pero tu liquidez mensual quedaría en ${formatCOP(_liquidezSimulada)}.';
    } else if (!isGood && _pctSimulado > 40) {
      mensaje = 'Tu health score $detalleScore, pero tu endeudamiento llegaría a ${_pctSimulado.round()}%.';
    } else {
      mensaje = 'Tu health score $detalleScore.';
    }

    return GTarjeta(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          GIcono(isGood ? Icons.check_circle_rounded : Icons.warning_rounded, tono: tono, tamano: 44),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GPildora(isGood ? 'Viable' : 'Riesgoso', tono: tono),
                const SizedBox(height: 6),
                Text(
                  mensaje,
                  style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildComparisonRow(
    String label,
    double actual,
    double simulado, {
    required String suffix,
    bool isCurrency = false,
    bool menorEsMejor = false,
  }) {
    final diff = simulado - actual;
    final Color color;
    if (diff.abs() < 1e-6) {
      color = AppTheme.textSecondary;
    } else if (menorEsMejor) {
      color = diff < 0 ? AppTheme.posColor : AppTheme.negColor;
    } else {
      color = diff > 0 ? AppTheme.posColor : AppTheme.negColor;
    }
    String fmt(double v) => isCurrency ? formatCOP(v) : '${v.round()}$suffix';

    return Row(
      children: [
        Expanded(
          flex: 2,
          child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
        ),
        Expanded(
          child: Text(fmt(actual), style: AppTheme.monoStyle(fontSize: 14, color: AppTheme.textMuted), textAlign: TextAlign.end),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Icon(Icons.arrow_right_alt_rounded, size: 18, color: AppTheme.textMuted),
        ),
        Expanded(
          child: Text(fmt(simulado),
              style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color),
              textAlign: TextAlign.end),
        ),
      ],
    );
  }
}

/// Control del laboratorio: etiqueta, valor actual y deslizador.
class _Control extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Widget child;

  const _Control({required this.etiqueta, required this.valor, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(child: GEtiqueta(etiqueta)),
            Text(valor, style: AppTheme.monoStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          ],
        ),
        child,
      ],
    );
  }
}
