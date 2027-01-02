import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/flujo_caja.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../providers/datos_version_provider.dart';
import '../providers/flujo_caja_provider.dart';
import '../widgets/diseno_g.dart';
import '../widgets/estados.dart';
import '../widgets/modal_g.dart';

void abrirFlujoCaja(BuildContext context) =>
    Navigator.push(context, MaterialPageRoute(builder: (_) => const FlujoCajaScreen()));

/// Frase corta con el resultado: cuándo falta dinero y cuánto.
({String titulo, String detalle, GTono tono}) resumenFlujo(DatosFlujo d, FlujoCaja f) {
  final falta = f.primerFaltante;
  final sinNomina = d.nomina.isEmpty && !f.eventos.any((e) => e.tipo == TipoFlujo.ingreso);
  final nota = sinNomina ? ' · sin contar tu nómina' : '';
  if (falta != null) {
    return (
      titulo: 'El ${formatDiaMes(falta.fecha)} te faltarían ${formatCOP(-falta.saldo)}',
      detalle: 'Próximos $diasFlujo días$nota',
      tono: GTono.salida,
    );
  }
  return (
    titulo: 'Te alcanza para los próximos $diasFlujo días',
    detalle: 'Lo más bajo: ${formatCOP(f.minimo.saldo)} el ${formatDiaMes(f.minimo.fecha)}$nota',
    tono: GTono.entrada,
  );
}

/// Aviso de una línea para Inicio.
class AvisoFlujoCaja extends ConsumerWidget {
  const AvisoFlujoCaja({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(flujoCajaProvider).value;
    if (d == null || !d.hayCuentas) return const SizedBox.shrink();
    final r = resumenFlujo(d, d.calcular());
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: GAviso(
        icono: r.tono == GTono.salida ? Icons.warning_amber_rounded : Icons.show_chart_rounded,
        tono: r.tono,
        titulo: r.titulo,
        meta: r.detalle,
        onTap: () => abrirFlujoCaja(context),
      ),
    );
  }
}

/// Módulo de Analíticas: resultado y gráfica; al tocar abre el detalle.
class TarjetaFlujoCaja extends ConsumerWidget {
  const TarjetaFlujoCaja({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final d = ref.watch(flujoCajaProvider).value;
    if (d == null) return const SizedBox(height: 120);
    final f = d.calcular();
    final r = resumenFlujo(d, f);
    return GTarjeta(
      padding: const EdgeInsets.all(AppTheme.espacioLg),
      onTap: () => abrirFlujoCaja(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(children: [
            Expanded(child: Text('Flujo de caja · $diasFlujo días', style: AppTheme.tituloSeccion)),
            Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
          ]),
          const SizedBox(height: 6),
          Text(r.titulo, style: AppTheme.cuerpo.copyWith(fontWeight: FontWeight.w600)),
          Text(r.detalle, style: AppTheme.cuerpoSecundario),
          const SizedBox(height: AppTheme.espacioMd),
          IgnorePointer(child: _Grafica(f)),
        ],
      ),
    );
  }
}

/// Flujo de caja: saldo previsto día a día, qué lo mueve y la nómina esperada.
class FlujoCajaScreen extends ConsumerStatefulWidget {
  const FlujoCajaScreen({super.key});

  @override
  ConsumerState<FlujoCajaScreen> createState() => _FlujoCajaScreenState();
}

class _FlujoCajaScreenState extends ConsumerState<FlujoCajaScreen> {
  bool _conDiario = false;
  bool _incluirCobros = false;
  bool _incluirAhorros = false;
  bool _whatIfAbonoTC = false;
  double _whatIfMonto = 0;
  int _whatIfDia = 15;
  late final TextEditingController _whatIfCtrl = TextEditingController();

  @override
  void dispose() {
    _whatIfCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ref.watch(flujoCajaProvider).when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (e, _) => EstadoError(error: e, onReintentar: () => ref.refrescarDatos()),
            data: (d) => _contenido(d),
          ),
    );
  }

  Widget _contenido(DatosFlujo d) {
    final fBase = d.calcular(
      conGastoDiario: _conDiario,
      incluirCobros: _incluirCobros,
      incluirAhorros: _incluirAhorros,
    );
    final escenario = EscenarioWhatIf(
      monto: _whatIfMonto,
      diaOffset: _whatIfDia,
      esAbonoTarjeta: _whatIfAbonoTC,
    );
    final f = escenario.activo
        ? d.calcular(
            conGastoDiario: _conDiario,
            incluirCobros: _incluirCobros,
            incluirAhorros: _incluirAhorros,
            extra: [escenario.aEvento(DateTime.now())],
          )
        : fBase;
    final r = resumenFlujo(d, f);
    final falta = f.primerFaltante;
    final dias = [for (final x in f.dias) if (x.eventos.isNotEmpty) x];
    final totalCobros = d.eventosCobros.fold<double>(0, (s, e) => s + e.monto);
    final totalAhorros = d.eventosAhorros.fold<double>(0, (s, e) => s + e.monto.abs());
    final hoy = soloDia(DateTime.now());
    final fechaWhatIf = DateTime(hoy.year, hoy.month, hoy.day + _whatIfDia);

    return ListView(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
      children: [
        GCabeceraSecundaria(
          titulo: 'Flujo de caja',
          tooltipVolver: 'Volver',
          onVolver: () => Navigator.maybePop(context),
        ),
        const SizedBox(height: 8),
        GHero(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              GPildora(falta != null ? 'No alcanza' : 'Alcanza',
                  tono: r.tono, icono: falta != null ? Icons.warning_amber_rounded : Icons.check_rounded),
              const SizedBox(height: 12),
              Text(r.titulo, style: AppTheme.tituloSeccion.copyWith(color: AppTheme.heroFg, fontSize: 20)),
              const SizedBox(height: 4),
              Text(r.detalle, style: TextStyle(fontSize: 14, color: AppTheme.heroMuted)),
              const SizedBox(height: 16),
              _Grafica(fBase, escenario: escenario.activo ? f : null),
              if (escenario.activo) ...[
                const SizedBox(height: 6),
                Text(
                  'Línea punteada: escenario con ${_whatIfAbonoTC ? 'abono extra TC' : 'gasto puntual'} '
                  'de ${formatCOP(_whatIfMonto)} el ${formatDiaMes(fechaWhatIf)}',
                  style: TextStyle(fontSize: 12, color: AppTheme.negColor, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 8),
              Text('Hoy tienes ${formatCOP(d.saldo)} en tus cuentas', style: TextStyle(fontSize: 13, color: AppTheme.heroMuted)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GAviso(
          icono: Icons.payments_rounded,
          tono: d.nomina.isEmpty ? GTono.alerta : GTono.entrada,
          titulo: d.nomina.isEmpty ? 'Añade tu nómina' : 'Nómina: mínimo ${formatCOP(d.nomina.first.monto)}',
          meta: d.nomina.isEmpty
              ? 'Sin ella el cálculo solo ve lo que sale'
              : d.ultimaNomina == null
                  ? 'Los días ${d.nomina.map((n) => n.dia).join(' y ')} de cada mes'
                  : 'Recibiste ${formatCOP(d.ultimaNomina!.monto)} el ${formatDiaMes(d.ultimaNomina!.fecha)}',
          onTap: () => _editarNomina(d),
        ),
        if (d.gastoDiario > 0 || d.eventosCobros.isNotEmpty || d.eventosAhorros.isNotEmpty) ...[
          const SizedBox(height: 12),
          GTarjeta(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (d.gastoDiario > 0)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _conDiario,
                    onChanged: (v) => setState(() => _conDiario = v),
                    title: Text('Contar el gasto del día a día', style: AppTheme.cuerpo),
                    subtitle: Text('Unos ${formatCOP(d.gastoDiario)} diarios · promedio 30 días', style: AppTheme.cuerpoSecundario),
                  ),
                if (d.eventosCobros.isNotEmpty) ...[
                  if (d.gastoDiario > 0) Divider(height: 1, color: AppTheme.borderSoft),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _incluirCobros,
                    onChanged: (v) => setState(() => _incluirCobros = v),
                    title: Text('Incluir cobros esperados', style: AppTheme.cuerpo),
                    subtitle: Text('+${formatCOP(totalCobros)} en los próximos $diasFlujo días', style: AppTheme.cuerpoSecundario),
                  ),
                ],
                if (d.eventosAhorros.isNotEmpty) ...[
                  if (d.gastoDiario > 0 || d.eventosCobros.isNotEmpty) Divider(height: 1, color: AppTheme.borderSoft),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _incluirAhorros,
                    onChanged: (v) => setState(() => _incluirAhorros = v),
                    title: Text('Incluir metas de ahorro', style: AppTheme.cuerpo),
                    subtitle: Text('−${formatCOP(totalAhorros)} en los próximos $diasFlujo días', style: AppTheme.cuerpoSecundario),
                  ),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        GTarjeta(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: GEtiqueta('¿Qué pasa si...?')),
                  if (escenario.activo)
                    TextButton(
                      onPressed: () {
                        _whatIfCtrl.clear();
                        setState(() => _whatIfMonto = 0);
                      },
                      child: const Text('Limpiar'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              GSegmentado(
                opciones: const ['Gasto puntual', 'Abono extra TC'],
                seleccionado: _whatIfAbonoTC ? 1 : 0,
                onSelect: (i) => setState(() => _whatIfAbonoTC = i == 1),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _whatIfCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w600),
                decoration: GEntrada.importe(),
                onChanged: (raw) => setState(() => _whatIfMonto = double.tryParse(raw) ?? 0),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Fecha: ${formatDiaMes(fechaWhatIf)} (en $_whatIfDia ${_whatIfDia == 1 ? 'día' : 'días'})',
                      style: AppTheme.cuerpoSecundario,
                    ),
                  ),
                ],
              ),
              Slider(
                value: _whatIfDia.toDouble(),
                min: 0,
                max: diasFlujo.toDouble(),
                divisions: diasFlujo,
                activeColor: AppTheme.primary,
                onChanged: (v) => setState(() => _whatIfDia = v.round()),
              ),
              if (escenario.activo) ...[
                Text(
                  'Saldo más bajo: ${formatCOP(fBase.minimo.saldo)} → ${formatCOP(f.minimo.saldo)}',
                  style: AppTheme.monoStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: f.minimo.saldo < 0 ? AppTheme.negColor : AppTheme.textSecondary,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const GSeccion(titulo: 'Lo que viene'),
        const SizedBox(height: 8),
        if (dias.isEmpty)
          GTarjeta(child: Text('No hay cuotas, suscripciones ni gastos fijos previstos.', style: AppTheme.cuerpoSecundario))
        else
          GLista(filas: [
            for (final x in dias)
              for (final (i, e) in x.eventos.indexed)
                GFila(
                  leading: GIcono(_icono(e.tipo), tono: e.monto > 0 ? GTono.entrada : GTono.neutral),
                  titulo: e.nombre,
                  // El saldo al cierre va en el último movimiento del día.
                  meta: '${formatDiaMes(x.fecha)}'
                      '${i == x.eventos.length - 1 ? ' · saldo ${x.saldo < 0 ? '−' : ''}${formatCOP(x.saldo.abs())}' : ''}',
                  trailing: GCifra('${e.monto > 0 ? '+' : '−'}${formatCOP(e.monto.abs())}',
                      tamano: 15, color: e.monto > 0 ? AppTheme.posColor : null),
                ),
          ]),
        const SizedBox(height: 12),
        Text(
          'Incluye cuotas pendientes, suscripciones (con fin de promoción si aplica) y gastos fijos. '
          'Activa los interruptores para sumar cobros esperados, metas de ahorro o simular un gasto puntual.',
          style: AppTheme.cuerpoSecundario,
        ),
      ],
    );
  }

  IconData _icono(TipoFlujo t) => switch (t) {
        TipoFlujo.ingreso => Icons.payments_rounded,
        TipoFlujo.cuota => Icons.credit_card_rounded,
        TipoFlujo.suscripcion => Icons.autorenew_rounded,
        TipoFlujo.gastoFijo => Icons.home_rounded,
        TipoFlujo.cobro => Icons.call_received_rounded,
        TipoFlujo.ahorro => Icons.savings_rounded,
      };

  Future<void> _editarNomina(DatosFlujo d) async {
    final guardado = await mostrarEditarNomina(context, actual: d.nomina, sugerida: d.nominaSugerida);
    if (guardado && mounted) ref.refrescarDatos();
  }
}

/// Hoja para cambiar el monto y los días de la nómina; true si se guardó.
Future<bool> mostrarEditarNomina(BuildContext context,
        {required List<IngresoEsperado> actual, double sugerida = 0}) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _FormNomina(actual: actual, sugerida: sugerida),
    ) ==
    true;

class _FormNomina extends StatefulWidget {
  final List<IngresoEsperado> actual;
  final double sugerida;
  const _FormNomina({required this.actual, required this.sugerida});

  @override
  State<_FormNomina> createState() => _FormNominaState();
}

class _FormNominaState extends State<_FormNomina> {
  late final _monto = TextEditingController(
      text: widget.actual.isNotEmpty
          ? widget.actual.first.monto.toStringAsFixed(0)
          : widget.sugerida > 0
              ? widget.sugerida.toStringAsFixed(0)
              : '');
  late bool _quincenal = widget.actual.length != 1;
  late final _dia1 = TextEditingController(text: '${widget.actual.firstOrNull?.dia ?? 15}');
  late final _dia2 = TextEditingController(text: '${widget.actual.length > 1 ? widget.actual[1].dia : 30}');
  String? _error;

  @override
  void dispose() {
    _monto.dispose();
    _dia1.dispose();
    _dia2.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final monto = double.tryParse(_monto.text) ?? 0;
    final dias = [int.tryParse(_dia1.text) ?? 0, if (_quincenal) int.tryParse(_dia2.text) ?? 0];
    if (monto <= 0 || dias.any((d) => d < 1 || d > 31)) {
      setState(() => _error = 'Escribe un monto y días entre 1 y 31.');
      return;
    }
    await IngresosEsperadosDao.guardarNomina(monto, dias);
    if (mounted) Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final soloDigitos = [FilteringTextInputFormatter.digitsOnly];
    Widget dia(String etiqueta, TextEditingController c) => Expanded(
          child: GCampo(
            etiqueta: etiqueta,
            child: TextField(
              controller: c,
              keyboardType: TextInputType.number,
              inputFormatters: soloDigitos,
              style: TextStyle(color: AppTheme.textPrimary),
              decoration: GEntrada.texto(),
            ),
          ),
        );
    return GHoja(
      titulo: 'Tu nómina',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Si te pagan distinto cada vez (turnos, recargos, horas extra), pon lo que recibes seguro. '
            'Cuando registres el pago real, ese monto reemplaza al previsto.',
            style: AppTheme.cuerpoSecundario,
          ),
          const SizedBox(height: AppTheme.espacioLg),
          GSegmentado(
            opciones: const ['Mensual', 'Quincenal'],
            seleccionado: _quincenal ? 1 : 0,
            onSelect: (i) => setState(() => _quincenal = i == 1),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          GCampo(
            etiqueta: _quincenal ? 'Mínimo de cada quincena' : 'Mínimo al mes',
            child: TextField(
              controller: _monto,
              keyboardType: TextInputType.number,
              inputFormatters: soloDigitos,
              style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
              decoration: GEntrada.importe(),
            ),
          ),
          if (widget.actual.isEmpty && widget.sugerida > 0) ...[
            const SizedBox(height: 6),
            Text('Propuesto con tu pago más bajo reciente. Bájalo si a veces recibes menos.', style: AppTheme.cuerpoSecundario),
          ],
          const SizedBox(height: AppTheme.espacioLg),
          Row(children: [
            dia(_quincenal ? 'Primer día' : 'Día de pago', _dia1),
            if (_quincenal) ...[const SizedBox(width: AppTheme.espacioMd), dia('Segundo día', _dia2)],
          ]),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: TextStyle(color: AppTheme.negColor)),
          ],
          const SizedBox(height: AppTheme.espacioLg),
          GAcciones(
            textoSecundario: widget.actual.isEmpty ? 'Cancelar' : 'Quitar',
            onSecundario: () async {
              if (widget.actual.isNotEmpty) await IngresosEsperadosDao.guardarNomina(0, const []);
              if (context.mounted) Navigator.pop(context, widget.actual.isNotEmpty);
            },
            textoPrincipal: 'Guardar',
            onPrincipal: _guardar,
          ),
        ],
      ),
    );
  }
}

/// Saldo previsto en escalera: se mantiene plano hasta que algo entra o sale.
/// Cuando [escenario] está presente, se superpone como línea punteada.
class _Grafica extends StatelessWidget {
  final FlujoCaja f;
  final FlujoCaja? escenario;
  const _Grafica(this.f, {this.escenario});

  @override
  Widget build(BuildContext context) {
    final saldos = [for (final d in f.dias) d.saldo];
    final saldosEsc = escenario == null ? null : [for (final d in escenario!.dias) d.saldo];
    final todos = [...saldos, ...?saldosEsc];
    final alto = math.max(0.0, todos.reduce(math.max));
    final bajo = math.min(0.0, todos.reduce(math.min));
    final rango = math.max(1.0, alto - bajo);
    return SizedBox(
      height: 170,
      child: LineChart(LineChartData(
        minY: bajo - rango * 0.05,
        maxY: alto + rango * 0.08,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        extraLinesData: ExtraLinesData(horizontalLines: [
          HorizontalLine(y: 0, color: AppTheme.negColor.withAlpha(150), strokeWidth: 1, dashArray: [4, 4]),
        ]),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 58,
              interval: rango / 3,
              getTitlesWidget: (v, meta) => v == meta.min || v == meta.max
                  ? const SizedBox.shrink()
                  : Text(formatCorto(v), maxLines: 1, style: AppTheme.etiqueta),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 15,
              // La del último día se saldría de la tarjeta.
              getTitlesWidget: (v, meta) => v == meta.max ? const SizedBox.shrink() : Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(v == 0 ? 'hoy' : formatDiaMes(f.dias[v.toInt()].fecha), style: AppTheme.etiqueta),
              ),
            ),
          ),
        ),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            fitInsideHorizontally: true,
            fitInsideVertically: true,
            getTooltipColor: (_) => AppTheme.textPrimary,
            getTooltipItems: (ps) => [
              for (final p in ps)
                LineTooltipItem(
                  '${formatDiaMes(f.dias[p.x.toInt()].fecha)}'
                  '${saldosEsc != null ? (p.barIndex == 0 ? ' · Base' : ' · Qué pasa si') : ''}'
                  '\n${p.y < 0 ? '−' : ''}${formatCOP(p.y.abs())}',
                  TextStyle(color: AppTheme.bgCard, fontWeight: FontWeight.w600, fontSize: 13),
                ),
            ],
          ),
        ),
        lineBarsData: [
          LineChartBarData(
            spots: [for (final (i, s) in saldos.indexed) FlSpot(i.toDouble(), s)],
            isStepLineChart: true,
            lineChartStepData: const LineChartStepData(stepDirection: 0),
            color: AppTheme.chartHi,
            barWidth: 3,
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(show: true, cutOffY: 0, applyCutOffY: true, color: AppTheme.chartHi.withAlpha(30)),
            aboveBarData: BarAreaData(show: true, cutOffY: 0, applyCutOffY: true, color: AppTheme.negColor.withAlpha(50)),
          ),
          if (saldosEsc != null)
            LineChartBarData(
              spots: [for (final (i, s) in saldosEsc.indexed) FlSpot(i.toDouble(), s)],
              isStepLineChart: true,
              lineChartStepData: const LineChartStepData(stepDirection: 0),
              color: AppTheme.negColor,
              barWidth: 2,
              dashArray: [6, 4],
              dotData: const FlDotData(show: false),
            ),
        ],
      )),
    );
  }
}
