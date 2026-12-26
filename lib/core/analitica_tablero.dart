import 'dart:math' as math;

/// Cálculos de Analíticas del tablero Open Design (funciones `T()`, `projection()`,
/// `factors()`, `catParts()`…), portados a Dart. Son puros: reciben datos y devuelven
/// resultados; no leen la base de datos (eso lo hace `analytics_tablero_provider.dart`).

/// Resumen de un mes: ingresos, gastos, cuotas de tarjeta y abonos.
class ResumenMes {
  final String mes; // 'yyyy-MM'
  final double ingresos;
  final double gastos;
  final double cuotas;
  final double abonos;

  const ResumenMes({
    required this.mes,
    required this.ingresos,
    required this.gastos,
    required this.cuotas,
    this.abonos = 0,
  });

  /// Liquidez: lo que queda después de gastos, cuotas y abonos (`T().liq`).
  double get liquidez => ingresos - gastos - cuotas - abonos;

  /// Endeudamiento en % sobre ingresos (`T().endeud`).
  double get endeudamiento => ingresos > 0 ? (gastos + cuotas) / ingresos * 100 : 0;
}

/// Puntuación de salud financiera 0..100 (fórmula del tablero).
int puntuacionSalud({required double endeudamiento, required bool mora, required double liquidez}) {
  final v = 100 - endeudamiento * 0.55 - (mora ? 6 : 0) - (liquidez < 0 ? 15 : 0);
  return math.max(0, math.min(100, v.round()));
}

/// Etiqueta de la puntuación (`salud()` del tablero).
String etiquetaSalud(int s) => s >= 80 ? 'Excelente' : s >= 60 ? 'Buena' : s >= 40 ? 'Regular' : 'Débil';

/// Factor de la sección «Salud financiera» (`factors()` del tablero).
class FactorSalud {
  final String nombre;
  final String valor;
  final double puntaje; // 0..100 para la barra
  final String nivel; // 'pos' | 'warn' | 'neg'
  const FactorSalud(this.nombre, this.valor, this.puntaje, this.nivel);
}

/// Factores de salud: endeudamiento, tasa de ahorro, cartera en mora y cupo usado.
List<FactorSalud> factoresSalud({
  required double ingresos,
  required double endeudamiento,
  required double liquidez,
  required bool mora,
  required double deudaTarjetas,
  required double cupoTotal,
}) {
  final ahorro = ingresos > 0 ? liquidez / ingresos * 100 : 0.0;
  final uso = cupoTotal > 0 ? (deudaTarjetas / cupoTotal * 100).round() : 0;
  final nivelEnd = endeudamiento < 40 ? 'pos' : endeudamiento <= 60 ? 'warn' : 'neg';
  return [
    FactorSalud('Endeudamiento', '${endeudamiento.round()}%', math.max(0, 100 - endeudamiento), nivelEnd),
    FactorSalud(
      'Tasa de ahorro',
      '${ahorro.round()}%',
      math.min(100, math.max(0, ahorro * 2.5)),
      ahorro >= 20 ? 'pos' : ahorro >= 10 ? 'warn' : 'neg',
    ),
    FactorSalud('Cartera en mora', mora ? 'Sí' : 'No', mora ? 30 : 100, mora ? 'warn' : 'pos'),
    FactorSalud(
      'Cupo usado',
      '$uso%',
      (100 - uso).toDouble(),
      uso < 30 ? 'pos' : uso <= 50 ? 'warn' : 'neg',
    ),
  ];
}

/// Días de un mes de 30 que se van en gastos, cuotas y los que quedan libres (`dias` del tablero).
class DiasTrabajo {
  final double gastos;
  final double cuotas;
  final double libres;
  final double ingresoDiario;
  const DiasTrabajo(this.gastos, this.cuotas, this.libres, this.ingresoDiario);
}

DiasTrabajo diasTrabajo({required double ingresos, required double gastos, required double cuotas, required double abonos}) {
  final diario = ingresos / 30;
  if (diario <= 0) return const DiasTrabajo(0, 0, 0, 0);
  final dg = gastos / diario;
  final dc = (cuotas + abonos) / diario;
  final dl = math.max(0.0, 30 - dg - dc);
  return DiasTrabajo(dg, dc, dl, diario);
}

/// Saldo y cuota mensual de una compra a cuotas (solo si aún debe capital).
class CompraAbierta {
  final double saldo;
  final double cuota;
  const CompraAbierta({required this.saldo, required this.cuota});
}

/// Serie de deuda total por mes (`projection()` del tablero): sin abono y con abono.
class ProyeccionDeuda {
  final List<double> base;
  final List<double> conAbono;
  final double abonoMensual;
  const ProyeccionDeuda(this.base, this.conAbono, this.abonoMensual);

  /// Meses hasta cero sin abono (índice del último punto).
  int get mesesSinAbono => base.length - 1;
  int get mesesConAbono => conAbono.length - 1;
}

/// Simula la deuda mes a mes pagando cada cuota y, con `abono`, la deuda más grande primero.
ProyeccionDeuda proyectarDeuda(List<CompraAbierta> compras, {required double liquidez, required double extraPct}) {
  final extra = math.max(0.0, liquidez) * extraPct / 100;
  List<double> run(double ex) {
    final cs = [for (final c in compras) if (c.saldo > 0) [c.saldo, c.cuota]];
    final pts = <double>[cs.fold(0.0, (a, c) => a + c[0])];
    var m = 0;
    while (pts.last > 0 && m < 72) {
      var e = ex;
      for (final c in cs) {
        c[0] -= math.min(c[1], c[0]);
      }
      cs.sort((a, b) => b[0].compareTo(a[0]));
      for (final c in cs) {
        final p = math.min(e, c[0]);
        c[0] -= p;
        e -= p;
      }
      pts.add(math.max(0, cs.fold(0.0, (a, c) => a + c[0])));
      m++;
    }
    return pts;
  }

  return ProyeccionDeuda(run(0), run(extra), extra);
}

/// Categoría de gasto con su total (`catParts()` del tablero).
class CategoriaGasto {
  final String nombre;
  final double valor;
  const CategoriaGasto(this.nombre, this.valor);
}

/// Carga de una tarjeta: cuota mensual y uso del cupo (sección «Carga por banco»).
class CargaBanco {
  final String nombre;
  final double cuotaMes;
  final double cupoUsadoPct;
  const CargaBanco(this.nombre, this.cuotaMes, this.cupoUsadoPct);
}

/// Porcentaje entero de `parte` sobre `total` (0 si el total es 0).
int porcentaje(double parte, double total) => total > 0 ? (parte / total * 100).round() : 0;
