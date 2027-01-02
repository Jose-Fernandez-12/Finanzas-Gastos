import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analitica_tablero.dart';
import '../../core/database_service.dart';
import '../../core/formatters.dart';
import '../../core/nivel_riesgo.dart';
import '../../core/nomina_prevista.dart';
import '../../core/reglas_mes.dart';
import '../../core/theme.dart';
import '../../providers/analytics_profile_provider.dart';
import '../../providers/analytics_tablero_provider.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/g_donut.dart';
import '../../widgets/modal_g.dart';
import '../flujo_caja_screen.dart';

const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];
const _mesesLargos = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// 'yyyy-MM' → índice 0..11.
int _indiceMes(String ym) => int.parse(ym.substring(5, 7)) - 1;

/// Mes del periodo `k` meses después de [base] ('yyyy-MM'), en nombre largo: «marzo 2027».
String _etiquetaLarga(String base, int k) {
  final y = int.parse(base.substring(0, 4));
  final m = _indiceMes(base) + k;
  return '${_mesesLargos[m % 12]} ${y + m ~/ 12}';
}

/// Etiqueta corta de un mes desplazado `k` meses: «ene» o «ene '27».
String _etiquetaCorta(String base, int k) {
  final y = int.parse(base.substring(0, 4));
  final m = _indiceMes(base) + k;
  final s = _mesesCortos[m % 12];
  return m % 12 == 0 ? "$s '${((y + m ~/ 12) % 100).toString().padLeft(2, '0')}" : s;
}

String _capitalizar(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Resultado puro del comparador mes contra mes (MoM).
class DeltaMoM {
  final double? porcentaje;
  final bool sinDatosPrevios;
  final bool? favorable;

  const DeltaMoM({
    required this.porcentaje,
    required this.sinDatosPrevios,
    required this.favorable,
  });

  String etiqueta(String? mesPrevioCorto) {
    if (sinDatosPrevios || porcentaje == null) return 'Sin datos previos';
    final p = porcentaje!;
    final signo = p >= 0 ? '+' : '−';
    final sufijo = mesPrevioCorto == null ? '' : ' vs $mesPrevioCorto';
    return '$signo${p.abs().round()}%$sufijo';
  }
}

/// Calcula variación `%` mes contra mes evitando divisiones por cero.
DeltaMoM calcularDeltaMoM(double actual, double? anterior, {required bool subirEsBueno}) {
  if (anterior == null || anterior.abs() < 0.5) {
    return const DeltaMoM(porcentaje: null, sinDatosPrevios: true, favorable: null);
  }
  final pct = (actual - anterior) / anterior.abs() * 100;
  final fav = pct.abs() < 1 ? null : (pct > 0) == subirEsBueno;
  return DeltaMoM(porcentaje: pct, sinDatosPrevios: false, favorable: fav);
}

/// Módulos de Analíticas del mes elegido. [modulos] son los que el perfil tiene activos.
class BloqueAnaliticaTablero extends ConsumerWidget {
  final String mes;
  final Set<String> modulos;
  const BloqueAnaliticaTablero({super.key, required this.mes, required this.modulos});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(analiticaTableroProvider(mes));
    return async.when(
      skipLoadingOnReload: true,
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No se pudieron calcular las analíticas: $e', style: AppTheme.cuerpoSecundario),
      ),
      data: (datos) => ModulosAnaliticaTablero(datos: datos, modulos: modulos),
    );
  }
}

class ModulosAnaliticaTablero extends StatefulWidget {
  final AnaliticaTableroDatos datos;
  final Set<String> modulos;
  const ModulosAnaliticaTablero({super.key, required this.datos, required this.modulos});

  @override
  State<ModulosAnaliticaTablero> createState() => _ModulosAnaliticaTableroState();
}

class _ModulosAnaliticaTableroState extends State<ModulosAnaliticaTablero> {
  double _extraPct = 20;
  bool _soloHabituales = true;
  bool _incluirTarjetas = false;

  @override
  Widget build(BuildContext context) {
    final ver = widget.modulos.contains;
    final secciones = <Widget>[
      if (ver(AnalyticsModuleIds.flujoCaja)) const TarjetaFlujoCaja(),
      if (ver(AnalyticsModuleIds.resumenCards)) ...[_ingresosYGastos(), _gastosPorMes()],
      if (ver(AnalyticsModuleIds.categorias)) _categorias(),
      if (ver(AnalyticsModuleIds.endeudamiento)) _salud(),
      if (ver(AnalyticsModuleIds.termometro) || ver(AnalyticsModuleIds.eficienciaAhorro)) _ahorroYLibre(),
      if (ver(AnalyticsModuleIds.esclavitudFinanciera)) _diasDeTrabajo(),
      if (ver(AnalyticsModuleIds.caminoDeuda)) _deuda(),
      if (ver(AnalyticsModuleIds.dependenciaTarjetas)) _bancos(),
      if (ver(AnalyticsModuleIds.interesQuemado)) _intereses(),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in secciones) ...[s, const SizedBox(height: AppTheme.espacioMd)],
      ],
    );
  }

  AnaliticaTableroDatos get d => widget.datos;
  ResumenMes get mes => d.mes;

  /// El mes anterior, solo si tiene datos con los que comparar.
  ResumenMes? get _anterior => d.historia.length >= 2 ? d.historia[d.historia.length - 2] : null;

  Widget _ingresosYGastos() {
    final mesPrev = _anterior == null ? null : _mesesCortos[_indiceMes(_anterior!.mes)];

    Widget tarjeta(String etiqueta, double valor, double? antes, bool subirEsBueno) {
      final delta = calcularDeltaMoM(valor, antes, subirEsBueno: subirEsBueno);
      final color = delta.favorable == null
          ? null
          : delta.favorable!
              ? AppTheme.posColor
              : AppTheme.negColor;
      return Expanded(
        child: _Tarjeta(
          titulo: etiqueta,
          cifra: formatCOP(valor),
          detalle: delta.sinDatosPrevios ? 'Sin mes anterior para comparar' : delta.etiqueta(mesPrev),
          color: AppTheme.textPrimary,
          colorDetalle: color,
        ),
      );
    }

    Widget chipMom(String etiqueta, double actual, double? antes, bool subirEsBueno) {
      final delta = calcularDeltaMoM(actual, antes, subirEsBueno: subirEsBueno);
      final tono = delta.sinDatosPrevios
          ? GTono.neutral
          : delta.favorable == null
              ? GTono.neutral
              : delta.favorable!
                  ? GTono.entrada
                  : GTono.salida;
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: AppTheme.bgCardWarm,
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(etiqueta, style: AppTheme.etiqueta),
              const SizedBox(height: 2),
              Text(
                formatCOP(actual),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: GPildora(delta.etiqueta(mesPrev), tono: tono),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              tarjeta('Ingresos', mes.ingresos, _anterior?.ingresos, true),
              const SizedBox(width: AppTheme.espacioMd),
              tarjeta('Gastos y cuotas', mes.gastos + mes.cuotas,
                  _anterior == null ? null : _anterior!.gastos + _anterior!.cuotas, false),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.espacioSm),
        GTarjeta(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(child: GEtiqueta('Comparador mes vs mes')),
                  if (_anterior == null)
                    const GPildora('Sin mes anterior', tono: GTono.neutral),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  chipMom('Habituales', mes.habituales, _anterior?.habituales, false),
                  const SizedBox(width: 8),
                  chipMom('Cuotas', mes.cuotas, _anterior?.cuotas, false),
                  const SizedBox(width: 8),
                  chipMom('Liquidez', mes.liquidez, _anterior?.liquidez, true),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _gastosPorMes() {
    final hs = d.historia;
    if (hs.length < 2) {
      return const _Modulo(
        titulo: 'Gastos por mes',
        hijos: [_Texto('Cuando tengas dos meses con datos verás aquí la comparación.')],
      );
    }
    final previos = hs.sublist(0, hs.length - 1);
    final promedio = previos.fold<double>(0, (a, m) => a + m.habituales) / previos.length;
    final hayExtra = hs.any((m) => m.extraordinarios > 0);
    return _Modulo(
      titulo: 'Gastos por mes',
      hijos: [
        SizedBox(
          height: 160,
          child: BarChart(BarChartData(
            alignment: BarChartAlignment.spaceAround,
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: FlTitlesData(
              topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  getTitlesWidget: (v, _) => Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(_etiquetaCorta(hs[v.toInt()].mes, 0), style: AppTheme.etiqueta),
                  ),
                ),
              ),
            ),
            barGroups: [
              for (final (i, m) in hs.indexed)
                BarChartGroupData(x: i, barRods: [
                  BarChartRodData(
                    toY: m.gastos,
                    width: 18,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm / 2),
                    color: AppTheme.chartHi,
                    rodStackItems: [
                      BarChartRodStackItem(0, m.habituales, i == hs.length - 1 ? AppTheme.chartHi : AppTheme.chartBar),
                      BarChartRodStackItem(m.habituales, m.gastos, AppTheme.warnColor),
                    ],
                  ),
                ]),
            ],
          )),
        ),
        const SizedBox(height: AppTheme.espacioSm),
        if (hayExtra) ...[
          _Leyenda([(AppTheme.chartHi, 'Habituales'), (AppTheme.warnColor, 'Extraordinarios')]),
          const SizedBox(height: AppTheme.espacioSm),
        ],
        _Texto('Gasto habitual medio de los meses anteriores: ${formatCOP(promedio)} · '
            'este mes ${mes.habituales > promedio ? 'por encima' : 'por debajo'}'),
      ],
    );
  }

  Widget _categorias() {
    final hayExtra = d.extraordinarios.isNotEmpty;
    final hayTarjetas = d.totalComprasTarjetaMes > 0;
    final usarHabituales = hayExtra && _soloHabituales;
    final cats = _incluirTarjetas && hayTarjetas
        ? (usarHabituales ? d.categoriasHabitualesConTarjeta : d.categoriasConTarjeta)
        : (usarHabituales ? d.categoriasHabituales : d.categorias);
    final hayDatos = cats.any((c) => c.valor > 0);
    return _Modulo(
      titulo: 'Gastos por categoría',
      subtitulo: _capitalizar(_etiquetaLarga(mes.mes, 0)),
      hijos: [
        if (hayExtra && hayDatos) ...[
          GSegmentado(
            opciones: const ['Habituales', 'Todos'],
            seleccionado: _soloHabituales ? 0 : 1,
            onSelect: (i) => setState(() => _soloHabituales = i == 0),
          ),
          const SizedBox(height: AppTheme.espacioSm),
        ],
        if (hayTarjetas) ...[
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: Text('Incluir compras con tarjeta', style: AppTheme.cuerpo),
              subtitle: Text(
                '${formatCOP(d.totalComprasTarjetaMes)} en compras del mes',
                style: AppTheme.cuerpoSecundario,
              ),
              activeThumbColor: AppTheme.primary,
              value: _incluirTarjetas,
              onChanged: (v) => setState(() => _incluirTarjetas = v),
            ),
          ),
          const SizedBox(height: AppTheme.espacioSm),
        ],
        if (!hayDatos)
          const _Texto('Sin gastos registrados para analizar este mes.')
        else ...[
          GDonut(
            items: [for (final (i, c) in cats.indexed) (c.nombre, c.valor, AppTheme.chart(i + 1))],
            centro: formatCOP(cats.fold<double>(0, (a, c) => a + c.valor)),
            etiquetaCentro: 'gastado',
            onSliceTap: (categoria) => _mostrarDrilldownCategoria(
              context,
              categoria: categoria,
              usarHabituales: usarHabituales,
              incluirTarjetas: _incluirTarjetas && hayTarjetas,
            ),
          ),
          const SizedBox(height: 6),
          Text('Toca una categoría para ver los movimientos.', style: AppTheme.cuerpoSecundario.copyWith(fontSize: 12)),
          if (hayExtra && _soloHabituales) ...[
            const SizedBox(height: AppTheme.espacioMd),
            GEtiqueta('Aparte, extraordinarios'),
            for (final g in d.extraordinarios)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  Expanded(child: Text('${g['nombre']}', maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.cuerpoSecundario)),
                  const SizedBox(width: 12),
                  Text(formatCOP((g['monto'] as num).toDouble()), style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                ]),
              ),
          ],
        ],
      ],
    );
  }

  Widget _salud() {
    final s = d.salud;
    final nivel = NivelRiesgo.desdePorcentaje(d.endeudamiento);
    return _Modulo(
      titulo: 'Salud financiera',
      hijos: [
        if (d.previsto.ingresos <= 0)
          const _Texto('Registra los ingresos del mes para calcular tu salud financiera.')
        else ...[
          Center(child: _Anillo(valor: s.score / 100, etiqueta: '${s.score}')),
          const SizedBox(height: AppTheme.espacioSm),
          Center(child: Text('${_capitalizar(s.label.toLowerCase())} · ${s.score} de 100', style: AppTheme.tituloSeccion)),
          const SizedBox(height: AppTheme.espacioMd),
          for (final (nombre, puntos) in s.factores)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.espacioMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: Text(nombre, style: AppTheme.cuerpoSecundario)),
                    Text('$puntos/100', style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  ]),
                  const SizedBox(height: 6),
                  GBarra(
                    valor: puntos / 100,
                    color: puntos >= 60 ? AppTheme.posColor : puntos >= 40 ? AppTheme.warnColor : AppTheme.negColor,
                    semantica: nombre,
                  ),
                ],
              ),
            ),
          _Texto('Endeudamiento ${d.endeudamiento.round()}% (riesgo ${nivel.label.toLowerCase()}): lo que se va en cuotas. '
              'Sumando los gastos, se te va el ${d.comprometido.round()}% de lo que entra.'),
          if (d.nominaPendiente > 0) _Texto('${notaNomina(d.nominaPendiente)}.'),
        ],
      ],
    );
  }

  Widget _ahorroYLibre() {
    final ahorro = d.previsto.ingresos > 0 ? d.previsto.liquidez / d.previsto.ingresos * 100 : 0.0;
    final libreDia = math.max(0.0, d.previsto.liquidez) / math.max(1, d.diasRestantes);
    final tiles = [
      if (widget.modulos.contains(AnalyticsModuleIds.eficienciaAhorro))
        _Tarjeta(
          titulo: 'Tasa de ahorro',
          cifra: '${ahorro.round()}%',
          detalle: 'Te quedan ${d.previsto.liquidez < 0 ? '−' : ''}${formatCOP(d.previsto.liquidez.abs())} de lo que ${d.nominaPendiente > 0 ? 'entra' : 'entró'}',
          color: ahorro >= 20 ? AppTheme.posColor : ahorro >= 10 ? AppTheme.warnColor : AppTheme.negColor,
        ),
      if (widget.modulos.contains(AnalyticsModuleIds.termometro) && d.diasRestantes > 0)
        _Tarjeta(
          titulo: 'Libre de culpa',
          cifra: formatCOP(libreDia),
          detalle: d.diasRestantes == 1 ? 'para hoy, último día del mes' : 'por día en los ${d.diasRestantes} días que quedan',
          color: AppTheme.textPrimary,
        ),
    ];
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, t) in tiles.indexed) ...[
            if (i > 0) const SizedBox(width: AppTheme.espacioMd),
            Expanded(child: t),
          ],
        ],
      ),
    );
  }

  Widget _diasDeTrabajo() {
    final dias = diasTrabajo(ingresos: d.previsto.ingresos, gastos: d.previsto.gastos, cuotas: d.previsto.cuotas);
    return _Modulo(
      titulo: 'Días de trabajo para tus obligaciones',
      hijos: [
        if (d.previsto.ingresos <= 0)
          const _Texto('Aún no hay ingresos este mes.')
        else ...[
          _Reparto([
            (dias.gastos, AppTheme.segGastos),
            (dias.cuotas, AppTheme.segCuotas),
            (dias.libres, AppTheme.segLibre),
          ]),
          const SizedBox(height: AppTheme.espacioMd),
          _FilaDias(AppTheme.segGastos, '${dias.gastos.toStringAsFixed(1).replaceAll('.', ',')} días', 'Gastos'),
          _FilaDias(AppTheme.segCuotas, '${dias.cuotas.toStringAsFixed(1).replaceAll('.', ',')} días', 'Cuotas'),
          _FilaDias(AppTheme.segLibre, '${dias.libres.toStringAsFixed(1).replaceAll('.', ',')} días', 'Libres'),
          const SizedBox(height: AppTheme.espacioSm),
          _Texto('Ingreso diario: ${formatCOP(dias.ingresoDiario)}'),
          if (d.nominaPendiente > 0) _Texto('${notaNomina(d.nominaPendiente)}.'),
        ],
      ],
    );
  }

  Widget _deuda() {
    final hoy = mesActual();
    final proy = proyectarDeuda(d.capitalPorMes, mesActual: hoy, abono: math.max(0.0, d.previsto.liquidez) * _extraPct / 100);
    final ahorrados = proy.mesesSinAbono - proy.mesesConAbono;
    return _Modulo(
      titulo: 'Camino a cero deuda',
      hijos: [
        if (d.capitalPorMes.isEmpty)
          const _Texto('No tienes deudas de tarjeta: ya estás libre de deudas.')
        else ...[
          Row(
            children: [
              Expanded(child: Text('Abono extra mensual', style: AppTheme.cuerpo)),
              Text('${_extraPct.round()}%', style: AppTheme.monoStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            ],
          ),
          Slider(
            value: _extraPct,
            min: 0,
            max: 100,
            divisions: 20,
            activeColor: AppTheme.primary,
            label: '${_extraPct.round()}%',
            onChanged: (v) => setState(() => _extraPct = v),
          ),
          _Texto('${formatCOP(proy.abonoMensual)} al mes de lo que te queda libre, además de tus cuotas'),
          const SizedBox(height: AppTheme.espacioSm),
          Row(
            children: [
              Expanded(child: _Estadistica('Libre de deuda', _capitalizar(_etiquetaLarga(hoy, proy.mesesConAbono)))),
              Expanded(child: _Estadistica('Te ahorras', '$ahorrados ${ahorrados == 1 ? 'mes' : 'meses'}')),
            ],
          ),
          if (proy.base.length > 1) ...[
            const SizedBox(height: AppTheme.espacioMd),
            SizedBox(
              height: 170,
              child: LineChart(LineChartData(
                minY: 0,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 52,
                      interval: math.max(1, proy.base.first / 3),
                      getTitlesWidget: (v, _) => Text(formatCorto(v), maxLines: 1, style: AppTheme.etiqueta),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: math.max(1, (proy.base.length / 6).floorToDouble()),
                      getTitlesWidget: (v, _) => Text(_etiquetaCorta(hoy, v.toInt()), style: AppTheme.etiqueta),
                    ),
                  ),
                ),
                lineBarsData: [
                  _linea(proy.base, AppTheme.textMuted, dashed: true),
                  _linea(proy.conAbono, AppTheme.chartHi),
                ],
              )),
            ),
            const SizedBox(height: AppTheme.espacioSm),
            _Leyenda([
              (AppTheme.textMuted, 'Solo tus cuotas'),
              (AppTheme.chartHi, 'Con abono extra'),
            ]),
          ],
        ],
      ],
    );
  }

  Widget _bancos() {
    final total = d.bancos.fold<double>(0, (a, b) => a + b.cuotaMes);
    return _Modulo(
      titulo: 'Carga por banco',
      subtitulo: d.mesCuotas == null ? null : 'Cuotas de ${_etiquetaLarga(d.mesCuotas!, 0)}',
      hijos: [
        if (d.bancos.isEmpty)
          const _Texto('No hay cuotas activas de tarjeta.')
        else
          for (final b in d.bancos)
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.espacioMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(b.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.cuerpo)),
                      Text(formatCOP(b.cuotaMes), style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GBarra(valor: total > 0 ? b.cuotaMes / total : 0, color: AppTheme.primary, semantica: b.nombre),
                  const SizedBox(height: 4),
                  _Texto('${porcentaje(b.cuotaMes, total)}% de tus cuotas · cupo usado ${b.cupoUsadoPct.round()}%'),
                ],
              ),
            ),
      ],
    );
  }

  Widget _intereses() => _Modulo(
        titulo: 'Intereses que pagas',
        subtitulo: d.mesCuotas == null ? null : _capitalizar(_etiquetaLarga(d.mesCuotas!, 0)),
        hijos: [
          Text(formatCOP(d.interesMesCuotas),
              style: AppTheme.monoStyle(color: AppTheme.negColor, fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          _Texto('En tus próximas cuotas · ${formatCOP(d.interesPendiente)} en total hasta terminar de pagar'),
        ],
      );

  Future<void> _mostrarDrilldownCategoria(
    BuildContext context, {
    required String categoria,
    required bool usarHabituales,
    required bool incluirTarjetas,
  }) async {
    final mesClave = mes.mes;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _HojaDetalleCategoria(
        mes: mesClave,
        categoria: categoria,
        usarHabituales: usarHabituales,
        incluirTarjetas: incluirTarjetas,
      ),
    );
  }

  LineChartBarData _linea(List<double> vals, Color color, {bool dashed = false}) => LineChartBarData(
        spots: [for (var i = 0; i < vals.length; i++) FlSpot(i.toDouble(), vals[i])],
        color: color,
        barWidth: 3,
        dotData: const FlDotData(show: false),
        dashArray: dashed ? [6, 4] : null,
      );
}

/// Caja de módulo: título de sección y contenido en una tarjeta G.
class _Modulo extends StatelessWidget {
  final String titulo;
  final String? subtitulo;
  final List<Widget> hijos;
  const _Modulo({required this.titulo, required this.hijos, this.subtitulo});

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      padding: const EdgeInsets.all(AppTheme.espacioLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: Text(titulo, style: AppTheme.tituloSeccion)),
              if (subtitulo != null) Text(subtitulo!, style: AppTheme.cuerpoSecundario),
            ],
          ),
          const SizedBox(height: AppTheme.espacioMd),
          ...hijos,
        ],
      ),
    );
  }
}

class _Texto extends StatelessWidget {
  final String texto;
  const _Texto(this.texto);

  @override
  Widget build(BuildContext context) => Text(texto, style: AppTheme.cuerpoSecundario);
}

class _Estadistica extends StatelessWidget {
  final String etiqueta;
  final String valor;
  const _Estadistica(this.etiqueta, this.valor);

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GEtiqueta(etiqueta),
          const SizedBox(height: 4),
          Text(valor, style: AppTheme.tituloSeccion),
        ],
      );
}

class _Leyenda extends StatelessWidget {
  final List<(Color, String)> items;
  const _Leyenda(this.items);

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppTheme.espacioMd,
        runSpacing: 6,
        children: [
          for (final (c, t) in items)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
              const SizedBox(width: 6),
              Text(t, style: AppTheme.cuerpoSecundario),
            ]),
        ],
      );
}

/// Anillo de puntuación 0..100 (`gauge()` del tablero).
class _Anillo extends StatelessWidget {
  final double valor;
  final String etiqueta;
  const _Anillo({required this.valor, required this.etiqueta});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 120,
      height: 120,
      child: CustomPaint(
        painter: _ArcoPainter(valor.clamp(0.0, 1.0), AppTheme.chartHi, AppTheme.grid),
        child: Center(child: Text(etiqueta, style: AppTheme.display.copyWith(fontSize: 32))),
      ),
    );
  }
}

class _ArcoPainter extends CustomPainter {
  final double valor;
  final Color color;
  final Color fondo;
  const _ArcoPainter(this.valor, this.color, this.fondo);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2 - 8;
    final centro = size.center(Offset.zero);
    final base = Paint()
      ..color = fondo
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    final arco = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(centro, r, base);
    canvas.drawArc(Rect.fromCircle(center: centro, radius: r), -math.pi / 2, 2 * math.pi * valor, false, arco);
  }

  @override
  bool shouldRepaint(covariant _ArcoPainter old) => old.valor != valor || old.color != color || old.fondo != fondo;
}

/// Tarjeta de estadística (`.card.stat` del tablero).
class _Tarjeta extends StatelessWidget {
  final String titulo;
  final String cifra;
  final String detalle;
  final Color color;
  final Color? colorDetalle;
  const _Tarjeta({required this.titulo, required this.cifra, required this.detalle, required this.color, this.colorDetalle});

  @override
  Widget build(BuildContext context) => GTarjeta(
        padding: const EdgeInsets.all(AppTheme.espacioLg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            GEtiqueta(titulo),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(cifra, style: AppTheme.monoStyle(color: color, fontSize: 24, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 6),
            Text(detalle, style: AppTheme.cuerpoSecundario.copyWith(color: colorDetalle)),
          ],
        ),
      );
}

/// Barra partida de tres partes (`stackBar()` del tablero).
class _Reparto extends StatelessWidget {
  final List<(double, Color)> partes;
  const _Reparto(this.partes);

  @override
  Widget build(BuildContext context) {
    final visibles = partes.where((p) => p.$1 > 0).toList();
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusPill),
      child: SizedBox(
        height: 12,
        child: Row(
          children: [
            if (visibles.isEmpty) Expanded(child: Container(color: AppTheme.bgCardWarm)),
            for (final p in visibles)
              Expanded(flex: math.max(1, (p.$1 * 1000).round()), child: Container(color: p.$2)),
          ],
        ),
      ),
    );
  }
}

class _HojaDetalleCategoria extends StatelessWidget {
  final String mes;
  final String categoria;
  final bool usarHabituales;
  final bool incluirTarjetas;

  const _HojaDetalleCategoria({
    required this.mes,
    required this.categoria,
    required this.usarHabituales,
    required this.incluirTarjetas,
  });

  Future<List<Map<String, dynamic>>> _cargarItems() async {
    final db = DatabaseService.instance;
    final gastosRows = await db.query(
      "SELECT g.nombre, g.monto, g.dia_pago, g.es_fijo, g.extraordinario, g.notas, "
      "COALESCE(c.nombre, 'Otros') AS categoria_nombre "
      "FROM gastos_fijos g LEFT JOIN categorias_gasto c ON c.id = g.categoria_id "
      "WHERE ${ReglasMes.gastos('g.')} ORDER BY g.monto DESC",
      [mes, mes],
    );
    final clasificados = GastosClasificados.desde(gastosRows);
    final baseGastos = usarHabituales ? clasificados.habituales : clasificados.filas;

    final items = <Map<String, dynamic>>[];
    for (final g in baseGastos) {
      if ('${g['categoria_nombre']}' != categoria) continue;
      if (incluirTarjetas && '${g['notas'] ?? ''}'.startsWith('Auto-detectado · TC ')) {
        continue;
      }
      items.add({
        'titulo': '${g['nombre'] ?? 'Gasto'}',
        'meta': '${g['es_fijo'] == 1 ? 'Fijo' : 'Puntual'} · día ${g['dia_pago'] ?? '-'}',
        'monto': (g['monto'] as num?)?.toDouble() ?? 0.0,
        'es_tc': false,
      });
    }

    if (incluirTarjetas) {
      final comprasRows = await db.query(
        "SELECT c.descripcion, c.monto_total AS monto, c.fecha_compra, c.num_cuotas, "
        "COALESCE(t.nombre_tarjeta, t.banco, 'TC') AS tarjeta_nombre, "
        "COALESCE(cg.nombre, 'Otros') AS categoria_nombre "
        "FROM compras_tarjeta c "
        "JOIN tarjetas_credito t ON t.id = c.tarjeta_id "
        "LEFT JOIN categorias_gasto cg ON cg.id = c.categoria_id "
        "WHERE t.activa = 1 AND substr(c.fecha_compra, 1, 7) = ? "
        "AND COALESCE(cg.nombre, 'Otros') = ? "
        "ORDER BY c.monto_total DESC",
        [mes, categoria],
      );
      for (final c in comprasRows) {
        final cuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
        items.add({
          'titulo': '${c['descripcion'] ?? 'Compra TC'}',
          'meta': 'TC · ${c['tarjeta_nombre']} · $cuotas ${cuotas == 1 ? 'cuota' : 'cuotas'}',
          'monto': (c['monto'] as num?)?.toDouble() ?? 0.0,
          'es_tc': true,
        });
      }
    }

    items.sort((a, b) => (b['monto'] as double).compareTo(a['monto'] as double));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: categoria,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _cargarItems(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          if (snapshot.hasError) {
            return Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No se pudo cargar el detalle: ${snapshot.error}', style: AppTheme.cuerpoSecundario),
            );
          }
          final items = snapshot.data ?? const [];
          if (items.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('No hay movimientos registrados para $categoria en $mes.', style: AppTheme.cuerpoSecundario),
            );
          }
          final total = items.fold<double>(0.0, (a, e) => a + (e['monto'] as double));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${_capitalizar(_etiquetaLarga(mes, 0))} · Total ${formatCOP(total)}',
                style: AppTheme.cuerpoSecundario,
              ),
              const SizedBox(height: AppTheme.espacioMd),
              GLista(
                filas: [
                  for (final it in items)
                    GFila(
                      leading: GIcono(
                        it['es_tc'] == true ? Icons.credit_card_rounded : Icons.receipt_long_rounded,
                        tono: it['es_tc'] == true ? GTono.tarjeta : GTono.salida,
                      ),
                      titulo: '${it['titulo']}',
                      meta: '${it['meta']}',
                      trailing: GCifra(formatCOP(it['monto'] as double), tamano: 15),
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FilaDias extends StatelessWidget {
  final Color color;
  final String dias;
  final String etiqueta;
  const _FilaDias(this.color, this.dias, this.etiqueta);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 8),
            Text(dias, style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Text(etiqueta, style: AppTheme.cuerpoSecundario),
          ],
        ),
      );
}
