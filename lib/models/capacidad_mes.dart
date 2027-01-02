import '../core/nivel_riesgo.dart';

/// Resumen tipado de ingresos, egresos y endeudamiento de un mes.
///
/// Reemplaza los `(cap['x'] as num).toDouble()` repetidos en las pantallas.
/// Se construye desde el mapa que devuelve `ResumenMensual.capacidad`.
class CapacidadMes {
  final double ingresos;
  final double gastosFijos;
  final double cuotasTarjetas;
  final double suscripciones;
  final double liquidez;

  /// Parte de los gastos que es extraordinaria (ver `esGastoExtraordinario`).
  final double extraordinarios;

  /// Cuotas de deuda sobre ingresos.
  final double pctEndeudamiento;
  final NivelRiesgo nivelRiesgo;

  /// True si `ingresos` proviene de `ingresos_esperados` (solo meses futuros sin ingresos reales).
  final bool usandoNominaBase;

  /// Suma mensual configurada en `ingresos_esperados` (0 si no hay).
  final double nominaBase;

  /// Quincenas del mes que aún no llegan (0 si no hay nómina configurada).
  final double nominaPendiente;

  /// Lo recibido más lo que falta por llegar: base de los porcentajes.
  double get ingresosPrevistos => ingresos + nominaPendiente;

  /// Parte de los ingresos reales marcada/detectada como extraordinaria.
  final double ingresosExtraordinarios;

  const CapacidadMes({
    required this.ingresos,
    required this.gastosFijos,
    required this.cuotasTarjetas,
    required this.suscripciones,
    required this.liquidez,
    required this.pctEndeudamiento,
    required this.nivelRiesgo,
    this.extraordinarios = 0,
    this.usandoNominaBase = false,
    this.nominaBase = 0,
    this.nominaPendiente = 0,
    this.ingresosExtraordinarios = 0,
  });

  /// Gastos fijos + cuotas de tarjeta del mes + suscripciones (mensualizadas).
  double get egresos => gastosFijos + cuotasTarjetas + suscripciones;

  /// Fracción de los ingresos ya comprometida (0–1).
  double get fraccionGastada => ingresos > 0 ? (egresos / ingresos).clamp(0.0, 1.0) : 0.0;

  factory CapacidadMes.fromMap(Map<String, dynamic> m) {
    double n(String k) => (m[k] as num?)?.toDouble() ?? 0.0;
    return CapacidadMes(
      ingresos: n('ingresos_mes'),
      gastosFijos: n('total_gastos_fijos'),
      cuotasTarjetas: n('cuotas_tarjetas_mes'),
      suscripciones: n('total_suscripciones'),
      liquidez: n('liquidez_disponible'),
      extraordinarios: n('gastos_extraordinarios'),
      pctEndeudamiento: n('porcentaje_endeudamiento'),
      nivelRiesgo: NivelRiesgo.parse(m['nivel_riesgo'] as String?),
      usandoNominaBase: m['usando_nomina_base'] == true,
      nominaBase: n('nomina_base'),
      nominaPendiente: n('nomina_pendiente'),
      ingresosExtraordinarios: n('ingresos_extraordinarios'),
    );
  }
}
