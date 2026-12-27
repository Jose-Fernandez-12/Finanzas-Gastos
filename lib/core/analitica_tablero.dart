import 'dart:math' as math;

/// Cálculos de Analíticas. Son puros: reciben datos y devuelven resultados; no
/// leen la base de datos (eso lo hace `analytics_tablero_provider.dart`).

/// Resumen de un mes, con las mismas cifras que Inicio (`ResumenMensual.capacidad`).
class ResumenMes {
  final String mes; // 'yyyy-MM'
  final double ingresos;

  /// Todos los gastos del mes menos las cuotas (incluye los extraordinarios).
  final double gastos;
  final double extraordinarios;
  final double cuotas;

  const ResumenMes({
    required this.mes,
    required this.ingresos,
    required this.gastos,
    required this.cuotas,
    this.extraordinarios = 0,
  });

  double get habituales => gastos - extraordinarios;

  /// Lo que queda después de gastos y cuotas.
  double get liquidez => ingresos - gastos - cuotas;

  bool get tieneDatos => ingresos > 0 || gastos > 0 || cuotas > 0;
}

/// Quita los meses anteriores al primero con datos: antes de empezar a usar la
/// app no hubo «0 de gasto», simplemente no se sabe.
List<ResumenMes> desdePrimerDato(List<ResumenMes> meses) {
  final i = meses.indexWhere((m) => m.tieneDatos);
  return i < 0 ? const [] : meses.sublist(i);
}

/// Días de un mes de 30 que se van en gastos, cuotas y los que quedan libres.
class DiasTrabajo {
  final double gastos;
  final double cuotas;
  final double libres;
  final double ingresoDiario;
  const DiasTrabajo(this.gastos, this.cuotas, this.libres, this.ingresoDiario);
}

DiasTrabajo diasTrabajo({required double ingresos, required double gastos, required double cuotas}) {
  final diario = ingresos / 30;
  if (diario <= 0) return const DiasTrabajo(0, 0, 0, 0);
  final dg = gastos / diario;
  final dc = cuotas / diario;
  return DiasTrabajo(dg, dc, math.max(0.0, 30 - dg - dc), diario);
}

/// Deuda de tarjeta al cierre de cada mes: sin abono y con abono. El índice 0
/// es el cierre del mes actual, el 1 el del siguiente…
class ProyeccionDeuda {
  final List<double> base;
  final List<double> conAbono;
  final double abonoMensual;
  const ProyeccionDeuda(this.base, this.conAbono, this.abonoMensual);

  /// Meses desde el actual hasta quedar en cero.
  int get mesesSinAbono => base.length - 1;
  int get mesesConAbono => conAbono.length - 1;
}

/// Proyecta la deuda con el calendario real de cuotas.
///
/// [capitalPorMes] es el capital pendiente por mes de vencimiento ('yyyy-MM').
/// Antes se estimaba restando cada mes la próxima cuota de cada compra (con sus
/// intereses) y otra pantalla lo calculaba distinto: una decía marzo y otra mayo.
/// El abono extra empieza el mes siguiente.
ProyeccionDeuda proyectarDeuda(Map<String, double> capitalPorMes, {required String mesActual, double abono = 0}) {
  final extra = math.max(0.0, abono);
  final y = int.parse(mesActual.substring(0, 4)), m = int.parse(mesActual.substring(5, 7));
  String clave(int k) {
    final d = DateTime(y, m + k);
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  double alCierre(int k) {
    final mes = clave(k);
    final v = capitalPorMes.entries.fold<double>(0, (a, e) => e.key.compareTo(mes) > 0 ? a + e.value : a);
    return v < 0.5 ? 0 : v;
  }

  final base = <double>[], con = <double>[];
  for (var k = 0; k <= 600; k++) {
    base.add(alCierre(k));
    if (con.isEmpty || con.last > 0) con.add(math.max(0, base[k] - extra * k));
    if (base[k] <= 0) break;
  }
  return ProyeccionDeuda(base, con, extra);
}

/// Categoría de gasto con su total.
class CategoriaGasto {
  final String nombre;
  final double valor;
  const CategoriaGasto(this.nombre, this.valor);

  /// Suma gastos (filas con `categoria_nombre` y `monto`) por categoría, de mayor a menor.
  static List<CategoriaGasto> agrupar(List<Map<String, dynamic>> gastos) {
    final suma = <String, double>{};
    for (final g in gastos) {
      final c = '${g['categoria_nombre'] ?? 'Otros'}';
      suma[c] = (suma[c] ?? 0) + ((g['monto'] as num?)?.toDouble() ?? 0);
    }
    return [for (final e in suma.entries) CategoriaGasto(e.key, e.value)]..sort((a, b) => b.valor.compareTo(a.valor));
  }
}

/// Lo que se paga a una tarjeta en el próximo mes con cuotas y el uso del cupo.
class CargaBanco {
  final String nombre;
  final double cuotaMes;
  final double cupoUsadoPct;
  const CargaBanco(this.nombre, this.cuotaMes, this.cupoUsadoPct);
}

/// Porcentaje entero de `parte` sobre `total` (0 si el total es 0).
int porcentaje(double parte, double total) => total > 0 ? (parte / total * 100).round() : 0;
