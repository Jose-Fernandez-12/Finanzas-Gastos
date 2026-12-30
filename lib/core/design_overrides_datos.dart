import 'package:flutter/painting.dart';

/// REGLAS DE SUPERFICIE de Vidrio, el diseño de la app: fondo con halos, cristal de
/// las tarjetas, sombras y barra inferior, en oscuro ([kVidrioOscuro]) y en claro
/// ([kVidrioClaro]).
///
/// Los colores se nombran por token (`'surface'`, `'p-d-accent'`, `'p-shade'`) para
/// que respondan a cualquier paleta.

/// Color de la paleta con opacidad, o color literal.
class ColorRef {
  /// Token de la paleta (null si es un color literal).
  final String? token;

  /// Opacidad (0.0..1.0) sobre [token].
  final double alpha;

  /// Color fijo cuando [token] es `null`.
  final Color? literal;

  const ColorRef.token(String this.token, {this.alpha = 1.0}) : literal = null;
  const ColorRef.literal(Color this.literal)
      : token = null,
        alpha = 1.0;
}

/// Capa pintable de fondo.
sealed class CapaFondo {
  const CapaFondo();
}

/// Halo radial: `radial-gradient(circle at cx% cy%, tokenColor alpha%, transparent radioParada%)`.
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

/// Fondo compuesto de la app.
class FondoApp {
  /// Token del color base (p. ej. `'p-d-bg'`, `'p-bg-paper'`).
  final String baseToken;

  /// Capas dibujadas en orden sobre [baseToken].
  final List<CapaFondo> capas;

  const FondoApp({required this.baseToken, this.capas = const []});
}

/// Trazo de borde.
class BordeLadoSpec {
  final double ancho;
  final ColorRef color;

  const BordeLadoSpec({required this.ancho, required this.color});
}

/// Sombra CSS (`[inset] dx dy blur [spread] color`).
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
}

/// Regla de un componente (`card`, `list`, `notice`, `act`, `hero`, `empty`, `sheet`,
/// `cc`, `seg-activo`). Lo que va en `null` lo decide el widget.
class SuperficieSpec {
  final ColorRef? fondo;

  /// Degradado sobre el color base.
  final List<CapaFondo> capasFondo;

  /// Marca la superficie como cristal (ver `FormaCaja`).
  final double? blurSigma;

  /// Color del borde uniforme.
  final ColorRef? bordeColor;

  /// Borde solo arriba, en lugar del uniforme.
  final BordeLadoSpec? bordeArriba;

  /// `null`: la sombra base del componente; si no, la reemplaza.
  final List<SombraSpec>? sombras;

  const SuperficieSpec({
    this.fondo,
    this.capasFondo = const [],
    this.blurSigma,
    this.bordeColor,
    this.bordeArriba,
    this.sombras,
  });
}

/// Barra de navegación inferior: cápsula flotante.
class BarraInferiorSpec {
  final EdgeInsets margen;
  final EdgeInsets padding;
  final double radio;
  final ColorRef fondo;
  final double blurSigma;
  final BordeLadoSpec bordeCompleto;

  const BarraInferiorSpec({
    required this.margen,
    required this.padding,
    required this.radio,
    required this.fondo,
    required this.blurSigma,
    required this.bordeCompleto,
  });
}

/// Reglas de superficie de un modo (claro u oscuro).
class SistemaOverrides {
  final FondoApp fondoApp;

  /// Tokens que se calculan con opacidad en vez de tomarse de la paleta.
  final Map<String, ColorRef> tokensColorMix;

  final List<SombraSpec> sombraCard;

  /// Sombra de las tarjetas de crédito.
  final List<SombraSpec> sombraCc;
  final List<SombraSpec> sombraFab;

  /// Reglas por componente.
  final Map<String, SuperficieSpec> superficies;
  final BarraInferiorSpec barraInferior;

  const SistemaOverrides({
    required this.fondoApp,
    required this.tokensColorMix,
    required this.sombraCard,
    required this.sombraCc,
    required this.sombraFab,
    required this.superficies,
    required this.barraInferior,
  });
}

// ─── MODO OSCURO ────────────────────────────────────────────────────────────

/// Cristal ahumado.
const SuperficieSpec _vidrioOscuro = SuperficieSpec(
  fondo: ColorRef.token('p-d-surface', alpha: 0.74),
  blurSigma: 14.0,
);

const SistemaOverrides kVidrioOscuro = SistemaOverrides(
  fondoApp: FondoApp(
    baseToken: 'p-d-bg',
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
  tokensColorMix: {
    'border': ColorRef.token('p-d-text', alpha: 0.14),
    'border-strong': ColorRef.token('p-d-text', alpha: 0.26),
    'hero-border': ColorRef.token('p-d-text', alpha: 0.18),
  },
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
  sombraCc: [
    SombraSpec(
      dx: 0,
      dy: 12,
      blur: 28,
      spread: -12,
      color: ColorRef.literal(Color(0xA6000000)), // rgba(0,0,0,.65)
    ),
  ],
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
    'card': _vidrioOscuro,
    'list': _vidrioOscuro,
    'notice': _vidrioOscuro,
    'act': _vidrioOscuro,
    'hero': _vidrioOscuro,
    'empty': _vidrioOscuro,
    'sheet': SuperficieSpec(
      fondo: ColorRef.token('p-d-surface'),
      bordeArriba: BordeLadoSpec(
        ancho: 1.0,
        color: ColorRef.token('p-d-text', alpha: 0.22),
      ),
    ),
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
    ),
    'seg-activo': SuperficieSpec(fondo: ColorRef.token('border-strong')),
  },
  barraInferior: BarraInferiorSpec(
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
);

// ─── MODO CLARO ─────────────────────────────────────────────────────────────

/// Cristal claro: blanco translúcido con filo de luz arriba.
const SuperficieSpec _vidrioClaro = SuperficieSpec(
  fondo: ColorRef.token('surface', alpha: 0.62),
  blurSigma: 18.0,
  bordeColor: ColorRef.token('p-shade', alpha: 0.10),
);

/// Los halos usan los colores VIVOS de la paleta (`p-d-*`): los de modo claro están
/// oscurecidos para que el texto se lea y como luz de fondo quedarían sucios.
const SistemaOverrides kVidrioClaro = SistemaOverrides(
  fondoApp: FondoApp(
    baseToken: 'p-bg-paper',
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
      bordeArriba: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('p-shade', alpha: 0.10)),
    ),
  },
  barraInferior: BarraInferiorSpec(
    margen: EdgeInsets.fromLTRB(14, 6, 14, 10),
    padding: EdgeInsets.symmetric(vertical: 6, horizontal: 8),
    radio: 26.0,
    fondo: ColorRef.token('surface', alpha: 0.80),
    blurSigma: 18.0,
    bordeCompleto: BordeLadoSpec(ancho: 1.0, color: ColorRef.token('p-shade', alpha: 0.10)),
  ),
);
