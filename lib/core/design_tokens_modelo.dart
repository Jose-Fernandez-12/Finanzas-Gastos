import 'package:flutter/painting.dart';

/// MODELO de los tokens de diseño. Los datos viven en `design_tokens_datos.dart` y
/// el motor que los usa es `AppTheme`.

/// Una paleta: colores resueltos para modo claro y modo oscuro.
/// Las claves son los nombres de las variables CSS del tablero SIN el `--`
/// (ej. 'bg', 'surface', 'surface-2', 'border', 'text', 'text-2', 'muted',
/// 'accent', 'accent-hover', 'on-accent', 'accent-soft', 'accent-text',
/// 'pos', 'neg', 'warn', 'pos-soft', 'neg-soft', 'warn-soft', 'pos-strong',
/// 'neg-strong', 'warn-strong', 'hero-bg', 'hero-fg', 'hero-muted', 'hero-num',
/// 'hero-track', 'seg-1'..'seg-3', 'ring', 'nav-bg', 'toast-bg', 'toast-fg',
/// 'focus', 'ch-1'..'ch-6', 'ch-bar', 'ch-hi', 'grid').
class PaletaTokens {
  final String id; // '7', '9'..'27'
  final String nombre; // 'Bermellón', 'Aurora', ...
  /// Colores del modo claro (`[data-pal="N"]` aplicado).
  final Map<String, Color> claro;
  /// Colores del modo oscuro (las variables `--p-d-*` renombradas SIN el prefijo
  /// `p-d-`: 'bg', 'surface', 'surface-2', 'text', 'accent', 'pos', 'neg', ...).
  final Map<String, Color> oscuro;
  /// Fondos y tintas fijos de la paleta: 'p-bg-flat', 'p-bg-paper',
  /// 'p-bg-grouped', 'p-shade', 'p-ink', 'p-ink-fg', 'p-ink-muted', 'p-ink-num',
  /// 'p-ink-track'.
  final Map<String, Color> pasos;
  const PaletaTokens({
    required this.id,
    required this.nombre,
    required this.claro,
    required this.oscuro,
    required this.pasos,
  });
}

/// La FORMA de la app: tipografía, radios y elevación.
class SistemaTokens {
  /// Familias tipográficas, declaradas en pubspec.yaml.
  final String fontDisplay, fontBody, fontNum;
  final int displayWeight, h2Weight, numWeight, labelWeight; // 400..800
  final double displayTrack, numTrack, labelTrack; // em (ej. -0.022)
  /// Radios en px: lg, md, sm, btn, sheet, cc (tarjeta de crédito).
  final double rLg, rMd, rSm, rBtn, rSheet, rCc;
  /// Desplazamiento vertical del botón central (negativo = sube).
  final double fabLift;
  /// Grosor del borde de tarjeta en px.
  final double bordeTarjeta;
  /// Tokens que en modo claro toman el valor de otro token de la paleta.
  final Map<String, String> aliasClaro;

  const SistemaTokens({
    required this.fontDisplay,
    required this.fontBody,
    required this.fontNum,
    required this.displayWeight,
    required this.h2Weight,
    required this.numWeight,
    required this.labelWeight,
    required this.displayTrack,
    required this.numTrack,
    required this.labelTrack,
    required this.rLg,
    required this.rMd,
    required this.rSm,
    required this.rBtn,
    required this.rSheet,
    required this.rCc,
    required this.fabLift,
    required this.bordeTarjeta,
    required this.aliasClaro,
  });
}
