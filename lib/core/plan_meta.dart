import 'dart:math' as math;

/// Cuentas de una meta de ahorro según la frecuencia con que se aporta.
///
/// Antes se dividía la meta por la cuota y el resultado se llamaba «meses»
/// aunque la cuota fuera quincenal: 1.200.000 a 200.000 por quincena salía como
/// 6 meses, cuando son 3, y pedía casi el doble de lo necesario.
class PlanMeta {
  PlanMeta._();

  static double periodosPorMes(String frecuencia) => switch (frecuencia) {
        'Quincenal' => 2,
        'Semanal' => 52 / 12,
        _ => 1,
      };

  /// «cada quincena», «cada mes», «cada semana».
  static String cada(String frecuencia) => switch (frecuencia) {
        'Quincenal' => 'cada quincena',
        'Semanal' => 'cada semana',
        _ => 'cada mes',
      };

  /// Aportes que caben entre [hoy] y [fechaMeta]. Quincenal: días 15 y último de
  /// cada mes; mensual: el último día; semanal: cada 7 días.
  static int aportesHasta(DateTime fechaMeta, String frecuencia, DateTime hoy) {
    final h = DateTime(hoy.year, hoy.month, hoy.day);
    final f = DateTime(fechaMeta.year, fechaMeta.month, fechaMeta.day);
    if (!f.isAfter(h)) return 0;
    if (frecuencia == 'Semanal') return (f.difference(h).inHours / 24).round() ~/ 7;
    var n = 0;
    for (var m = DateTime(h.year, h.month); !m.isAfter(f); m = DateTime(m.year, m.month + 1)) {
      final dias = [if (frecuencia == 'Quincenal') DateTime(m.year, m.month, 15), DateTime(m.year, m.month + 1, 0)];
      n += dias.where((d) => !d.isBefore(h) && !d.isAfter(f)).length;
    }
    return n;
  }

  /// Aporte necesario por periodo, redondeado hacia arriba al millar.
  /// Si ya no cabe ningún aporte, es todo lo que falta.
  static double cuotaNecesaria({
    required double faltan,
    required DateTime fechaMeta,
    required String frecuencia,
    required DateTime hoy,
  }) {
    if (faltan <= 0) return 0;
    return redondear(faltan / math.max(1, aportesHasta(fechaMeta, frecuencia, hoy)));
  }

  static double redondear(double v) => (v / 1000).ceil() * 1000;

  /// Meses (hacia arriba) para reunir [faltan] aportando [cuota] cada periodo.
  static int meses({required double faltan, required double cuota, required String frecuencia}) =>
      cuota <= 0 || faltan <= 0 ? 0 : ((faltan / cuota).ceil() / periodosPorMes(frecuencia)).ceil();
}
