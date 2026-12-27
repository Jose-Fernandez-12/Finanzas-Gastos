import 'package:flutter/material.dart';

import 'theme.dart';

/// Nivel de riesgo por endeudamiento (cuotas de deuda del mes / ingresos del mes).
///
/// Única fuente de verdad para los umbrales y los colores: antes cada pantalla
/// calculaba su propio nivel con umbrales y textos distintos ('MEDIO',
/// 'MODERADO', 'Medio'...), y el color caía a verde para el riesgo medio.
enum NivelRiesgo {
  bajo('BAJO', 'Bajo'),
  medio('MEDIO', 'Medio'),
  alto('ALTO', 'Alto');

  const NivelRiesgo(this.codigo, this.label);

  /// Código que se guarda en los mapas de datos (`'nivel_riesgo'`).
  final String codigo;

  /// Texto para mostrar al usuario.
  final String label;

  /// Color del nivel según la paleta y el modo activos.
  Color get color => switch (this) {
        NivelRiesgo.bajo => AppTheme.riesgoBajo,
        NivelRiesgo.medio => AppTheme.riesgoModerado,
        NivelRiesgo.alto => AppTheme.riesgoAlto,
      };

  /// Por encima de este % de endeudamiento el riesgo es medio.
  static const double umbralMedio = 30;

  /// Por encima de este % de endeudamiento el riesgo es alto.
  static const double umbralAlto = 40;

  static NivelRiesgo desdePorcentaje(double pctEndeudamiento) {
    if (pctEndeudamiento > umbralAlto) return NivelRiesgo.alto;
    if (pctEndeudamiento > umbralMedio) return NivelRiesgo.medio;
    return NivelRiesgo.bajo;
  }

  /// Interpreta cualquier texto histórico ('MEDIO', 'Moderado', 'CRITICO'...).
  static NivelRiesgo parse(String? valor) {
    switch ((valor ?? '').trim().toUpperCase()) {
      case 'MEDIO':
      case 'MODERADO':
        return NivelRiesgo.medio;
      case 'ALTO':
      case 'CRITICO':
        return NivelRiesgo.alto;
      default:
        return NivelRiesgo.bajo;
    }
  }
}
