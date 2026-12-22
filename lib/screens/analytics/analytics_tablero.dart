import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analitica_tablero.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../providers/analytics_tablero_provider.dart';
import '../../widgets/diseno_g.dart';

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

/// Bloque de Analíticas del tablero: lee el provider de solo lectura y muestra los módulos.
class BloqueAnaliticaTablero extends ConsumerWidget {
  const BloqueAnaliticaTablero({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(analiticaTableroProvider);
    return async.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Padding(
        padding: const EdgeInsets.all(16),
        child: Text('No se pudieron calcular las analíticas: $e', style: AppTheme.cuerpoSecundario),
      ),
      data: (datos) => ModulosAnaliticaTablero(datos: datos),
    );
  }
}

/// Módulos de Analíticas del tablero (en el orden del tablero), con datos reales.
class ModulosAnaliticaTablero extends StatefulWidget {
  final AnaliticaTableroDatos datos;
  const ModulosAnaliticaTablero({super.key, required this.datos});

  @override
  State<ModulosAnaliticaTablero> createState() => _ModulosAnaliticaTableroState();
}

class _ModulosAnaliticaTableroState extends State<ModulosAnaliticaTablero> {
  double _extraPct = 20; // el tablero empieza en 20 %

  @override
  Widget build(BuildContext context) {
    final d = widget.datos;
    final mes = d.mes;
    final liq = mes.liquidez;
    final score = puntuacionSalud(endeudamiento: mes.endeudamiento, mora: d.mora, liquidez: liq);
    final proy = proyectarDeuda(d.compras, liquidez: liq, extraPct: _extraPct);
    final dias = diasTrabajo(ingresos: mes.ingresos, gastos: mes.gastos, cuotas: mes.cuotas, abonos: mes.abonos);
    final ahorro = mes.ingresos > 0 ? liq / mes.ingresos * 100 : 0.0;
    final libreDia = math.max(0.0, liq) / math.max(1, d.diasRestantes);
    final totalCuotas = d.bancos.fold<double>(0, (a, b) => a + b.cuotaMes);
    final historia = d.historia;
    final promedio = historia.fold<double>(0, (a, m) => a + m.gastos) / historia.length;
    final gastoMes = mes.gastos;

    final secciones = <Widget>[
      // 1. Proyección libre de deuda
      _Modulo(
        titulo: 'Proyección libre de deuda',
        hijos: [
          if (proy.base.first <= 0)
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
              max: 50,
              divisions: 10,
              activeColor: AppTheme.primary,
              label: '${_extraPct.round()}%',
              onChanged: (v) => setState(() => _extraPct = v),
            ),
            _Texto('${formatCOP(proy.abonoMensual)}/mes de tu liquidez, aplicado primero a la deuda más grande'),
            const SizedBox(height: AppTheme.espacioSm),
            Row(
              children: [
                Expanded(child: _Estadistica('Libre de deuda', _capitalizar(_etiquetaLarga(mesActualYm(), proy.mesesConAbono)))),
                Expanded(
                  child: _Estadistica(
                    'Te ahorras',
                    '${proy.mesesSinAbono - proy.mesesConAbono} ${proy.mesesSinAbono - proy.mesesConAbono == 1 ? 'mes' : 'meses'}',
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppTheme.espacioMd),
            SizedBox(
              height: 170,
              child: LineChart(LineChartData(
                gridData: FlGridData(show: true, drawVerticalLine: false,
                    getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.chart(1).withAlpha(0), strokeWidth: 1)),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: math.max(1, (proy.base.length / 6).floorToDouble()),
                      getTitlesWidget: (v, _) => Text(
                        _etiquetaCorta(mesActualYm(), v.toInt()),
                        style: AppTheme.etiqueta,
                      ),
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
              (AppTheme.textMuted, 'Sin abono · ${proy.mesesSinAbono} meses'),
              (AppTheme.chartHi, 'Con abono · ${proy.mesesConAbono} meses'),
            ]),
          ],
        ],
      ),

      // 2. Salud financiera
      _Modulo(
        titulo: 'Salud financiera',
        hijos: [
          Center(
            child: _Anillo(valor: score / 100, etiqueta: '$score'),
          ),
          const SizedBox(height: AppTheme.espacioSm),
          Center(child: Text('${etiquetaSalud(score)} · $score de 100', style: AppTheme.tituloSeccion)),
          const SizedBox(height: AppTheme.espacioMd),
          for (final f in factoresSalud(
            ingresos: mes.ingresos,
            endeudamiento: mes.endeudamiento,
            liquidez: liq,
            mora: d.mora,
            deudaTarjetas: d.deudaTarjetas,
            cupoTotal: d.cupoTotal,
          ))
            Padding(
              padding: const EdgeInsets.only(bottom: AppTheme.espacioMd),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(f.nombre, style: AppTheme.cuerpoSecundario)),
                      Text(f.valor, style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GBarra(valor: f.puntaje / 100, color: _colorNivel(f.nivel), semantica: f.nombre),
                ],
              ),
            ),
        ],
      ),

      // 3. Gastos por categoría
      _Modulo(
        titulo: 'Gastos por categoría',
        subtitulo: _capitalizar(_etiquetaLarga(mesActualYm(), 0)),
        hijos: [
          if (d.categorias.isEmpty || d.categorias.every((c) => c.valor <= 0))
            const _Texto('Sin gastos registrados para analizar este mes.')
          else
            _Donut(
              items: [
                for (var i = 0; i < d.categorias.length; i++)
                  (d.categorias[i].nombre, d.categorias[i].valor, AppTheme.chart(i + 1)),
              ],
              centro: formatCOP(d.categorias.fold<double>(0, (a, c) => a + c.valor)),
              etiquetaCentro: 'gastado',
            ),
        ],
      ),

      // 4. Gastos últimos 6 meses
      _Modulo(
        titulo: 'Gastos · últimos 6 meses',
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
                      child: Text(_etiquetaCorta(mesActualYm(), v.toInt() - 5), style: AppTheme.etiqueta),
                    ),
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < historia.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: historia[i].gastos,
                      width: 18,
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm / 2),
                      color: i == historia.length - 1 ? AppTheme.chartHi : AppTheme.chartBar,
                    ),
                  ]),
              ],
            )),
          ),
          const SizedBox(height: AppTheme.espacioSm),
          _Texto(
            'Promedio mensual ${formatCOP(promedio)} · este mes ${gastoMes > promedio ? 'por encima' : 'por debajo'} del promedio',
          ),
        ],
      ),

      // 5. Tasa de ahorro y libre de culpa
      Row(
        children: [
          Expanded(
            child: _Tarjeta(
              titulo: 'Tasa de ahorro',
              cifra: '${ahorro.round()}%',
              detalle: ahorro >= 20
                  ? 'Excelente disciplina financiera. Sigue así.'
                  : ahorro >= 10
                      ? 'Ahorro moderado. Intenta reducir gastos variables.'
                      : 'Tasa de ahorro baja. Revisa tus gastos este mes.',
              color: ahorro >= 20 ? AppTheme.posColor : ahorro >= 10 ? AppTheme.warnColor : AppTheme.negColor,
            ),
          ),
          const SizedBox(width: AppTheme.espacioMd),
          Expanded(
            child: _Tarjeta(
              titulo: 'Libre de culpa',
              cifra: formatCOP(libreDia),
              detalle: 'por día hasta fin de mes (${formatCOP(libreDia * 7)}/sem)',
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
      const SizedBox(height: AppTheme.espacioMd),

      // 6. Días de trabajo para tus obligaciones
      _Modulo(
        titulo: 'Días de trabajo para tus obligaciones',
        hijos: [
          if (mes.ingresos <= 0)
            const _Texto('Aún no hay ingresos este mes.')
          else ...[
            _Reparto([
              (dias.gastos, AppTheme.chart(3)),
              (dias.cuotas, AppTheme.chart(4)),
              (dias.libres, AppTheme.chartHi),
            ]),
            const SizedBox(height: AppTheme.espacioMd),
            _FilaDias(AppTheme.chart(3), '${dias.gastos.toStringAsFixed(1)} días', 'Gastos'),
            _FilaDias(AppTheme.chart(4), '${dias.cuotas.toStringAsFixed(1)} días', 'Cuotas'),
            _FilaDias(AppTheme.chartHi, '${dias.libres.toStringAsFixed(1)} días', 'Libres'),
            const SizedBox(height: AppTheme.espacioSm),
            _Texto('Ingreso diario: ${formatCOP(dias.ingresoDiario)}'),
          ],
        ],
      ),

      // 7. Carga por banco
      _Modulo(
        titulo: 'Carga por banco',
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
                        Text('${formatCOP(b.cuotaMes)}/mes', style: AppTheme.monoStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    GBarra(
                      valor: totalCuotas > 0 ? b.cuotaMes / totalCuotas : 0,
                      color: AppTheme.primary,
                      semantica: b.nombre,
                    ),
                    const SizedBox(height: 4),
                    _Texto(
                      '${porcentaje(b.cuotaMes, totalCuotas)}% de tus cuotas · cupo usado ${b.cupoUsadoPct.round()}%',
                    ),
                  ],
                ),
              ),
        ],
      ),

      // 8. Intereses que pagas
      _Modulo(
        titulo: 'Intereses que pagas',
        hijos: [
          Text(formatCOP(d.interesMes), style: AppTheme.monoStyle(color: AppTheme.negColor, fontSize: 24, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          _Texto(
            'Estimados este mes según tu tabla de cuotas · unos ${formatCOP(d.interesMes * 12)} al año si no abonas',
          ),
        ],
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final s in secciones) ...[s, const SizedBox(height: AppTheme.espacioMd)],
      ],
    );
  }

  /// Mes actual como 'yyyy-MM' (la base de todas las etiquetas).
  String mesActualYm() => mesActual();

  LineChartBarData _linea(List<double> vals, Color color, {bool dashed = false}) => LineChartBarData(
        spots: [for (var i = 0; i < vals.length; i++) FlSpot(i.toDouble(), vals[i])],
        isCurved: true,
        color: color,
        barWidth: 3,
        dotData: const FlDotData(show: false),
        dashArray: dashed ? [6, 4] : null,
      );

  Color _colorNivel(String n) => n == 'pos' ? AppTheme.posColor : n == 'warn' ? AppTheme.warnColor : AppTheme.negColor;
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

/// Donut con leyenda (`donutBlock()` del tablero).
class _Donut extends StatelessWidget {
  final List<(String, double, Color)> items;
  final String centro;
  final String etiquetaCentro;
  const _Donut({required this.items, required this.centro, required this.etiquetaCentro});

  @override
  Widget build(BuildContext context) {
    final total = items.fold<double>(0, (a, i) => a + i.$2);
    return Row(
      children: [
        SizedBox(
          width: 120,
          height: 120,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(PieChartData(
                sectionsSpace: 2,
                centerSpaceRadius: 40,
                startDegreeOffset: -90,
                sections: [
                  for (final it in items)
                    PieChartSectionData(color: it.$3, value: it.$2, radius: 14, showTitle: false),
                ],
              )),
              Column(mainAxisSize: MainAxisSize.min, children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(centro, style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
                Text(etiquetaCentro, style: AppTheme.etiqueta),
              ]),
            ],
          ),
        ),
        const SizedBox(width: AppTheme.espacioLg),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final it in items)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(width: 10, height: 10, decoration: BoxDecoration(color: it.$3, borderRadius: BorderRadius.circular(3))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(it.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.cuerpoSecundario)),
                      Text('${porcentaje(it.$2, total)}%', style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Tarjeta de estadística (`.card.stat` del tablero).
class _Tarjeta extends StatelessWidget {
  final String titulo;
  final String cifra;
  final String detalle;
  final Color color;
  const _Tarjeta({required this.titulo, required this.cifra, required this.detalle, required this.color});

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
            Text(detalle, style: AppTheme.cuerpoSecundario),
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
