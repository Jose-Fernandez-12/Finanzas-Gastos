import 'package:flutter/painting.dart';

/// REGLAS DE FORMA (overrides CSS) por sistema de diseño del tablero Open Design.
///
/// Fuente de verdad:
/// `index.html`
/// (bloque `<style>` L548–L1154).
///
/// Complementa `design_tokens_datos.dart` con:
/// - Todas las 66 reglas CSS `[data-ds="x"] ...` fuera de los bloques de variables.
/// - Los degradados y tramas de fondo (`.app`, `.views`, `.hero`, `.cc`).
/// - Las sombras exactas (`--shadow-card`, `--cc-shadow`, `--fab-shadow`) y
///   los tokens `color-mix(...)` que `AppTheme._valorCss()` no parseaba (`l`, `q`).
///
/// Los colores se referencian por NOMBRE de clave CSS sin `--` (p. ej.
/// `'p-d-accent'`, `'surface'`, `'text'`, `'p-ink'`, `'p-shade'`, `'accent'`,
/// `'c'` para el color propio de cada tarjeta de crédito), para que respondan
/// dinámicamente a cualquiera de las paletas.

/// Referencia tipada a un color del tablero:
/// - token con opacidad (`var(--X)` o `color-mix(in srgb, var(--X) N%, transparent)`),
/// - mezcla de dos tokens (`color-mix(in srgb, var(--A) P%, var(--B))`),
/// - mezcla de token y color fijo (`color-mix(in srgb, var(--A) P%, #000000)`),
/// - o color literal fijo (`#FFFFFF`, `#0A0B0F`, `rgba(255,255,255,.14)`, `transparent`).
class ColorRef {
  /// Clave de paleta/sistema sin `--` (null si es un color literal puro).
  final String? token;

  /// Opacidad (0.0..1.0) sobre [token], o peso de [token] cuando se mezcla con
  /// [mezclarConToken] / [mezclarConColor].
  final double alpha;

  /// Segundo token en `color-mix(in srgb, var(--token) P%, var(--mezclarConToken))`.
  final String? mezclarConToken;

  /// Color fijo en `color-mix(in srgb, var(--token) P%, #RRGGBB)`.
  final Color? mezclarConColor;

  /// Color fijo cuando [token] es `null`.
  final Color? literal;

  /// `var(--token)` o `color-mix(in srgb, var(--token) alpha%, transparent)`.
  const ColorRef.token(String this.token, {this.alpha = 1.0})
      : mezclarConToken = null,
        mezclarConColor = null,
        literal = null;

  /// `color-mix(in srgb, var(--token) peso%, var(--conToken))`.
  const ColorRef.mixToken({
    required String this.token,
    required double peso,
    required String conToken,
  })  : alpha = peso,
        mezclarConToken = conToken,
        mezclarConColor = null,
        literal = null;

  /// `color-mix(in srgb, var(--token) peso%, conColor)`.
  const ColorRef.mixColor({
    required String this.token,
    required double peso,
    required Color conColor,
  })  : alpha = peso,
        mezclarConToken = null,
        mezclarConColor = conColor,
        literal = null;

  /// Color fijo (`#RRGGBB`, `rgba(...)`, `transparent`).
  const ColorRef.literal(Color this.literal)
      : token = null,
        alpha = 1.0,
        mezclarConToken = null,
        mezclarConColor = null;

  static const ColorRef transparente = ColorRef.literal(Color(0x00000000));
}

/// Capa pintable de fondo (degradado radial, degradado lineal, trama de puntos o cuadrícula).
sealed class CapaFondo {
  const CapaFondo();
}

/// Halo radial: `radial-gradient(circle at cx% cy%, color-mix(..., tokenColor alpha%, transparent), transparent radioParada%)`.
class RadialGradientSpec extends CapaFondo {
  /// Coordenada horizontal del centro (0.0..1.0).
  final double cx;

  /// Coordenada vertical del centro (0.0..1.0).
  final double cy;

  /// Clave de color de la paleta (p. ej. `'p-d-accent'`, `'p-d-ch-2'`).
  final String tokenColor;

  /// Opacidad inicial en el centro (0.0..1.0).
  final double alpha;

  /// Radio hasta transparente (0.0..1.0, p. ej. `0.44` = `44%`).
  final double radioParada;

  const RadialGradientSpec({
    required this.cx,
    required this.cy,
    required this.tokenColor,
    required this.alpha,
    required this.radioParada,
  });
}

/// Degradado lineal: `linear-gradient(anguloGrados, inicio, fin)`.
class LinearGradientSpec extends CapaFondo {
  /// Ángulo CSS en grados (p. ej. `135.0` = top-left → bottom-right).
  final double anguloGrados;

  /// Color de inicio.
  final ColorRef inicio;

  /// Color de fin.
  final ColorRef fin;

  const LinearGradientSpec({
    required this.anguloGrados,
    required this.inicio,
    required this.fin,
  });
}

/// Retícula repetida de puntos: `radial-gradient(color radio, transparent radio); background-size: separacion`.
class PuntosSpec extends CapaFondo {
  final String colorToken;
  final double alpha;

  /// Paso de la rejilla en px (`background-size`).
  final double separacion;

  /// Radio del punto en px.
  final double radio;

  const PuntosSpec({
    required this.colorToken,
    required this.alpha,
    required this.separacion,
    required this.radio,
  });
}

/// Micro-cuadrícula ortogonal repetida: doble `linear-gradient` 0° y 90°.
class CuadriculaSpec extends CapaFondo {
  final String colorToken;
  final double alpha;

  /// Paso de la cuadrícula en px (`background-size`).
  final double separacion;

  /// Grosor de cada línea en px.
  final double grosorLinea;

  const CuadriculaSpec({
    required this.colorToken,
    required this.alpha,
    required this.separacion,
    this.grosorLinea = 1.0,
  });
}

/// Dónde se aplica el fondo especial en el árbol de la app.
enum FondoObjetivo {
  /// Contenedor raíz `.app` (detrás de las vistas y detrás de la barra inferior).
  app,

  /// Área desplazable `.views` (solo detrás del contenido, no detrás de la barra inferior).
  views,
}

/// Fondo compuesto de la app o del área de vistas.
class FondoApp {
  /// Clave de color base (p. ej. `'p-d-bg'`, `'p-bg-paper'`).
  final String baseToken;

  /// Contenedor objetivo (`.app` en `l`, `.views` en `r`).
  final FondoObjetivo objetivo;

  /// Capas dibujadas en orden sobre [baseToken].
  final List<CapaFondo> capas;

  const FondoApp({
    required this.baseToken,
    this.objetivo = FondoObjetivo.app,
    this.capas = const [],
  });
}

/// Estilo de trazo del borde.
enum EstiloBorde { solido, discontinuo, ninguno }

/// Especificación de un lado concreto de borde (`border-top`, `border-bottom` o completo).
class BordeLadoSpec {
  final double ancho;
  final ColorRef? color;
  final EstiloBorde estilo;

  const BordeLadoSpec({
    required this.ancho,
    this.color,
    this.estilo = EstiloBorde.solido,
  });
}

/// Especificación de una sombra CSS (`[inset] dx dy blur [spread] color`).
class SombraSpec {
  final double dx;
  final double dy;
  final double blur;
  final double spread;
  final ColorRef color;
  final bool inset;

  const SombraSpec({
    required this.dx,
    required this.dy,
    this.blur = 0.0,
    this.spread = 0.0,
    required this.color,
    this.inset = false,
  });

  /// Clave de color si la sombra referencia un token de paleta.
  String? get tokenColor => color.token;

  /// Opacidad/peso del token de color.
  double get alpha => color.alpha;
}

/// Override visual por tipo de componente (`card`, `list`, `notice`, `act`,
/// `hero`, `hero-state`, `hero-legend`, `empty`, `sheet`, `cc`, `fab`,
/// `input`, `money`, `search`, `icon-btn`, `tpl-b`, `chip`, `chip-activo`,
/// `btn-primary`, `btn-ghost`, `btn-danger`, `btn-danger-ghost`, `seg-activo`,
/// `pill`, `bar`, `split`, `stackbar`, `top`, `card-grid-par`, `card-stat-segunda`).
class SuperficieSpec {
  /// Color de fondo override (`null` = hereda de la regla base).
  final ColorRef? fondo;

  /// Capas gráficas de fondo sobre el color base (p. ej. cuadrícula en `j .hero`,
  /// degradado 135° en `actual .cc`).
  final List<CapaFondo> capasFondo;

  /// Radio de desenfoque en px de `backdrop-filter: blur(...)`.
  final double? blurSigma;

  /// Color de texto override (p. ej. `m .hero-state`).
  final ColorRef? colorTexto;

  /// Color del borde uniforme override.
  final ColorRef? bordeColor;

  /// Grosor del borde uniforme override en px.
  final double? bordeAncho;

  /// Estilo del borde uniforme override (`solido` / `discontinuo`).
  final EstiloBorde? bordeEstilo;

  /// `true` cuando CSS limpia los 4 bordes base (`border: 0;`) antes de aplicar lados concretos.
  final bool sinBordeBase;

  /// `true` si el borde se limita únicamente al borde superior.
  final bool bordeSoloArriba;

  /// `true` si el borde se limita únicamente al borde inferior.
  final bool bordeSoloAbajo;

  /// Override específico de `border-top`.
  final BordeLadoSpec? bordeArriba;

  /// Override específico de `border-bottom`.
  final BordeLadoSpec? bordeAbajo;

  /// Override de `box-shadow`:
  /// - `null`: hereda la sombra base del componente.
  /// - `const []`: elimina sombra (`box-shadow: none`).
  /// - no vacía: reemplaza `box-shadow` por esta lista.
  final List<SombraSpec>? sombras;

  /// Radio override en px (`null` = hereda de la regla base).
  final double? radio;

  /// Padding override (`null` = hereda de la regla base).
  final EdgeInsets? padding;

  /// Margen override (`null` = hereda de la regla base; puede tener negativos en `p .top`).
  final EdgeInsets? margen;

  /// Altura override en px (p. ej. `j .bar { height: 7px }`).
  final double? altura;

  /// Nota técnica de auditoría CSS cuando aplica alguna particularidad.
  final String? notaCss;

  const SuperficieSpec({
    this.fondo,
    this.capasFondo = const [],
    this.blurSigma,
    this.colorTexto,
    this.bordeColor,
    this.bordeAncho,
    this.bordeEstilo,
    this.sinBordeBase = false,
    this.bordeSoloArriba = false,
    this.bordeSoloAbajo = false,
    this.bordeArriba,
    this.bordeAbajo,
    this.sombras,
    this.radio,
    this.padding,
    this.margen,
    this.altura,
    this.notaCss,
  });

  String? get fondoToken => fondo?.token;
  double? get fondoAlpha => fondo?.alpha;
  String? get bordeToken => bordeColor?.token;
  double? get bordeAlpha => bordeColor?.alpha;
}

/// Overrides de la barra de navegación inferior (`.tabbar`, `.tab`, `.tab-ic`).
class BarraInferiorSpec {
  /// `true` = cápsula flotante con margen y 4 bordes (`i`, `l`, `n`).
  final bool esCapsula;

  final EdgeInsets? margen;
  final EdgeInsets? padding;
  final double? radio;
  final ColorRef? fondo;
  final double? blurSigma;

  /// Borde alrededor de toda la cápsula (`i`, `l`, `n`).
  final BordeLadoSpec? bordeCompleto;

  /// Borde superior para barra a todo el ancho (`e`, `k`, `o`, `q`).
  final BordeLadoSpec? bordeSuperior;

  final List<SombraSpec> sombras;

  /// Color de texto/icono de pestaña inactiva (`.tab`, p. ej. `n`).
  final ColorRef? colorTabInactivo;

  /// Color de texto/icono de pestaña activa (`.tab[aria-current="page"]`, p. ej. `n`).
  final ColorRef? colorTabActivo;

  /// Color de etiqueta del botón central (`.tab.fab-tab`, p. ej. `n`).
  final ColorRef? colorTabFab;

  /// Estilo del indicador de icono activo (`.tab[aria-current="page"] .tab-ic`, p. ej. `j`, `m`, `n`).
  final SuperficieSpec? indicadorActivo;

  const BarraInferiorSpec({
    this.esCapsula = false,
    this.margen,
    this.padding,
    this.radio,
    this.fondo,
    this.blurSigma,
    this.bordeCompleto,
    this.bordeSuperior,
    this.sombras = const [],
    this.colorTabInactivo,
    this.colorTabActivo,
    this.colorTabFab,
    this.indicadorActivo,
  });
}

/// Override táctil al presionar (`:active:not(:disabled)`), usado por `K · Neo-táctil`.
class EstadoActivoSpec {
  /// Desplazamiento vertical al pulsar (`transform: translateY(3px)`).
  final double desplazamientoY;

  /// Sombra comprimida en estado activo para `.btn`, `.chip`, `.act`, `.icon-btn`.
  final List<SombraSpec> sombras;

  /// Sombra comprimida específica para `.btn.primary:active:not(:disabled)`.
  final List<SombraSpec>? sombrasPrimario;

  const EstadoActivoSpec({
    required this.desplazamientoY,
    required this.sombras,
    this.sombrasPrimario,
  });
}

/// Overrides tipográficos puntuales fuera de las variables base (`m`, `p`, `r`).
class TipografiaOverrideSpec {
  final double? h1FontSize;
  final double? h1LetterSpacingEm;
  final bool h1Mayusculas;
  final ColorRef? topEyebrowColor;
  final int? topEyebrowWeight;
  final bool labelUsaFontNum;
  final double? labelLetterSpacingEm;

  const TipografiaOverrideSpec({
    this.h1FontSize,
    this.h1LetterSpacingEm,
    this.h1Mayusculas = false,
    this.topEyebrowColor,
    this.topEyebrowWeight,
    this.labelUsaFontNum = false,
    this.labelLetterSpacingEm,
  });
}

/// Overrides de separadores entre filas (`.li + .li`, `.kv + .kv`) y padding de `.li`.
class SeparadorSpec {
  final EstiloBorde? estilo;
  final ColorRef? color;
  final double? paddingHorizontalLi;

  const SeparadorSpec({
    this.estilo,
    this.color,
    this.paddingHorizontalLi,
  });
}

/// Conjunto completo de overrides de forma para un sistema de diseño.
class SistemaOverrides {
  final String id;

  /// Fondo compuesto de `.app` (`l`) o `.views` (`r`), o `null` si es sólido `--bg`.
  final FondoApp? fondoApp;

  /// Variables CSS dentro de `[data-ds="x"]` expresadas con `color-mix(...)`
  /// (p. ej. `border`, `border-strong`, `hero-border` en `l` y `q`).
  final Map<String, ColorRef> tokensColorMix;

  /// Sombras exactas de `--shadow-card` del bloque `[data-ds="x"]`.
  final List<SombraSpec> sombraCard;

  /// Sombras exactas de `--cc-shadow` del bloque `[data-ds="x"]`.
  /// `null` = el sistema no lo define (se usa la sombra de la app); `[]` = `none` explícito.
  final List<SombraSpec>? sombraCc;

  /// Sombras exactas de `--fab-shadow` del bloque `[data-ds="x"]`.
  final List<SombraSpec> sombraFab;

  /// Overrides específicos por clave de componente.
  final Map<String, SuperficieSpec> superficies;

  /// Overrides de `.tabbar` y `.tab*`.
  final BarraInferiorSpec? barraInferior;

  /// Comportamiento al presionar (`k`).
  final EstadoActivoSpec? estadoActivo;

  /// Overrides tipográficos específicos (`m`, `p`, `r`).
  final TipografiaOverrideSpec? tipografia;

  /// Overrides de separadores y padding de listas (`m`, `o`).
  final SeparadorSpec? separadores;

  /// `true` en sistemas oscuros (`b`, `j`, `l`, `q`): `.input { color-scheme: dark; }`.
  final bool inputColorSchemeOscuro;

  const SistemaOverrides({
    required this.id,
    this.fondoApp,
    this.tokensColorMix = const {},
    this.sombraCard = const [],
    this.sombraCc,
    this.sombraFab = const [],
    this.superficies = const {},
    this.barraInferior,
    this.estadoActivo,
    this.tipografia,
    this.separadores,
    this.inputColorSchemeOscuro = false,
  });
}

// ───────────────────────────────────────────────────────────────────────────
// REGLAS COMPARTIDAS POR LOS 4 SISTEMAS OSCUROS (B, J, L, Q)
// ───────────────────────────────────────────────────────────────────────────

/// L1007: `:is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .cc { box-shadow: inset 0 0 0 1px rgba(255,255,255,.1); }`
const SuperficieSpec _ccBordeInteriorOscuro = SuperficieSpec(
  sombras: [
    SombraSpec(
      dx: 0,
      dy: 0,
      blur: 0,
      spread: 1,
      color: ColorRef.literal(Color(0x1AFFFFFF)), // rgba(255,255,255,.1)
      inset: true,
    ),
  ],
);

/// L1147: `:is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .seg button[aria-checked="true"] { background: var(--border-strong); }`
const SuperficieSpec _segActivoOscuro = SuperficieSpec(
  fondo: ColorRef.token('border-strong'),
);

// Superficies reutilizadas internamente por varios selectores agrupados `:is(...)`

/// L1009: `[data-ds="e"] :is(...) { border-width: 2px; }`
const SuperficieSpec _borde2px = SuperficieSpec(bordeAncho: 2.0);

/// L1014 / L1079: `[data-ds="i" | "q"] :is(...) { border-width: 1.5px; }`
const SuperficieSpec _borde15px = SuperficieSpec(bordeAncho: 1.5);

/// L1026: `[data-ds="k"] :is(.card, .list, .notice, .act, .chip, .icon-btn, .tpl-b) { border-width: 2px; border-color: var(--border-strong); box-shadow: 0 4px 0 var(--border-strong); }`
const SuperficieSpec _superficieK = SuperficieSpec(
  bordeAncho: 2.0,
  bordeColor: ColorRef.token('border-strong'),
  sombras: [
    SombraSpec(dx: 0, dy: 4, color: ColorRef.token('border-strong')),
  ],
);

/// L1039: `[data-ds="l"] :is(.card, .list, .notice, .act, .hero, .empty) { background: color-mix(in srgb, var(--p-d-surface) 74%, transparent); backdrop-filter: blur(14px); }`
const SuperficieSpec _vidrioL = SuperficieSpec(
  fondo: ColorRef.token('p-d-surface', alpha: 0.74),
  blurSigma: 14.0,
);

/// L1065: `[data-ds="o"] :is(.card, .list, .notice, .act) { border: 1.5px solid var(--border-strong); }`
const SuperficieSpec _superficieO = SuperficieSpec(
  bordeAncho: 1.5,
  bordeColor: ColorRef.token('border-strong'),
  bordeEstilo: EstiloBorde.solido,
);

/// L1086: `[data-ds="r"] :is(.card, .list, .notice, .act) { border-color: var(--border-strong); }`
const SuperficieSpec _superficieR = SuperficieSpec(
  bordeColor: ColorRef.token('border-strong'),
);

// ───────────────────────────────────────────────────────────────────────────
// MAPA COMPLETO DE OVERRIDES POR SISTEMA (19 SISTEMAS: actual, a..r)
// ───────────────────────────────────────────────────────────────────────────

const Map<String, SistemaOverrides> kOverrides = {
  // ── 0 · ACTUAL — Forma original ─────────────────────────────────────────
  'actual': SistemaOverrides(
    id: 'actual',
    // L554: --shadow-card: 0 1px 2px color-mix(in srgb, var(--p-shade) 6%, transparent);
    sombraCard: [
      SombraSpec(dx: 0, dy: 1, blur: 2, color: ColorRef.token('p-shade', alpha: 0.06)),
    ],
    // L555: --cc-shadow: 0 10px 24px -12px color-mix(in srgb, var(--accent) 60%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 10, blur: 24, spread: -12, color: ColorRef.token('accent', alpha: 0.60)),
    ],
    // L556: --fab-shadow: 0 4px 12px color-mix(in srgb, var(--accent) 38%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 4, blur: 12, color: ColorRef.token('accent', alpha: 0.38)),
    ],
    superficies: {
      // L1006: [data-ds="actual"] .cc { background: linear-gradient(135deg, var(--c), color-mix(in srgb, var(--c) 45%, var(--accent))); }
      'cc': SuperficieSpec(
        capasFondo: [
          LinearGradientSpec(
            anguloGrados: 135.0,
            inicio: ColorRef.token('c'),
            fin: ColorRef.mixToken(token: 'c', peso: 0.45, conToken: 'accent'),
          ),
        ],
      ),
    },
  ),

  // ── A · LIBRO MAYOR — Sin reglas CSS aparte ni sombras ──────────────────
  'a': SistemaOverrides(
    id: 'a',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L566–L568: --shadow-card: none; --cc-shadow: none; --fab-shadow: none;
  ),

  // ── B · BANCA NOCTURNA (oscuro) ─────────────────────────────────────────
  'b': SistemaOverrides(
    id: 'b',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L581–L582: --shadow-card: none; --cc-shadow: none;
    // L583: --fab-shadow: 0 0 0 4px var(--bg);
    sombraFab: [
      SombraSpec(dx: 0, dy: 0, blur: 0, spread: 4, color: ColorRef.token('bg')),
    ],
    superficies: {
      // L1007: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .cc { box-shadow: inset 0 0 0 1px rgba(255,255,255,.1); }
      'cc': _ccBordeInteriorOscuro,
      // L1147: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .seg button[aria-checked="true"] { background: var(--border-strong); }
      'seg-activo': _segActivoOscuro,
    },
    // L1154: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .input { color-scheme: dark; }
    inputColorSchemeOscuro: true,
  ),

  // ── C · PÍLDORA SUAVE — Sin reglas CSS aparte; sombras multicapa ────────
  'c': SistemaOverrides(
    id: 'c',
    // L607: --shadow-card: 0 1px 2px color-mix(in srgb, var(--p-shade) 7%, transparent), 0 8px 20px -12px color-mix(in srgb, var(--p-shade) 18%, transparent);
    sombraCard: [
      SombraSpec(dx: 0, dy: 1, blur: 2, color: ColorRef.token('p-shade', alpha: 0.07)),
      SombraSpec(dx: 0, dy: 8, blur: 20, spread: -12, color: ColorRef.token('p-shade', alpha: 0.18)),
    ],
    // L608: --cc-shadow: 0 12px 24px -14px color-mix(in srgb, var(--p-shade) 50%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 12, blur: 24, spread: -14, color: ColorRef.token('p-shade', alpha: 0.50)),
    ],
    // L609: --fab-shadow: 0 6px 16px -4px color-mix(in srgb, var(--accent) 50%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 6, blur: 16, spread: -4, color: ColorRef.token('accent', alpha: 0.50)),
    ],
  ),

  // ── D · PRENSA FINANCIERA — Sin reglas CSS aparte ni sombras ────────────
  'd': SistemaOverrides(
    id: 'd',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L619–L621: --shadow-card: none; --cc-shadow: none; --fab-shadow: none;
  ),

  // ── E · SUIZO BRUTALISTA ────────────────────────────────────────────────
  'e': SistemaOverrides(
    id: 'e',
    // L635: --shadow-card: 3px 3px 0 var(--text);
    sombraCard: [
      SombraSpec(dx: 3, dy: 3, color: ColorRef.token('text')),
    ],
    // L636: --cc-shadow: 4px 4px 0 var(--text);
    sombraCc: [
      SombraSpec(dx: 4, dy: 4, color: ColorRef.token('text')),
    ],
    // L637: --fab-shadow: 3px 3px 0 var(--text);
    sombraFab: [
      SombraSpec(dx: 3, dy: 3, color: ColorRef.token('text')),
    ],
    superficies: {
      // L1009: [data-ds="e"] :is(.card, .list, .notice, .act, .empty, .chip, .input, .money, .search, .icon-btn, .tpl-b, .cc, .btn.ghost, .btn.danger-ghost) { border-width: 2px; }
      'card': _borde2px,
      'list': _borde2px,
      'notice': _borde2px,
      'act': _borde2px,
      // L1009 + L1011: [data-ds="e"] .empty { border-width: 2px; border-style: solid; }
      'empty': SuperficieSpec(bordeAncho: 2.0, bordeEstilo: EstiloBorde.solido),
      'chip': _borde2px,
      'input': _borde2px,
      'money': _borde2px,
      'search': _borde2px,
      'icon-btn': _borde2px,
      'tpl-b': _borde2px,
      // L1009: incluido en el selector `:is(..., .cc, ...)` con border-width: 2px.
      // Nota CSS: la regla base `.cc` (L1005) define `border: 0` (border-style: none),
      // por lo que en el navegador no se dibuja contorno salvo que se añada `border-style: solid`.
      'cc': SuperficieSpec(
        bordeAncho: 2.0,
        notaCss: 'L1005 .cc tiene border: 0 (style: none); L1009 solo fija border-width: 2px',
      ),
      'btn-ghost': _borde2px,
      'btn-danger-ghost': _borde2px,
    },
    // L1010: [data-ds="e"] .tabbar { border-top-width: 2px; }
    barraInferior: BarraInferiorSpec(
      bordeSuperior: BordeLadoSpec(ancho: 2.0),
    ),
  ),

  // ── F · MATERIAL 3 EXPRESIVO — Sin reglas CSS aparte ────────────────────
  'f': SistemaOverrides(
    id: 'f',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L651–L652: --shadow-card: none; --cc-shadow: none;
    // L653: --fab-shadow: 0 3px 8px color-mix(in srgb, var(--p-shade) 20%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 3, blur: 8, color: ColorRef.token('p-shade', alpha: 0.20)),
    ],
  ),

  // ── G · IOS NATIVO — Sin reglas CSS aparte ──────────────────────────────
  'g': SistemaOverrides(
    id: 'g',
    // L663: --shadow-card: none;
    // L664: --cc-shadow: 0 4px 12px -6px color-mix(in srgb, var(--p-shade) 38%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 4, blur: 12, spread: -6, color: ColorRef.token('p-shade', alpha: 0.38)),
    ],
    // L665: --fab-shadow: 0 4px 10px -2px color-mix(in srgb, var(--p-shade) 28%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 4, blur: 10, spread: -2, color: ColorRef.token('p-shade', alpha: 0.28)),
    ],
  ),

  // ── H · TITULAR POP — Sin reglas CSS aparte ─────────────────────────────
  'h': SistemaOverrides(
    id: 'h',
    // L678: --shadow-card: 0 1px 2px color-mix(in srgb, var(--p-shade) 7%, transparent);
    sombraCard: [
      SombraSpec(dx: 0, dy: 1, blur: 2, color: ColorRef.token('p-shade', alpha: 0.07)),
    ],
    // L679: --cc-shadow: 0 10px 20px -12px color-mix(in srgb, var(--accent) 55%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 10, blur: 20, spread: -12, color: ColorRef.token('accent', alpha: 0.55)),
    ],
    // L680: --fab-shadow: 0 6px 14px -4px color-mix(in srgb, var(--accent) 45%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 6, blur: 14, spread: -4, color: ColorRef.token('accent', alpha: 0.45)),
    ],
  ),

  // ── I · BENTO MODULAR ───────────────────────────────────────────────────
  'i': SistemaOverrides(
    id: 'i',
    // L690: --shadow-card: 0 2px 6px -2px color-mix(in srgb, var(--p-shade) 10%, transparent);
    sombraCard: [
      SombraSpec(dx: 0, dy: 2, blur: 6, spread: -2, color: ColorRef.token('p-shade', alpha: 0.10)),
    ],
    // L691: --cc-shadow: 0 10px 22px -12px color-mix(in srgb, var(--p-shade) 42%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 10, blur: 22, spread: -12, color: ColorRef.token('p-shade', alpha: 0.42)),
    ],
    // L692: --fab-shadow: 0 6px 16px -6px color-mix(in srgb, var(--accent) 55%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 6, blur: 16, spread: -6, color: ColorRef.token('accent', alpha: 0.55)),
    ],
    superficies: {
      // L1014: [data-ds="i"] :is(.card, .list, .notice, .act) { border-width: 1.5px; }
      'card': _borde15px,
      'list': _borde15px,
      'notice': _borde15px,
      'act': _borde15px,
      // L1015: [data-ds="i"] .hero { box-shadow: inset 0 0 0 1px rgba(255,255,255,.14), 0 10px 22px -14px color-mix(in srgb, var(--p-shade) 45%, transparent); }
      'hero': SuperficieSpec(
        sombras: [
          SombraSpec(
            dx: 0,
            dy: 0,
            blur: 0,
            spread: 1,
            color: ColorRef.literal(Color(0x24FFFFFF)), // rgba(255,255,255,.14)
            inset: true,
          ),
          SombraSpec(
            dx: 0,
            dy: 10,
            blur: 22,
            spread: -14,
            color: ColorRef.token('p-shade', alpha: 0.45),
          ),
        ],
      ),
    },
    // L1016: [data-ds="i"] .tabbar { margin: 6px 14px 10px; padding: 6px 8px; border-radius: 999px; border: 1.5px solid var(--border-strong); box-shadow: 0 10px 24px -12px color-mix(in srgb, var(--p-shade) 30%, transparent); }
    barraInferior: BarraInferiorSpec(
      esCapsula: true,
      margen: EdgeInsets.fromLTRB(14, 6, 14, 10),
      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      radio: 999.0,
      bordeCompleto: BordeLadoSpec(
        ancho: 1.5,
        color: ColorRef.token('border-strong'),
      ),
      sombras: [
        SombraSpec(
          dx: 0,
          dy: 10,
          blur: 24,
          spread: -12,
          color: ColorRef.token('p-shade', alpha: 0.30),
        ),
      ],
    ),
  ),

  // ── J · TERMINAL CUANTITATIVA (oscuro) ──────────────────────────────────
  'j': SistemaOverrides(
    id: 'j',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L703: --shadow-card: none; --cc-shadow: none; --fab-shadow: 0 0 0 3px var(--bg);
    sombraFab: [
      SombraSpec(dx: 0, dy: 0, blur: 0, spread: 3, color: ColorRef.token('bg')),
    ],
    superficies: {
      // L1019: [data-ds="j"] .hero { border-top: 2px solid var(--accent); background-image: linear-gradient(color-mix(in srgb, var(--accent) 10%, transparent) 1px, transparent 1px), linear-gradient(90deg, color-mix(in srgb, var(--accent) 10%, transparent) 1px, transparent 1px); background-size: 16px 16px; }
      'hero': SuperficieSpec(
        bordeArriba: BordeLadoSpec(
          ancho: 2.0,
          color: ColorRef.token('accent'),
        ),
        capasFondo: [
          CuadriculaSpec(
            colorToken: 'accent',
            alpha: 0.10,
            separacion: 16.0,
            grosorLinea: 1.0,
          ),
        ],
      ),
      // L1020 + L1021: [data-ds="j"] :is(.bar, .bar > i, .split, .stackbar) { border-radius: 1px; } + [data-ds="j"] .bar { height: 7px; }
      'bar': SuperficieSpec(radio: 1.0, altura: 7.0),
      'split': SuperficieSpec(radio: 1.0),
      'stackbar': SuperficieSpec(radio: 1.0),
      // L1023: [data-ds="j"] .pill { border-radius: 3px; }
      'pill': SuperficieSpec(radio: 3.0),
      // L1007: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .cc { box-shadow: inset 0 0 0 1px rgba(255,255,255,.1); }
      'cc': _ccBordeInteriorOscuro,
      // L1147: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .seg button[aria-checked="true"] { background: var(--border-strong); }
      'seg-activo': _segActivoOscuro,
    },
    // L1022: [data-ds="j"] .tab[aria-current="page"] .tab-ic { border-radius: 3px; box-shadow: inset 0 -2px 0 var(--accent); }
    barraInferior: BarraInferiorSpec(
      indicadorActivo: SuperficieSpec(
        radio: 3.0,
        sombras: [
          SombraSpec(dx: 0, dy: -2, color: ColorRef.token('accent'), inset: true),
        ],
      ),
    ),
    // L1154: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .input { color-scheme: dark; }
    inputColorSchemeOscuro: true,
  ),

  // ── K · NEO-TÁCTIL ──────────────────────────────────────────────────────
  'k': SistemaOverrides(
    id: 'k',
    // L726: --shadow-card: 0 4px 0 var(--border-strong);
    sombraCard: [
      SombraSpec(dx: 0, dy: 4, color: ColorRef.token('border-strong')),
    ],
    // L727: --cc-shadow: 0 5px 0 var(--p-ink);
    sombraCc: [
      SombraSpec(dx: 0, dy: 5, color: ColorRef.token('p-ink')),
    ],
    // L728: --fab-shadow: 0 4px 0 var(--accent-edge);
    sombraFab: [
      SombraSpec(dx: 0, dy: 4, color: ColorRef.token('accent-edge')),
    ],
    superficies: {
      // L1026: [data-ds="k"] :is(.card, .list, .notice, .act, .chip, .icon-btn, .tpl-b) { border-width: 2px; border-color: var(--border-strong); box-shadow: 0 4px 0 var(--border-strong); }
      'card': _superficieK,
      'list': _superficieK,
      'notice': _superficieK,
      'act': _superficieK,
      // `.act.primary`: hereda el bisel de `.act`; borde en accent-edge (base del primario).
      'act-primary': SuperficieSpec(
        bordeAncho: 2.0,
        bordeColor: ColorRef.token('accent-edge'),
        sombras: [
          SombraSpec(dx: 0, dy: 4, color: ColorRef.token('border-strong')),
        ],
      ),
      'chip': _superficieK,
      'icon-btn': _superficieK,
      'tpl-b': _superficieK,
      // L1027: [data-ds="k"] .hero { border: 2px solid var(--p-ink); box-shadow: 0 5px 0 var(--p-ink); }
      'hero': SuperficieSpec(
        bordeAncho: 2.0,
        bordeColor: ColorRef.token('p-ink'),
        bordeEstilo: EstiloBorde.solido,
        sombras: [
          SombraSpec(dx: 0, dy: 5, color: ColorRef.token('p-ink')),
        ],
      ),
      // L1028: [data-ds="k"] .btn.primary { border-width: 2px; box-shadow: 0 4px 0 var(--accent-edge); }
      'btn-primary': SuperficieSpec(
        bordeAncho: 2.0,
        sombras: [
          SombraSpec(dx: 0, dy: 4, color: ColorRef.token('accent-edge')),
        ],
      ),
      // L1029: [data-ds="k"] .btn.ghost { border-width: 2px; border-color: var(--border-strong); box-shadow: 0 4px 0 var(--border-strong); }
      'btn-ghost': _superficieK,
      // L1030: [data-ds="k"] .btn.danger { border-width: 2px; border-color: var(--p-ink); box-shadow: 0 4px 0 var(--p-ink); }
      'btn-danger': SuperficieSpec(
        bordeAncho: 2.0,
        bordeColor: ColorRef.token('p-ink'),
        sombras: [
          SombraSpec(dx: 0, dy: 4, color: ColorRef.token('p-ink')),
        ],
      ),
      // L1031: [data-ds="k"] .fab { border-width: 2px; box-shadow: 0 4px 0 var(--accent-edge); }
      'fab': SuperficieSpec(
        bordeAncho: 2.0,
        sombras: [
          SombraSpec(dx: 0, dy: 4, color: ColorRef.token('accent-edge')),
        ],
      ),
      // L1032: [data-ds="k"] .chip[aria-pressed="true"], [data-ds="k"] .chip[aria-checked="true"] { border-color: var(--accent-edge); box-shadow: 0 2px 0 var(--accent-edge); }
      'chip-activo': SuperficieSpec(
        bordeAncho: 2.0,
        bordeColor: ColorRef.token('accent-edge'),
        sombras: [
          SombraSpec(dx: 0, dy: 2, color: ColorRef.token('accent-edge')),
        ],
      ),
    },
    // L1033: [data-ds="k"] :is(.btn, .chip, .act, .icon-btn):active:not(:disabled) { transform: translateY(3px); box-shadow: 0 1px 0 var(--border-strong); }
    // L1034: [data-ds="k"] .btn.primary:active:not(:disabled) { transform: translateY(3px); box-shadow: 0 1px 0 var(--accent-edge); }
    estadoActivo: EstadoActivoSpec(
      desplazamientoY: 3.0,
      sombras: [
        SombraSpec(dx: 0, dy: 1, color: ColorRef.token('border-strong')),
      ],
      sombrasPrimario: [
        SombraSpec(dx: 0, dy: 1, color: ColorRef.token('accent-edge')),
      ],
    ),
    // L1035: [data-ds="k"] .tabbar { border-top: 2px solid var(--border-strong); }
    barraInferior: BarraInferiorSpec(
      bordeSuperior: BordeLadoSpec(
        ancho: 2.0,
        color: ColorRef.token('border-strong'),
      ),
    ),
  ),

  // ── L · VIDRIO AHUMADO (oscuro; el claro está en `kOverridesClaro`) ─────────────────────────────────────────
  'l': SistemaOverrides(
    id: 'l',
    // L1038: [data-ds="l"] .app { background: radial-gradient(circle at 86% 6%, color-mix(in srgb, var(--p-d-accent) 22%, transparent), transparent 44%), radial-gradient(circle at 12% 38%, color-mix(in srgb, var(--p-d-ch-2) 15%, transparent), transparent 48%), var(--p-d-bg); }
    fondoApp: FondoApp(
      baseToken: 'p-d-bg',
      objetivo: FondoObjetivo.app,
      capas: [
        RadialGradientSpec(
          cx: 0.86,
          cy: 0.06,
          tokenColor: 'p-d-accent',
          alpha: 0.22,
          radioParada: 0.44,
        ),
        RadialGradientSpec(
          cx: 0.12,
          cy: 0.38,
          tokenColor: 'p-d-ch-2',
          alpha: 0.15,
          radioParada: 0.48,
        ),
      ],
    ),
    // L743, L750: tokens con color-mix() del bloque [data-ds="l"]
    tokensColorMix: {
      // L743: --border: color-mix(in srgb, var(--p-d-text) 14%, transparent);
      'border': ColorRef.token('p-d-text', alpha: 0.14),
      // L743: --border-strong: color-mix(in srgb, var(--p-d-text) 26%, transparent);
      'border-strong': ColorRef.token('p-d-text', alpha: 0.26),
      // L750: --hero-border: color-mix(in srgb, var(--p-d-text) 18%, transparent);
      'hero-border': ColorRef.token('p-d-text', alpha: 0.18),
    },
    // L739: --shadow-card: inset 0 1px 0 rgba(255,255,255,.08), 0 8px 24px -14px rgba(0,0,0,.6);
    sombraCard: [
      SombraSpec(
        dx: 0,
        dy: 1,
        color: ColorRef.literal(Color(0x14FFFFFF)), // rgba(255,255,255,.08)
        inset: true,
      ),
      SombraSpec(
        dx: 0,
        dy: 8,
        blur: 24,
        spread: -14,
        color: ColorRef.literal(Color(0x99000000)), // rgba(0,0,0,.6)
      ),
    ],
    // L740: --cc-shadow: 0 12px 28px -12px rgba(0,0,0,.65);
    sombraCc: [
      SombraSpec(
        dx: 0,
        dy: 12,
        blur: 28,
        spread: -12,
        color: ColorRef.literal(Color(0xA6000000)), // rgba(0,0,0,.65)
      ),
    ],
    // L741: --fab-shadow: 0 8px 20px -6px color-mix(in srgb, var(--p-d-accent) 55%, transparent);
    sombraFab: [
      SombraSpec(
        dx: 0,
        dy: 8,
        blur: 20,
        spread: -6,
        color: ColorRef.token('p-d-accent', alpha: 0.55),
      ),
    ],
    superficies: {
      // L1039: [data-ds="l"] :is(.card, .list, .notice, .act, .hero, .empty) { background: color-mix(in srgb, var(--p-d-surface) 74%, transparent); backdrop-filter: blur(14px); -webkit-backdrop-filter: blur(14px); }
      'card': _vidrioL,
      'list': _vidrioL,
      'notice': _vidrioL,
      'act': _vidrioL,
      'hero': _vidrioL,
      'empty': _vidrioL,
      // L1041: [data-ds="l"] .sheet { background: var(--p-d-surface); border-top: 1px solid color-mix(in srgb, var(--p-d-text) 22%, transparent); }
      'sheet': SuperficieSpec(
        fondo: ColorRef.token('p-d-surface'),
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(
          ancho: 1.0,
          color: ColorRef.token('p-d-text', alpha: 0.22),
        ),
      ),
      // L1007: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .cc { box-shadow: inset 0 0 0 1px rgba(255,255,255,.1); }
      // Nota: por especificidad CSS (0,2,0) reemplaza `--cc-shadow` (0,1,0) en navegador.
      'cc': SuperficieSpec(
        sombras: [
          SombraSpec(
            dx: 0,
            dy: 0,
            blur: 0,
            spread: 1,
            color: ColorRef.literal(Color(0x1AFFFFFF)), // rgba(255,255,255,.1)
            inset: true,
          ),
        ],
        notaCss: 'L1007 sobrescribe box-shadow: var(--cc-shadow) (L740) en CSS por especificidad',
      ),
      // L1147: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .seg button[aria-checked="true"] { background: var(--border-strong); }
      'seg-activo': _segActivoOscuro,
    },
    // L1040: [data-ds="l"] .tabbar { margin: 6px 14px 10px; padding: 6px 8px; border-radius: 26px; background: color-mix(in srgb, var(--p-d-surface) 84%, transparent); backdrop-filter: blur(16px); -webkit-backdrop-filter: blur(16px); border: 1px solid color-mix(in srgb, var(--p-d-text) 16%, transparent); }
    barraInferior: BarraInferiorSpec(
      esCapsula: true,
      margen: EdgeInsets.fromLTRB(14, 6, 14, 10),
      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      radio: 26.0,
      fondo: ColorRef.token('p-d-surface', alpha: 0.84),
      blurSigma: 16.0,
      bordeCompleto: BordeLadoSpec(
        ancho: 1.0,
        color: ColorRef.token('p-d-text', alpha: 0.16),
      ),
    ),
    // L1154: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .input { color-scheme: dark; }
    inputColorSchemeOscuro: true,
  ),

  // ── M · EDITORIAL ABIERTO ───────────────────────────────────────────────
  'm': SistemaOverrides(
    id: 'm',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L765: --shadow-card: none; --cc-shadow: none; --fab-shadow: 0 4px 12px -4px color-mix(in srgb, var(--p-shade) 35%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 4, blur: 12, spread: -4, color: ColorRef.token('p-shade', alpha: 0.35)),
    ],
    superficies: {
      // L1044 + L1045: [data-ds="m"] :is(.card, .list, .notice, .empty) { background: transparent; border: 0; border-top: 1px solid var(--border-strong); border-radius: 0; box-shadow: none; } + [data-ds="m"] .card { padding: var(--sp-4) 0; }
      'card': SuperficieSpec(
        fondo: ColorRef.transparente,
        sinBordeBase: true,
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        radio: 0.0,
        sombras: [],
        padding: EdgeInsets.symmetric(vertical: 16, horizontal: 0),
      ),
      // L1044 + L1046: [data-ds="m"] .list { ... border-bottom: 1px solid var(--border-strong); }
      'list': SuperficieSpec(
        fondo: ColorRef.transparente,
        sinBordeBase: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        bordeAbajo: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        radio: 0.0,
        sombras: [],
      ),
      // L1044 + L1048: [data-ds="m"] .notice { ... border-bottom: 1px solid var(--border-strong); padding-inline: 0; }
      'notice': SuperficieSpec(
        fondo: ColorRef.transparente,
        sinBordeBase: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        bordeAbajo: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        radio: 0.0,
        sombras: [],
        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 0),
      ),
      // L1044: [data-ds="m"] .empty { background: transparent; border: 0; border-top: 1px solid var(--border-strong); border-radius: 0; box-shadow: none; }
      'empty': SuperficieSpec(
        fondo: ColorRef.transparente,
        sinBordeBase: true,
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
        radio: 0.0,
        sombras: [],
      ),
      // L1049: [data-ds="m"] .hero { padding: var(--sp-2) 0 var(--sp-5); border: 0; border-bottom: 2px solid var(--text); border-radius: 0; }
      'hero': SuperficieSpec(
        padding: EdgeInsets.fromLTRB(0, 8, 0, 20),
        sinBordeBase: true,
        bordeSoloAbajo: true,
        bordeAbajo: BordeLadoSpec(ancho: 2.0, color: ColorRef.token('text')),
        radio: 0.0,
      ),
      // L1050: [data-ds="m"] .hero-state { background: var(--surface-2); color: var(--text); }
      'hero-state': SuperficieSpec(
        fondo: ColorRef.token('surface-2'),
        colorTexto: ColorRef.token('text'),
      ),
      // L1053: [data-ds="m"] .sheet { background: #FFFFFF; border-top: 1px solid var(--border-strong); }
      'sheet': SuperficieSpec(
        fondo: ColorRef.literal(Color(0xFFFFFFFF)),
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('border-strong')),
      ),
    },
    // L1052: [data-ds="m"] .tab[aria-current="page"] .tab-ic { background: transparent; border-radius: 0; box-shadow: inset 0 -2px 0 var(--accent); }
    barraInferior: BarraInferiorSpec(
      indicadorActivo: SuperficieSpec(
        fondo: ColorRef.transparente,
        radio: 0.0,
        sombras: [
          SombraSpec(dx: 0, dy: -2, color: ColorRef.token('accent'), inset: true),
        ],
      ),
    ),
    // L1051: [data-ds="m"] .h1 { font-size: 32px; letter-spacing: -0.025em; }
    tipografia: TipografiaOverrideSpec(
      h1FontSize: 32.0,
      h1LetterSpacingEm: -0.025,
    ),
    // L1047: [data-ds="m"] .li { padding-inline: 0; }
    separadores: SeparadorSpec(
      paddingHorizontalLi: 0.0,
    ),
  ),

  // ── N · CÁPSULA FLOTANTE ────────────────────────────────────────────────
  'n': SistemaOverrides(
    id: 'n',
    // L778: --shadow-card: 0 4px 16px -10px color-mix(in srgb, var(--p-shade) 18%, transparent);
    sombraCard: [
      SombraSpec(dx: 0, dy: 4, blur: 16, spread: -10, color: ColorRef.token('p-shade', alpha: 0.18)),
    ],
    // L779: --cc-shadow: 0 14px 28px -14px color-mix(in srgb, var(--p-shade) 45%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 14, blur: 28, spread: -14, color: ColorRef.token('p-shade', alpha: 0.45)),
    ],
    // L780: --fab-shadow: 0 6px 16px -4px color-mix(in srgb, var(--accent) 55%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 6, blur: 16, spread: -4, color: ColorRef.token('accent', alpha: 0.55)),
    ],
    superficies: {
      // L1056: [data-ds="n"] :is(.card, .list) { border-color: transparent; }
      'card': SuperficieSpec(bordeColor: ColorRef.transparente),
      'list': SuperficieSpec(bordeColor: ColorRef.transparente),
      // L1057: [data-ds="n"] .od-grid > .card:nth-child(even), [data-ds="n"] .notice { background: var(--surface-2); border-color: transparent; box-shadow: none; }
      'card-grid-par': SuperficieSpec(
        fondo: ColorRef.token('surface-2'),
        bordeColor: ColorRef.transparente,
        sombras: [],
      ),
      'notice': SuperficieSpec(
        fondo: ColorRef.token('surface-2'),
        bordeColor: ColorRef.transparente,
        sombras: [],
      ),
    },
    // L1058: [data-ds="n"] .tabbar { margin: 6px 14px 10px; padding: 6px 8px; border-radius: 999px; background: var(--p-ink); border: 1px solid color-mix(in srgb, var(--p-ink-fg) 14%, transparent); box-shadow: 0 12px 26px -10px color-mix(in srgb, var(--p-shade) 55%, transparent); }
    // L1059: [data-ds="n"] .tab { color: var(--p-ink-muted); }
    // L1060: [data-ds="n"] .tab[aria-current="page"] { color: var(--p-ink-num); }
    // L1061: [data-ds="n"] .tab[aria-current="page"] .tab-ic { background: rgba(255,255,255,.14); }
    // L1062: [data-ds="n"] .tab.fab-tab { color: var(--p-ink-fg); }
    barraInferior: BarraInferiorSpec(
      esCapsula: true,
      margen: EdgeInsets.fromLTRB(14, 6, 14, 10),
      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      radio: 999.0,
      fondo: ColorRef.token('p-ink'),
      bordeCompleto: BordeLadoSpec(
        ancho: 1.0,
        color: ColorRef.token('p-ink-fg', alpha: 0.14),
      ),
      sombras: [
        SombraSpec(
          dx: 0,
          dy: 12,
          blur: 26,
          spread: -10,
          color: ColorRef.token('p-shade', alpha: 0.55),
        ),
      ],
      colorTabInactivo: ColorRef.token('p-ink-muted'),
      colorTabActivo: ColorRef.token('p-ink-num'),
      colorTabFab: ColorRef.token('p-ink-fg'),
      indicadorActivo: SuperficieSpec(
        fondo: ColorRef.literal(Color(0x24FFFFFF)), // rgba(255,255,255,.14)
      ),
    ),
  ),

  // ── O · RECIBO RETRO ────────────────────────────────────────────────────
  'o': SistemaOverrides(
    id: 'o',
    // L791: --shadow-card: 4px 4px 0 color-mix(in srgb, var(--accent) 30%, var(--border-strong));
    sombraCard: [
      SombraSpec(
        dx: 4,
        dy: 4,
        color: ColorRef.mixToken(token: 'accent', peso: 0.30, conToken: 'border-strong'),
      ),
    ],
    // L792: --cc-shadow: 4px 4px 0 var(--p-ink);
    sombraCc: [
      SombraSpec(dx: 4, dy: 4, color: ColorRef.token('p-ink')),
    ],
    // L793: --fab-shadow: 3px 3px 0 var(--p-ink);
    sombraFab: [
      SombraSpec(dx: 3, dy: 3, color: ColorRef.token('p-ink')),
    ],
    superficies: {
      // L1065: [data-ds="o"] :is(.card, .list, .notice, .act) { border: 1.5px solid var(--border-strong); }
      'card': _superficieO,
      'list': _superficieO,
      'notice': _superficieO,
      'act': _superficieO,
      // L1066: [data-ds="o"] .hero { border: 1.5px dashed color-mix(in srgb, var(--hero-fg) 48%, transparent); box-shadow: 4px 4px 0 var(--accent); }
      'hero': SuperficieSpec(
        bordeAncho: 1.5,
        bordeEstilo: EstiloBorde.discontinuo,
        bordeColor: ColorRef.token('hero-fg', alpha: 0.48),
        sombras: [
          SombraSpec(dx: 4, dy: 4, color: ColorRef.token('accent')),
        ],
      ),
      // L1068: [data-ds="o"] .btn.primary { box-shadow: 3px 3px 0 var(--p-ink); }
      'btn-primary': SuperficieSpec(
        sombras: [
          SombraSpec(dx: 3, dy: 3, color: ColorRef.token('p-ink')),
        ],
      ),
    },
    // L1069: [data-ds="o"] .tabbar { border-top: 2px dashed var(--border-strong); }
    barraInferior: BarraInferiorSpec(
      bordeSuperior: BordeLadoSpec(
        ancho: 2.0,
        color: ColorRef.token('border-strong'),
        estilo: EstiloBorde.discontinuo,
      ),
    ),
    // L1067: [data-ds="o"] :is(.li + .li, .kv + .kv) { border-top-style: dashed; border-top-color: var(--border-strong); }
    separadores: SeparadorSpec(
      estilo: EstiloBorde.discontinuo,
      color: ColorRef.token('border-strong'),
    ),
  ),

  // ── P · BLOQUE CROMÁTICO ────────────────────────────────────────────────
  'p': SistemaOverrides(
    id: 'p',
    // L804: --shadow-card: none;
    // L805: --cc-shadow: 0 10px 22px -12px color-mix(in srgb, var(--p-shade) 40%, transparent);
    sombraCc: [
      SombraSpec(dx: 0, dy: 10, blur: 22, spread: -12, color: ColorRef.token('p-shade', alpha: 0.40)),
    ],
    // L806: --fab-shadow: 0 6px 14px -4px color-mix(in srgb, var(--accent) 50%, transparent);
    sombraFab: [
      SombraSpec(dx: 0, dy: 6, blur: 14, spread: -4, color: ColorRef.token('accent', alpha: 0.50)),
    ],
    superficies: {
      // L1072: [data-ds="p"] .top { margin: calc(var(--sp-2) * -1) calc(var(--sp-5) * -1) 0; padding: var(--sp-3) var(--sp-5); background: var(--accent-soft); border-bottom: 2px solid var(--accent); }
      'top': SuperficieSpec(
        margen: EdgeInsets.fromLTRB(-20, -8, -20, 0),
        padding: EdgeInsets.symmetric(vertical: 12, horizontal: 20),
        fondo: ColorRef.token('accent-soft'),
        bordeSoloAbajo: true,
        bordeAbajo: BordeLadoSpec(ancho: 2.0, color: ColorRef.token('accent')),
      ),
      // L1075: [data-ds="p"] .od-grid > .card.stat:nth-child(2) { background: var(--accent-soft); border-color: color-mix(in srgb, var(--accent) 35%, var(--border)); }
      'card-stat-segunda': SuperficieSpec(
        fondo: ColorRef.token('accent-soft'),
        bordeColor: ColorRef.mixToken(token: 'accent', peso: 0.35, conToken: 'border'),
      ),
      // L1076: [data-ds="p"] .notice { background: var(--surface-2); border: 2px solid var(--accent-edge); }
      'notice': SuperficieSpec(
        fondo: ColorRef.token('surface-2'),
        bordeAncho: 2.0,
        bordeColor: ColorRef.token('accent-edge'),
        bordeEstilo: EstiloBorde.solido,
      ),
    },
    // L1073: [data-ds="p"] .top .eyebrow { color: var(--accent-text); font-weight: 700; }
    // L1074: [data-ds="p"] .h1 { text-transform: uppercase; letter-spacing: -0.015em; }
    tipografia: TipografiaOverrideSpec(
      h1Mayusculas: true,
      h1LetterSpacingEm: -0.015,
      topEyebrowColor: ColorRef.token('accent-text'),
      topEyebrowWeight: 700,
    ),
  ),

  // ── Q · OLED ALTO CONTRASTE (oscuro) ────────────────────────────────────
  'q': SistemaOverrides(
    id: 'q',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L818: tokens con color-mix() del bloque [data-ds="q"]
    tokensColorMix: {
      // L818: --border: color-mix(in srgb, var(--p-d-text) 24%, #000000);
      'border': ColorRef.mixColor(token: 'p-d-text', peso: 0.24, conColor: Color(0xFF000000)),
      // L818: --border-strong: color-mix(in srgb, var(--p-d-text) 42%, #000000);
      'border-strong': ColorRef.mixColor(token: 'p-d-text', peso: 0.42, conColor: Color(0xFF000000)),
    },
    // L816: --shadow-card: none; --cc-shadow: none; --fab-shadow: 0 0 0 3px #000000;
    sombraFab: [
      SombraSpec(dx: 0, dy: 0, blur: 0, spread: 3, color: ColorRef.literal(Color(0xFF000000))),
    ],
    superficies: {
      // L1079: [data-ds="q"] :is(.card, .list, .notice, .act, .input, .money, .search, .icon-btn, .chip, .tpl-b) { border-width: 1.5px; }
      'card': _borde15px,
      'list': _borde15px,
      'notice': _borde15px,
      'act': _borde15px,
      'input': _borde15px,
      'money': _borde15px,
      'search': _borde15px,
      'icon-btn': _borde15px,
      'chip': _borde15px,
      'tpl-b': _borde15px,
      // L1080: [data-ds="q"] .hero { border: 1.5px solid var(--accent); }
      'hero': SuperficieSpec(
        bordeAncho: 1.5,
        bordeColor: ColorRef.token('accent'),
        bordeEstilo: EstiloBorde.solido,
      ),
      // L1081: [data-ds="q"] .sheet { background: #0A0B0F; border-top: 1.5px solid var(--border-strong); }
      'sheet': SuperficieSpec(
        fondo: ColorRef.literal(Color(0xFF0A0B0F)),
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.5, color: ColorRef.token('border-strong')),
      ),
      // L1007: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .cc { box-shadow: inset 0 0 0 1px rgba(255,255,255,.1); }
      'cc': _ccBordeInteriorOscuro,
      // L1147: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .seg button[aria-checked="true"] { background: var(--border-strong); }
      'seg-activo': _segActivoOscuro,
    },
    // L1082: [data-ds="q"] .tabbar { border-top: 1.5px solid var(--border); }
    barraInferior: BarraInferiorSpec(
      bordeSuperior: BordeLadoSpec(ancho: 1.5, color: ColorRef.token('border')),
    ),
    // L1154: :is([data-ds="b"], [data-ds="j"], [data-ds="l"], [data-ds="q"]) .input { color-scheme: dark; }
    inputColorSchemeOscuro: true,
  ),

  // ── R · INDUSTRIAL ──────────────────────────────────────────────────────
  'r': SistemaOverrides(
    id: 'r',
    sombraCc: [], // --cc-shadow: none (especificación)
    // L1085: [data-ds="r"] .views { background-image: radial-gradient(color-mix(in srgb, var(--text) 13%, transparent) 1px, transparent 1px); background-size: 14px 14px; }
    fondoApp: FondoApp(
      baseToken: 'p-bg-paper',
      objetivo: FondoObjetivo.views,
      capas: [
        PuntosSpec(
          colorToken: 'text',
          alpha: 0.13,
          separacion: 14.0,
          radio: 1.0,
        ),
      ],
    ),
    // L840: --shadow-card: inset 0 1px 0 var(--surface), 0 1px 0 var(--border);
    sombraCard: [
      SombraSpec(dx: 0, dy: 1, color: ColorRef.token('surface'), inset: true),
      SombraSpec(dx: 0, dy: 1, color: ColorRef.token('border')),
    ],
    // L841: --cc-shadow: none; --fab-shadow: none;
    superficies: {
      // L1086: [data-ds="r"] :is(.card, .list, .notice, .act) { border-color: var(--border-strong); }
      'card': _superficieR,
      'list': _superficieR,
      'notice': _superficieR,
      'act': _superficieR,
      // L1087: [data-ds="r"] .hero { box-shadow: inset 0 3px 0 var(--accent); }
      'hero': SuperficieSpec(
        sombras: [
          SombraSpec(dx: 0, dy: 3, color: ColorRef.token('accent'), inset: true),
        ],
      ),
      // L1088: [data-ds="r"] .hero .legend { border-top: 1px solid var(--hero-track); padding-top: var(--sp-3); }
      'hero-legend': SuperficieSpec(
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('hero-track')),
        padding: EdgeInsets.only(top: 12),
      ),
      // L1090: [data-ds="r"] :is(.bar, .bar > i, .split, .stackbar) { border-radius: 2px; }
      'bar': SuperficieSpec(radio: 2.0),
      'split': SuperficieSpec(radio: 2.0),
      'stackbar': SuperficieSpec(radio: 2.0),
    },
    // L1089: [data-ds="r"] .label { font-family: var(--font-num); letter-spacing: .09em; }
    tipografia: TipografiaOverrideSpec(
      labelUsaFontNum: true,
      labelLetterSpacingEm: 0.09,
    ),
  ),
};

/// Obtiene los overrides para un sistema por id (si no existe, devuelve vacío).
SistemaOverrides overridesPorSistema(String id) =>
    kOverrides[id] ?? SistemaOverrides(id: id);

// ───────────────────────────────────────────────────────────────────────────
// VARIANTES DE MODO CLARO
// ───────────────────────────────────────────────────────────────────────────

/// Cristal claro: blanco translúcido con filo de luz arriba.
const SuperficieSpec _vidrioClaro = SuperficieSpec(
  fondo: ColorRef.token('surface', alpha: 0.62),
  blurSigma: 18.0,
  bordeColor: ColorRef.token('p-shade', alpha: 0.10),
);

/// Reglas que reemplazan a `kOverrides[id]` cuando la app está en modo claro.
///
/// Vidrio no tenía modo claro en el tablero. Los halos usan los colores VIVOS de la
/// paleta (`p-d-*`): los de modo claro están oscurecidos para que el texto se lea y
/// como luz de fondo quedarían sucios.
const Map<String, SistemaOverrides> kOverridesClaro = {
  'l': SistemaOverrides(
    id: 'l',
    fondoApp: FondoApp(
      baseToken: 'p-bg-paper',
      objetivo: FondoObjetivo.app,
      capas: [
        RadialGradientSpec(cx: 0.92, cy: 0.04, tokenColor: 'p-d-accent', alpha: 0.38, radioParada: 0.50),
        RadialGradientSpec(cx: 0.04, cy: 0.40, tokenColor: 'p-d-ch-2', alpha: 0.32, radioParada: 0.48),
        RadialGradientSpec(cx: 0.90, cy: 0.92, tokenColor: 'p-d-accent', alpha: 0.20, radioParada: 0.42),
      ],
    ),
    tokensColorMix: {
      'border': ColorRef.token('p-shade', alpha: 0.10),
      'border-strong': ColorRef.token('p-shade', alpha: 0.22),
      'hero-border': ColorRef.token('p-shade', alpha: 0.10),
    },
    sombraCard: [
      SombraSpec(dx: 0, dy: 1, color: ColorRef.literal(Color(0xCCFFFFFF)), inset: true),
      SombraSpec(dx: 0, dy: 8, blur: 24, spread: -8, color: ColorRef.token('p-shade', alpha: 0.16)),
    ],
    sombraCc: [
      SombraSpec(dx: 0, dy: 12, blur: 24, spread: -12, color: ColorRef.token('p-shade', alpha: 0.40)),
    ],
    sombraFab: [
      SombraSpec(dx: 0, dy: 8, blur: 20, spread: -6, color: ColorRef.token('accent', alpha: 0.50)),
    ],
    superficies: {
      'card': _vidrioClaro,
      'list': _vidrioClaro,
      'notice': _vidrioClaro,
      'act': _vidrioClaro,
      'empty': _vidrioClaro,
      // Héroe: el mismo cristal, teñido con el acento.
      'hero': SuperficieSpec(
        capasFondo: [
          LinearGradientSpec(
            anguloGrados: 135,
            inicio: ColorRef.token('surface', alpha: 0.74),
            fin: ColorRef.token('accent-soft', alpha: 0.60),
          ),
        ],
        blurSigma: 18.0,
        bordeColor: ColorRef.token('p-shade', alpha: 0.10),
      ),
      'sheet': SuperficieSpec(
        fondo: ColorRef.token('surface'),
        bordeSoloArriba: true,
        bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('p-shade', alpha: 0.10)),
      ),
    },
    barraInferior: BarraInferiorSpec(
      esCapsula: true,
      margen: EdgeInsets.fromLTRB(14, 6, 14, 10),
      padding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
      radio: 26.0,
      fondo: ColorRef.token('surface', alpha: 0.80),
      blurSigma: 18.0,
      bordeCompleto: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('p-shade', alpha: 0.10)),
    ),
  ),
};
