import 'package:flutter/material.dart';
import 'balance_mes.dart';

/// Modelo que representa el puntaje de salud financiera global
/// y los sub-scores que lo componen.
class HealthScore {
  final int score;           // 0–100 global
  final int equilibrioScore; // Ingresos vs egresos
  final int deudaScore;      // Nivel de deuda
  final int liquidezScore;   // Cobertura real en cuentas (o equilibrio si no hay BalanceMes)
  final int ahorroScore;     // Nivel de ahorro
  final bool conLiquidezCuentas;

  const HealthScore({
    required this.score,
    required this.equilibrioScore,
    required this.deudaScore,
    required this.liquidezScore,
    required this.ahorroScore,
    this.conLiquidezCuentas = false,
  });

  /// Lo que se muestra en «Salud financiera». Cuando existe [BalanceMes] se expone
  /// «Liquidez en cuentas» como cuarto factor independiente; sin cuentas, equilibrio
  /// y liquidez coinciden y van en una sola barra.
  List<(String, int)> get factores => [
        ('Cuotas frente a ingresos', deudaScore),
        ('Lo que te queda del mes', equilibrioScore),
        if (conLiquidezCuentas) ('Liquidez en cuentas', liquidezScore),
        ('Ahorro frente a deuda', ahorroScore),
      ];

  /// Etiqueta descriptiva basada en el score global.
  String get label {
    if (score >= 80) return 'EXCELENTE';
    if (score >= 60) return 'BIEN';
    if (score >= 40) return 'CUIDADO';
    return 'ALERTA';
  }

  /// El factor con menor puntaje (el más débil).
  String get weakestFactor {
    final factors = {
      'Equilibrio': equilibrioScore,
      'Deuda': deudaScore,
      if (conLiquidezCuentas) 'Liquidez': liquidezScore,
      'Ahorro': ahorroScore,
    };
    return factors.entries.reduce((a, b) => a.value < b.value ? a : b).key;
  }

  /// Color según rango del score.
  static Color scoreColor(int score) {
    if (score >= 80) return const Color(0xFF00916C); // Verde
    if (score >= 60) return const Color(0xFFE8A100); // Ámbar
    if (score >= 40) return const Color(0xFFF0325C); // Rojo
    return const Color(0xFFC2184A);                  // Rojo crítico
  }

  /// Color del sub-score individual.
  static Color subScoreColor(int score) => scoreColor(score);
}

/// Calcula el [HealthScore] a partir del mapa retornado por [dashboardProvider].
HealthScore calculateHealthScore(Map<String, dynamic> data) {
  final cap = data['capacidad_crediticia'] as Map<String, dynamic>;
  final totales = data['totales'] as Map<String, dynamic>;

  // Con la nómina que falta por llegar: si no, el puntaje era 0 hasta el primer pago.
  final double ingresos      = ((cap['ingresos_previstos'] ?? cap['ingresos_mes']) as num?)?.toDouble() ?? 0.0;
  final double gastosFijos   = (cap['total_gastos_fijos'] as num?)?.toDouble() ?? 0.0;
  final double cuotasTarj    = (cap['cuotas_tarjetas_mes'] as num?)?.toDouble() ?? 0.0;
  final double pctDeuda      = (cap['porcentaje_endeudamiento'] as num?)?.toDouble() ?? 0.0;
  final double totalAhorros  = (totales['total_ahorros'] as num?)?.toDouble() ?? 0.0;
  final double deudaTarjetas = (totales['deuda_tarjetas'] as num?)?.toDouble() ?? 0.0;

  if (ingresos <= 0) {
    return const HealthScore(
      score: 0,
      equilibrioScore: 0,
      deudaScore: 0,
      liquidezScore: 0,
      ahorroScore: 0,
    );
  }

  final double suscripcionesMes = (cap['total_suscripciones'] as num?)?.toDouble() ?? 0.0;
  final double totalEgresos = gastosFijos + cuotasTarj + suscripcionesMes;

  // Sub-scores (0–100)
  final int equilibrioScore = (((ingresos - totalEgresos) / ingresos) * 100)
      .clamp(0.0, 100.0)
      .round();

  final int deudaScore = (100.0 - pctDeuda)
      .clamp(0.0, 100.0)
      .round();

  final double ahorroBase = totalAhorros + deudaTarjetas + 1;
  final int ahorroScore = ((totalAhorros / ahorroBase) * 100)
      .clamp(0.0, 100.0)
      .round();

  final Object? rawBalance = data['balance'];
  final BalanceMes? balance = rawBalance is BalanceMes ? rawBalance : null;

  if (balance != null) {
    // Cobertura real de efectivo en cuentas frente a los egresos del mes.
    final int liquidezScore = totalEgresos <= 0
        ? (balance.disponible >= 0 ? 100 : 0)
        : ((balance.disponible / totalEgresos) * 100)
            .clamp(0.0, 100.0)
            .round();

    // 4 factores independientes: deuda(35%) + equilibrio(25%) + liquidez(20%) + ahorro(20%)
    final int globalScore = (
      deudaScore      * 0.35 +
      equilibrioScore * 0.25 +
      liquidezScore   * 0.20 +
      ahorroScore     * 0.20
    ).round();

    return HealthScore(
      score: globalScore,
      equilibrioScore: equilibrioScore,
      deudaScore: deudaScore,
      liquidezScore: liquidezScore,
      ahorroScore: ahorroScore,
      conLiquidezCuentas: true,
    );
  }

  // Sin BalanceMes se evitan pesos duplicados sobre equilibrio:
  // deuda(40%) + equilibrio(35%) + ahorro(25%).
  final int globalScore = (
    deudaScore      * 0.40 +
    equilibrioScore * 0.35 +
    ahorroScore     * 0.25
  ).round();

  return HealthScore(
    score: globalScore,
    equilibrioScore: equilibrioScore,
    deudaScore: deudaScore,
    liquidezScore: equilibrioScore,
    ahorroScore: ahorroScore,
  );
}
