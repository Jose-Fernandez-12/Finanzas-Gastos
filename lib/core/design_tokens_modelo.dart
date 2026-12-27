import 'package:flutter/painting.dart';

/// MODELO de tokens del tablero de Open Design (contrato entre agentes).
/// Los DATOS viven en `design_tokens_datos.dart` (los extrae Antigravity del HTML).
/// El MOTOR que los usa (AppTheme, selector, persistencia) lo hace Claude B.

/// Una paleta: colores resueltos para modo claro y modo oscuro.
/// Las claves son los nombres de las variables CSS del tablero SIN el `--`
/// (ej. 'bg', 'surface', 'surface-2', 'border', 'text', 'text-2', 'muted',
/// 'accent', 'accent-hover', 'on-accent', 'accent-soft', 'accent-text',
/// 'pos', 'neg', 'warn', 'pos-soft', 'neg-soft', 'warn-soft', 'pos-strong',
/// 'neg-strong', 'warn-strong', 'hero-bg', 'hero-fg', 'hero-muted', 'hero-num',
/// 'hero-track', 'seg-1'..'seg-3', 'ring', 'nav-bg', 'toast-bg', 'toast-fg',
/// 'focus', 'ch-1'..'ch-6', 'ch-bar', 'ch-hi', 'grid').
class PaletaTokens {
  final String id; // '7', '9'..'18'
  final String nombre; // 'Bermellón', 'Aurora', ...
  /// Colores del modo claro (`[data-pal="N"]` aplicado).
  final Map<String, Color> claro;
  /// Colores del modo oscuro (las variables `--p-d-*` renombradas SIN el prefijo
  /// `p-d-`: 'bg', 'surface', 'surface-2', 'text', 'accent', 'pos', 'neg', ...).
  final Map<String, Color> oscuro;
  /// Pasos de fondo que cada sistema elige: 'p-bg-flat', 'p-bg-paper',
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

enum FondoPaso { flat, paper, grouped }

/// Forma de la barra inferior según el `.tabbar` del tablero (por sistema).
class NavEstilo {
  /// `true` = cápsula flotante con margen (I, L, N); `false` = barra a todo el ancho.
  final bool pildora;
  /// Radio de la cápsula (999 = píldora; L usa 26).
  final double radioPildora;
  /// Grosor del borde (superior en la barra, contorno en la cápsula).
  final double borde;
  /// Borde en tinta fuerte (K, O) en vez de borde suave.
  final bool bordeFuerte;
  /// Fondo tinta (N): la barra usa el color del héroe.
  final bool fondoTinta;
  /// Superficie translúcida (L).
  final bool translucido;
  /// Borde discontinuo en el tablero (O). Flutter no lo dibuja; se pinta sólido.
  final bool discontinuo;
  const NavEstilo({
    this.pildora = false,
    this.radioPildora = 999,
    this.borde = 1,
    this.bordeFuerte = false,
    this.fondoTinta = false,
    this.translucido = false,
    this.discontinuo = false,
  });

  /// Barra por defecto (borde superior de 1 px).
  static const NavEstilo barra = NavEstilo();
}

/// Variantes de `.tabbar` que define el tablero. Los sistemas que no aparecen usan [NavEstilo.barra].
const Map<String, NavEstilo> navPorSistema = {
  'e': NavEstilo(borde: 2),
  'i': NavEstilo(pildora: true, borde: 1.5, bordeFuerte: true),
  'k': NavEstilo(borde: 2, bordeFuerte: true),
  'l': NavEstilo(pildora: true, radioPildora: 26, translucido: true),
  'n': NavEstilo(pildora: true, fondoTinta: true),
  'o': NavEstilo(borde: 2, bordeFuerte: true, discontinuo: true),
  'q': NavEstilo(borde: 1.5),
};

/// Forma de la tarjeta (`.card` del tablero) cuando se sale de la regla general.
class TarjetaEstilo {
  /// Sin fondo (M editorial): la tarjeta es solo texto sobre el canvas.
  final bool transparente;
  /// Sin borde completo; solo una línea superior en tinta fuerte (M).
  final bool soloBordeSuperior;
  /// Esquinas rectas (M).
  final bool radioCero;
  const TarjetaEstilo({this.transparente = false, this.soloBordeSuperior = false, this.radioCero = false});

  static const TarjetaEstilo regular = TarjetaEstilo();
}

/// Variantes de `.card` por sistema del tablero. El resto usa [TarjetaEstilo.regular].
const Map<String, TarjetaEstilo> tarjetaPorSistema = {
  'm': TarjetaEstilo(transparente: true, soloBordeSuperior: true, radioCero: true),
};

/// Un sistema de diseño (la FORMA: tipografía, radios, sombras, héroe...).
class SistemaTokens {
  final String id; // 'actual','a','b',...
  final String nombre; // 'G · iOS'
  /// Familias tipográficas como en el CSS ('system' = fuente del sistema).
  /// Las de Google Fonts usan el nombre exacto (ej. 'Fraunces', 'Inter').
  final String fontDisplay, fontBody, fontNum;
  final int displayWeight, h2Weight, numWeight; // 400..800
  final double displayTrack, numTrack; // em (ej. -0.022)
  final bool labelMayusculas;
  final double labelTrack; // em
  final int labelWeight;
  /// Radios en px: lg, md, sm, btn, sheet, cc (tarjeta de crédito).
  final double rLg, rMd, rSm, rBtn, rSheet, rCc;
  /// Radio del botón central (FAB); `null` = círculo.
  final double? fabRadius;
  final double fabLift;
  /// Sombra de tarjeta: 0 = ninguna; 1 = suave; 2 = dura/desplazada (brutalista).
  final int sombraTarjeta;
  /// Borde de tarjetas en px (0 = sin borde; brutalista = 2).
  final double bordeTarjeta;
  /// `true` si el héroe es la superficie blanca (G, iOS) y no un bloque de color.
  final bool heroBlanco;
  /// Qué paso de fondo usa como `--bg`.
  final FondoPaso fondo;
  /// `true` si el sistema fuerza el modo oscuro (B Banca nocturna, Q OLED, J Terminal).
  final bool siempreOscuro;
  /// Cualquier otra variable CSS del bloque `[data-ds="x"]` que el motor pueda necesitar,
  /// tal cual (clave sin `--`, valor como texto). Para no perder información.
  final Map<String, String> extra;
  /// Como [extra], pero solo en modo claro y con prioridad sobre él.
  final Map<String, String> extraClaro;

  /// Forma de la barra inferior de este sistema.
  NavEstilo get nav => navPorSistema[id] ?? NavEstilo.barra;

  /// Forma de la tarjeta de este sistema.
  TarjetaEstilo get tarjeta => tarjetaPorSistema[id] ?? TarjetaEstilo.regular;

  const SistemaTokens({
    required this.id,
    required this.nombre,
    required this.fontDisplay,
    required this.fontBody,
    required this.fontNum,
    required this.displayWeight,
    required this.h2Weight,
    required this.numWeight,
    required this.displayTrack,
    required this.numTrack,
    required this.labelMayusculas,
    required this.labelTrack,
    required this.labelWeight,
    required this.rLg,
    required this.rMd,
    required this.rSm,
    required this.rBtn,
    required this.rSheet,
    required this.rCc,
    required this.fabRadius,
    required this.fabLift,
    required this.sombraTarjeta,
    required this.bordeTarjeta,
    required this.heroBlanco,
    required this.fondo,
    required this.siempreOscuro,
    this.extra = const {},
    this.extraClaro = const {},
  });
}
