import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import '../widgets/modal_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/nivel_riesgo.dart';
import '../core/nomina_prevista.dart';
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
  bool _usarNominaBase = false;
  bool _actualizandoDesdeSlider = false;

  late final TextEditingController _montoCtrl = TextEditingController(text: '0');

  HealthScore? _scoreActual;
  HealthScore? _scoreSimulado;
  double _pctActual = 0;
  double _pctSimulado = 0;
  double _cuotaMensualSimulada = 0;
  double _interesTotalSimulado = 0;
  double _ingresosActuales = 0;
  double _liquidezActual = 0;
  double _liquidezSimulada = 0;
  bool _usoNominaEnSimulacion = false;
  double _nominaPendiente = 0;
  double _maxCupoTarjeta = 0;
  double _cupoTotalTarjetas = 0;
  String? _nombreMejorTarjeta;
  bool _hayTarjetas = false;

  @override
  void dispose() {
    _montoCtrl.dispose();
    super.dispose();
  }

  void _aplicarMontoDesdeTexto(String raw) {
    if (_actualizandoDesdeSlider) return;
    final limpio = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final valor = limpio.isEmpty ? 0.0 : double.tryParse(limpio) ?? 0.0;
    setState(() {
      _montoCredito = valor;
      _haSimulado = false;
    });
  }

  void _aplicarMontoDesdeSlider(double v) {
    final redondeado = (v / 1000).round() * 1000.0;
    _actualizandoDesdeSlider = true;
    _montoCtrl.text = redondeado.round().toString();
    _montoCtrl.selection = TextSelection.collapsed(offset: _montoCtrl.text.length);
    _actualizandoDesdeSlider = false;
    setState(() {
      _montoCredito = redondeado;
      _haSimulado = false;
    });
  }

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
    final cap = data['capacidad_crediticia'] as Map<String, dynamic>;
    final ingresosMes = ((cap['ingresos_previstos'] ?? cap['ingresos_mes']) as num?)?.toDouble() ?? 0.0;
    final nominaBase = (cap['nomina_base'] as num?)?.toDouble() ?? 0.0;
    final ingresosExtra = (cap['ingresos_extraordinarios'] as num?)?.toDouble() ?? 0.0;
    final mostrarToggleNomina = nominaBase > 0 && (ingresosMes <= 0 || ingresosExtra > 0);
    final maxSlider = math.max(50000000.0, _montoCredito);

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
                'Escribe el monto exacto o mueve los controles para ver cómo cambia tu mes.',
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 8),
                    TextField(
                      controller: _montoCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20, fontWeight: FontWeight.w700),
                      decoration: GEntrada.importe(),
                      onChanged: _aplicarMontoDesdeTexto,
                    ),
                    Slider(
                      value: _montoCredito.clamp(0.0, maxSlider),
                      min: 0,
                      max: maxSlider,
                      activeColor: AppTheme.primary,
                      label: formatCOP(_montoCredito),
                      onChanged: _aplicarMontoDesdeSlider,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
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
              if (mostrarToggleNomina) ...[
                Divider(height: 24, color: AppTheme.borderSoft),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _usarNominaBase,
                  onChanged: (v) => setState(() {
                    _usarNominaBase = v;
                    _haSimulado = false;
                  }),
                  title: Text('Simular con nómina base', style: AppTheme.cuerpo),
                  subtitle: Text(
                    ingresosMes <= 0
                        ? 'Aún sin ingresos este mes · usa ${formatCOP(nominaBase)}/mes'
                        : 'Este mes tiene ingresos extraordinarios · compara con ${formatCOP(nominaBase)}/mes',
                    style: AppTheme.cuerpoSecundario,
                  ),
                ),
              ],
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
          if (_hayTarjetas) ...[
            const SizedBox(height: 12),
            _buildCupoCard(),
          ],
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
                Divider(height: 24, color: AppTheme.borderSoft),
                _buildComparisonRow('Interés total', 0, _interesTotalSimulado, suffix: '', isCurrency: true, menorEsMejor: true),
                Divider(height: 24, color: AppTheme.borderSoft),
                _buildComparisonRow('Liquidez restante', _liquidezActual, _liquidezSimulada, suffix: '', isCurrency: true, menorEsMejor: false),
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
    // Lo recibido más la nómina que falta este mes.
    final ingresosReales = ((cap['ingresos_previstos'] ?? cap['ingresos_mes']) as num).toDouble();
    final nominaBase = (cap['nomina_base'] as num?)?.toDouble() ?? 0.0;
    final ingresosExtra = (cap['ingresos_extraordinarios'] as num?)?.toDouble() ?? 0.0;
    final puedeUsarNomina = nominaBase > 0 && (ingresosReales <= 0 || ingresosExtra > 0);
    final usarNomina = _usarNominaBase && puedeUsarNomina;
    final ingresos = usarNomina ? nominaBase : ingresosReales;
    final gastosFijos = (cap['total_gastos_fijos'] as num).toDouble();
    final cuotasTarj = (cap['cuotas_tarjetas_mes'] as num).toDouble();
    final suscripciones = (cap['total_suscripciones'] as num?)?.toDouble() ?? 0.0;
    final pctEndeudamiento = usarNomina
        ? ResumenMensual.endeudamiento(cuotas: cuotasTarj, ingresos: ingresos)
        : (cap['porcentaje_endeudamiento'] as num).toDouble();

    final totales = data['totales'] as Map<String, dynamic>;
    final deudaTarjetas = (totales['deuda_tarjetas'] as num).toDouble();
    final totalAhorros = (totales['total_ahorros'] as num).toDouble();
    final liquidezBase = ingresos - gastosFijos - cuotasTarj - suscripciones;

    // Verificar cupo disponible de tarjetas activas
    final tarjetasRaw = (data['tarjetas'] as List<dynamic>?) ?? const [];
    final activas = [
      for (final raw in tarjetasRaw)
        if (raw is Map && raw['activa'] != 0) Map<String, dynamic>.from(raw),
    ];
    double maxCupo = 0;
    double cupoTotal = 0;
    String? mejorNombre;
    for (final t in activas) {
      final disp = ((t['cupo_disponible'] as num?)?.toDouble() ?? 0.0).clamp(0.0, double.infinity);
      cupoTotal += disp;
      if (disp >= maxCupo) {
        maxCupo = disp;
        final nt = '${t['nombre_tarjeta'] ?? ''}'.trim();
        mejorNombre = nt.isNotEmpty ? nt : '${t['banco'] ?? 'Tarjeta'}';
      }
    }

    // Calcular cuota mensual del nuevo crédito (fórmula de amortización francesa)
    final tasaMensual = _tasaInteres / 100;
    double cuotaMensual;
    if (tasaMensual > 0) {
      cuotaMensual = _montoCredito * (tasaMensual * math.pow(1 + tasaMensual, _plazoMeses)) /
          (math.pow(1 + tasaMensual, _plazoMeses) - 1);
    } else {
      cuotaMensual = _montoCredito / _plazoMeses;
    }
    final interesTotal = math.max(0.0, (cuotaMensual * _plazoMeses) - _montoCredito);

    final baseData = usarNomina
        ? {
            ...data,
            'capacidad_crediticia': {
              ...cap,
              'ingresos_mes': ingresos,
              'ingresos_previstos': ingresos,
              'liquidez_disponible': liquidezBase,
              'porcentaje_endeudamiento': pctEndeudamiento,
              'nivel_riesgo': NivelRiesgo.desdePorcentaje(pctEndeudamiento).codigo,
            },
          }
        : data;

    // Score actual (real o con nómina base si se activó el toggle)
    _scoreActual = calculateHealthScore(baseData);
    _pctActual = pctEndeudamiento;

    // Datos simulados: sumar la nueva deuda y la nueva cuota
    final newCuotasTarj = cuotasTarj + cuotaMensual;
    final newDeudaTarjetas = deudaTarjetas + _montoCredito;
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
    _interesTotalSimulado = interesTotal;
    _ingresosActuales = ingresos;
    _liquidezActual = liquidezBase;
    _liquidezSimulada = newLiquidez;
    _usoNominaEnSimulacion = usarNomina;
    _nominaPendiente = usarNomina ? 0 : (cap['nomina_pendiente'] as num?)?.toDouble() ?? 0;
    _hayTarjetas = activas.isNotEmpty;
    _maxCupoTarjeta = maxCupo;
    _cupoTotalTarjetas = cupoTotal;
    _nombreMejorTarjeta = mejorNombre;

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
                if (_usoNominaEnSimulacion) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Calculado usando tu nómina base (${formatCOP(_ingresosActuales)}/mes).',
                    style: AppTheme.cuerpoSecundario,
                  ),
                ],
                if (_nominaPendiente > 0) ...[
                  const SizedBox(height: 4),
                  Text('${notaNomina(_nominaPendiente)}.', style: AppTheme.cuerpoSecundario),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCupoCard() {
    final cabeUna = _montoCredito <= _maxCupoTarjeta;
    final cabeTotal = _montoCredito <= _cupoTotalTarjetas;
    final GTono tono = cabeUna
        ? GTono.entrada
        : cabeTotal
            ? GTono.alerta
            : GTono.salida;
    final String titulo = cabeUna
        ? 'Cabe en tu cupo disponible'
        : cabeTotal
            ? 'Cupo dividido entre tarjetas'
            : 'Excede tu cupo disponible';
    final String detalle = cabeUna
        ? 'Hasta ${formatCOP(_maxCupoTarjeta)} disponibles en ${_nombreMejorTarjeta ?? 'tu tarjeta'}.'
        : cabeTotal
            ? 'Máximo ${formatCOP(_maxCupoTarjeta)} en una tarjeta; ${formatCOP(_cupoTotalTarjetas)} sumando todas.'
            : 'Tienes ${formatCOP(_cupoTotalTarjetas)} disponibles en total frente a ${formatCOP(_montoCredito)}.';

    return GTarjeta(
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          GIcono(
            cabeUna ? Icons.credit_card_rounded : Icons.credit_card_off_rounded,
            tono: tono,
            tamano: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                const SizedBox(height: 2),
                Text(detalle, style: AppTheme.cuerpoSecundario),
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
