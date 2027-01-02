/// Regla única de «qué pertenece a un mes».
///
/// Un gasto o ingreso marcado como fijo se repite cada mes **desde** su mes de
/// inicio (`mes_referencia`). Antes se contaba en todos los meses, también en
/// los anteriores a que existiera: un mes sin datos salía en negativo.
///
/// Cada condición lleva dos parámetros `?`, los dos con el mismo mes 'yyyy-MM'.
class ReglasMes {
  ReglasMes._();

  /// Gastos del mes. [a] es el alias de la tabla con punto ('g.').
  static String gastos([String a = '']) =>
      "(${a}activo = 1 AND ${a}nombre NOT LIKE 'Cuota TC:%' AND ${gastosFijosOMes(a)})";

  /// Solo la parte del mes, sin filtrar activos ni cuotas.
  static String gastosFijosOMes([String a = '']) =>
      "(${a}mes_referencia = ? OR (${a}es_fijo = 1 AND COALESCE(${a}mes_referencia, '') <= ?))";

  /// Compra con tarjeta detectada por un aviso: el dinero sale al pagar la tarjeta.
  static String conTarjeta([String a = '']) => "(COALESCE(${a}notas, '') LIKE 'Auto-detectado · TC %')";

  /// Ingresos del mes; si falta `mes_referencia` se toma de la fecha.
  static String ingresos([String a = '']) {
    final mes = "COALESCE(NULLIF(${a}mes_referencia, ''), substr(${a}fecha, 1, 7))";
    return "($mes = ? OR (${a}es_fijo = 1 AND $mes <= ?))";
  }
}

/// Un gasto extraordinario (matrícula, viaje, arreglo grande) distorsiona el mes:
/// se cuenta en los totales, pero se muestra aparte del gasto habitual.
///
/// [marca] es lo que eligió el usuario (1 sí, 0 no) y manda siempre. Sin marca
/// (null) se detecta solo: gasto puntual que pesa 25 % o más de los gastos del
/// mes, con al menos 5 gastos para que la comparación tenga sentido.
bool esGastoExtraordinario({
  required int? marca,
  required bool esFijo,
  required double monto,
  required double totalMes,
  required int cantidadMes,
}) {
  if (marca != null) return marca == 1;
  if (esFijo || cantidadMes < 5 || totalMes <= 0) return false;
  return monto / totalMes >= 0.25;
}

/// Un ingreso extraordinario (prima, bonificación, venta puntual) distorsiona
/// la nómina habitual: se cuenta en totales reales, pero puede separarse en
/// proyecciones y flujo de caja.
///
/// [marca] es lo que eligió el usuario (1 sí, 0 no) y manda siempre. Sin marca
/// (null) se detecta solo: ingreso puntual que pesa 25 % o más del total del
/// mes, con al menos 5 ingresos.
bool esIngresoExtraordinario({
  required int? marca,
  required bool esFijo,
  required double monto,
  required double totalMes,
  required int cantidadMes,
}) {
  if (marca != null) return marca == 1;
  if (esFijo || cantidadMes < 5 || totalMes <= 0) return false;
  return monto / totalMes >= 0.25;
}

/// Gastos del mes con la columna `extra` (bool) añadida, y sus totales.
class GastosClasificados {
  final List<Map<String, dynamic>> filas;
  const GastosClasificados(this.filas);

  factory GastosClasificados.desde(List<Map<String, dynamic>> gastos) {
    final total = gastos.fold<double>(0, (a, g) => a + _monto(g));
    return GastosClasificados([
      for (final g in gastos)
        {
          ...g,
          'extra': esGastoExtraordinario(
            marca: g['extraordinario'] as int?,
            esFijo: g['es_fijo'] == 1,
            monto: _monto(g),
            totalMes: total,
            cantidadMes: gastos.length,
          ),
        },
    ]);
  }

  static double _monto(Map<String, dynamic> g) => (g['monto'] as num?)?.toDouble() ?? 0;

  List<Map<String, dynamic>> get extraordinarios => [for (final g in filas) if (g['extra'] == true) g];
  List<Map<String, dynamic>> get habituales => [for (final g in filas) if (g['extra'] != true) g];

  double get totalExtraordinario => extraordinarios.fold(0, (a, g) => a + _monto(g));
  double get totalHabitual => habituales.fold(0, (a, g) => a + _monto(g));
  double get total => totalExtraordinario + totalHabitual;
}
