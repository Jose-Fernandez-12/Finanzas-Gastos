import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// FORMA DEL SISTEMA: superficies, fondo de app y trazos del tablero.
// Aplica las reglas de `design_overrides_datos.dart` (fuente: CSS del tablero).
// ─────────────────────────────────────────────────────────────────────────────

/// Caja con la forma del sistema activo para un componente concreto.
///
/// - [clave]: componente en el mapa de overrides (`card`, `list`, `hero`, `notice`,
///   `empty`, `sheet`, `cc`, `fab`, `input`, `money`, `chip`, `bar`, `pill`…).
/// - [fondo] y [radio]: valores base del componente, antes del override.
/// - [bordeAncho] / [bordeColor]: borde base (uniforme).
/// - [sombrasBase]: sombra base (`--shadow-card`, etc.) si el override no la reemplaza.
/// - [tarjeta]: color propio de la tarjeta de crédito (`c` en las reglas).
class FormaCaja extends StatelessWidget {
  final String clave;
  final Widget child;
  final Color fondo;
  final double radio;
  final double bordeAncho;
  final Color bordeColor;
  final List<BoxShadow> sombrasBase;
  final EdgeInsetsGeometry? padding;
  final Color? tarjeta;

  /// Radio solo en las esquinas superiores (hojas inferiores).
  final bool superiorSolo;

  const FormaCaja({
    super.key,
    required this.clave,
    required this.child,
    required this.fondo,
    required this.radio,
    this.bordeAncho = 0,
    this.bordeColor = const Color(0x00000000),
    this.sombrasBase = const [],
    this.padding,
    this.tarjeta,
    this.superiorSolo = false,
  });

  @override
  Widget build(BuildContext context) {
    final spec = FormaSistema.superficie(clave);
    final r = spec?.radio ?? radio;
    final colorFondo = spec?.fondo != null ? FormaSistema.color(spec!.fondo!, tarjeta: tarjeta) : fondo;
    final ancho = spec?.bordeAncho ?? bordeAncho;
    final colorBorde = spec?.bordeColor != null
        ? FormaSistema.color(spec!.bordeColor!, tarjeta: tarjeta)
        : bordeColor;
    final discontinuo = spec?.bordeEstilo == EstiloBorde.discontinuo;

    // Sombras exteriores: el override reemplaza; `[]` = ninguna; null = hereda la base.
    final List<BoxShadow> sombras;
    final List<SombraSpec> interiores;
    if (spec?.sombras != null) {
      sombras = FormaSistema.sombras(spec!.sombras!, tarjeta: tarjeta);
      interiores = FormaSistema.interiores(spec.sombras!);
    } else {
      sombras = sombrasBase;
      interiores = clave == 'card' ? FormaSistema.interiores(FormaSistema.sombraCard) : const [];
    }

    Widget contenido = child;
    if (padding != null) contenido = Padding(padding: padding!, child: contenido);

    // Capas de fondo (degradados, puntos, cuadrícula) bajo el contenido.
    final capas = spec?.capasFondo ?? const <CapaFondo>[];
    final pintorCapas = capas.isEmpty
        ? null
        : CapasPainter(capas: capas, tarjeta: tarjeta);
    final tieneDegradadoLineal = capas.any((c) => c is LinearGradientSpec);
    final degradado = tieneDegradadoLineal ? capas.whereType<LinearGradientSpec>().first : null;

    // Bordes: uniforme (sólido o discontinuo), lados concretos y sombras interiores.
    final bordeArriba = spec?.bordeArriba;
    final bordeAbajo = spec?.bordeAbajo;
    final bordeUniforme = ancho > 0 && !(spec?.sinBordeBase ?? false) && !(spec?.bordeSoloArriba ?? false) && !(spec?.bordeSoloAbajo ?? false);
    final pintorBorde = (bordeUniforme || bordeArriba != null || bordeAbajo != null || interiores.isNotEmpty)
        ? BordePainter(
            radio: r,
            ancho: bordeUniforme ? ancho : 0,
            color: colorBorde,
            discontinuo: discontinuo,
            arriba: bordeArriba,
            abajo: bordeAbajo,
            interiores: interiores,
            tarjeta: tarjeta,
          )
        : null;

    // `blurSigma` marca las superficies de cristal, pero no se desenfoca en vivo:
    // detrás solo está el degradado de FondoRaiz, ya difuso, y un BackdropFilter por
    // tarjeta obligaba a la GPU a releer la pantalla en cada fotograma.
    final cristal = (spec?.blurSigma ?? 0) > 0;
    final Widget interior = Container(
      decoration: BoxDecoration(
        color: degradado == null ? colorFondo : null,
        gradient: degradado == null
            ? null
            : LinearGradient(
                begin: _alineacion(degradado.anguloGrados, inicio: true),
                end: _alineacion(degradado.anguloGrados, inicio: false),
                colors: [
                  FormaSistema.color(degradado.inicio, tarjeta: tarjeta),
                  FormaSistema.color(degradado.fin, tarjeta: tarjeta),
                ],
              ),
      ),
      child: CustomPaint(
        painter: pintorCapas,
        foregroundPainter: pintorBorde,
        child: contenido,
      ),
    );

    final BorderRadius radioBorde =
        superiorSolo ? BorderRadius.vertical(top: Radius.circular(r)) : BorderRadius.circular(r);
    final recortado = ClipRRect(borderRadius: radioBorde, child: interior);
    // Cristal: la sombra solo se pinta por fuera (como `box-shadow` en CSS).
    // Flutter la pinta también debajo, y a través del cristal se vería una mancha.
    if (cristal) {
      return CustomPaint(
        painter: SombraExterior(radio: radioBorde, sombras: sombras),
        child: recortado,
      );
    }
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radioBorde,
        boxShadow: sombras,
      ),
      child: recortado,
    );
  }
}

/// Sombra de una caja translúcida: recorta el interior para que no se transparente.
class SombraExterior extends CustomPainter {
  final BorderRadius radio;
  final List<BoxShadow> sombras;
  const SombraExterior({required this.radio, required this.sombras});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || sombras.isEmpty) return;
    final caja = radio.toRRect(Offset.zero & size);
    final alcance = sombras.map((s) => s.blurRadius * 2 + s.spreadRadius.abs() + s.offset.distance).reduce(math.max);
    canvas.save();
    canvas.clipPath(Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & size).inflate(alcance))
      ..addRRect(caja));
    for (final s in sombras) {
      canvas.drawRRect(caja.shift(s.offset).inflate(s.spreadRadius), s.toPaint());
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant SombraExterior old) => old.radio != radio || !listEquals(old.sombras, sombras);
}

/// Alineación de inicio/fin de un degradado lineal CSS con ángulo `grados`.
Alignment _alineacion(double grados, {required bool inicio}) {
  final rad = grados * math.pi / 180.0;
  final x = math.sin(rad);
  final y = -math.cos(rad);
  return inicio ? Alignment(-x, -y) : Alignment(x, y);
}

/// Fondo de la app o del área de vistas (`.app` / `.views`) con sus capas.
/// Va en la raíz de `MaterialApp.builder`; las pantallas tienen Scaffold transparente.
class FondoRaiz extends StatelessWidget {
  final Widget child;
  const FondoRaiz({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final overrides = FormaSistema.activa;
    final fondo = overrides?.fondoApp;
    final base = fondo == null
        ? AppTheme.bgCanvas
        : FormaSistema.color(ColorRef.token(fondo.baseToken));
    // Franja de la barra de estado: el contenido que hace scroll no se ve por debajo de la hora y los iconos.
    final arriba = MediaQuery.paddingOf(context).top;
    // Capa propia: el fondo no se vuelve a pintar cuando cambia el contenido.
    final lienzo = RepaintBoundary(
      child: CustomPaint(
        painter: CapasPainter(capas: fondo?.capas ?? const [], base: base),
        size: Size.infinite,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        lienzo,
        child,
        if (arriba > 0)
          // El mismo fondo recortado, no un color plano: si no, los halos se cortan en seco.
          IgnorePointer(child: ClipRect(clipper: _FranjaSuperior(arriba), child: lienzo)),
      ],
    );
  }
}

/// Recorta a los primeros [alto] píxeles.
class _FranjaSuperior extends CustomClipper<Rect> {
  final double alto;
  const _FranjaSuperior(this.alto);

  @override
  Rect getClip(Size size) => Rect.fromLTWH(0, 0, size.width, alto);

  @override
  bool shouldReclip(covariant _FranjaSuperior old) => old.alto != alto;
}

/// Pinta capas de fondo: degradados radiales, puntos y cuadrícula.
class CapasPainter extends CustomPainter {
  final List<CapaFondo> capas;
  final Color? tarjeta;

  /// Color plano bajo las capas (solo el fondo de la app).
  final Color? base;

  /// Tema con el que se creó: las capas son `const` y nombran tokens, así que al
  /// cambiar de paleta o de modo son la misma instancia con otros colores.
  final int _tema = Object.hash(AppTheme.paleta.id, AppTheme.sistema.id, AppTheme.oscuro);

  CapasPainter({required this.capas, this.tarjeta, this.base});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    if (base != null) canvas.drawRect(rect, Paint()..color = base!);
    for (final capa in capas) {
      switch (capa) {
        case RadialGradientSpec():
          _radial(canvas, size, rect, capa);
        case LinearGradientSpec():
          break; // se pinta como Decoration en FormaCaja
        case PuntosSpec():
          _puntos(canvas, size, capa);
        case CuadriculaSpec():
          _cuadricula(canvas, size, capa);
      }
    }
  }

  /// `radial-gradient(circle at cx% cy%, color alpha, transparent radioParada%)`.
  /// El radio CSS (farthest-corner) se toma como porcentaje de la distancia al
  /// vértice más lejano desde el centro.
  void _radial(Canvas canvas, Size size, Rect rect, RadialGradientSpec s) {
    final cx = s.cx * size.width;
    final cy = s.cy * size.height;
    final esquinas = [
      Offset(0, 0),
      Offset(size.width, 0),
      Offset(0, size.height),
      Offset(size.width, size.height),
    ];
    final lejos = esquinas.map((e) => (e - Offset(cx, cy)).distance).reduce(math.max);
    final radioPx = lejos * s.radioParada;
    final corto = size.shortestSide;
    final color = FormaSistema.color(ColorRef.token(s.tokenColor, alpha: s.alpha), tarjeta: tarjeta);
    final grad = RadialGradient(
      center: Alignment(s.cx * 2 - 1, s.cy * 2 - 1),
      radius: radioPx / corto,
      colors: [color, color.withAlpha(0)],
    );
    canvas.drawRect(rect, Paint()..shader = grad.createShader(rect));
  }

  void _puntos(Canvas canvas, Size size, PuntosSpec s) {
    final color = FormaSistema.color(ColorRef.token(s.colorToken, alpha: s.alpha), tarjeta: tarjeta);
    final paint = Paint()..color = color;
    final sep = s.separacion;
    for (double y = sep / 2; y < size.height; y += sep) {
      for (double x = sep / 2; x < size.width; x += sep) {
        canvas.drawCircle(Offset(x, y), s.radio, paint);
      }
    }
  }

  void _cuadricula(Canvas canvas, Size size, CuadriculaSpec s) {
    final color = FormaSistema.color(ColorRef.token(s.colorToken, alpha: s.alpha), tarjeta: tarjeta);
    final paint = Paint()
      ..color = color
      ..strokeWidth = s.grosorLinea;
    final sep = s.separacion;
    for (double x = 0; x < size.width; x += sep) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = 0; y < size.height; y += sep) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CapasPainter old) => 
      old.capas != capas || old.tarjeta != tarjeta || old.base != base || old._tema != _tema;
}

/// Bordes del componente: uniforme (sólido o discontinuo), línea superior/inferior
/// y sombras interiores (`inset`), todo sobre el contenido recortado.
class BordePainter extends CustomPainter {
  final double radio;
  final double ancho;
  final Color color;
  final bool discontinuo;
  final BordeLadoSpec? arriba;
  final BordeLadoSpec? abajo;
  final List<SombraSpec> interiores;
  final Color? tarjeta;

  const BordePainter({
    required this.radio,
    required this.ancho,
    required this.color,
    this.discontinuo = false,
    this.arriba,
    this.abajo,
    this.interiores = const [],
    this.tarjeta,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (ancho > 0) {
      final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(ancho / 2, ancho / 2, size.width - ancho, size.height - ancho),
        Radius.circular(math.max(0, radio - ancho / 2)),
      );
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = ancho;
      if (discontinuo) {
        _trazoPunteado(canvas, rr, paint);
      } else {
        canvas.drawRRect(rr, paint);
      }
    }
    if (arriba != null) {
      final c = arriba!.color == null ? color : FormaSistema.color(arriba!.color!, tarjeta: tarjeta);
      if (arriba!.estilo == EstiloBorde.discontinuo) {
        _lineaDiscontinua(canvas, size.width, arriba!.ancho / 2, arriba!.ancho, c);
      } else {
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width, arriba!.ancho), Paint()..color = c);
      }
    }
    if (abajo != null) {
      final c = abajo!.color == null ? color : FormaSistema.color(abajo!.color!, tarjeta: tarjeta);
      if (abajo!.estilo == EstiloBorde.discontinuo) {
        _lineaDiscontinua(canvas, size.width, size.height - abajo!.ancho / 2, abajo!.ancho, c);
      } else {
        canvas.drawRect(Rect.fromLTWH(0, size.height - abajo!.ancho, size.width, abajo!.ancho), Paint()..color = c);
      }
    }
    // Sombras interiores sin blur: `inset dx dy 0 spread color` ≈ franja interior.
    for (final s in interiores) {
      final c = FormaSistema.color(s.color, tarjeta: tarjeta);
      if (s.spread > 0 && s.dx == 0 && s.dy == 0) {
        // inset 0 0 0 Npx: anillo interior de N px.
        final rr = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radio));
        canvas.drawDRRect(
          rr,
          rr.deflate(s.spread),
          Paint()..color = c,
        );
      } else if (s.dy > 0) {
        // inset 0 Npx 0: brillo/línea superior.
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width, s.dy), Paint()..color = c);
      } else if (s.dy < 0) {
        canvas.drawRect(Rect.fromLTWH(0, size.height + s.dy, size.width, -s.dy), Paint()..color = c);
      }
    }
  }

  void _lineaDiscontinua(Canvas canvas, double anchoTotal, double y, double grosor, Color c) {
    final paint = Paint()
      ..color = c
      ..strokeWidth = grosor;
    double x = 0;
    while (x < anchoTotal) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + 5, anchoTotal), y), paint);
      x += 9;
    }
  }

  /// Trazo discontinuo sobre el contorno redondeado (sustituye `border-style: dashed`).
  void _trazoPunteado(Canvas canvas, RRect rr, Paint paint) {
    final path = Path()..addRRect(rr);
    const guion = 4.0;
    const hueco = 3.0;
    for (final metrica in path.computeMetrics()) {
      double d = 0;
      while (d < metrica.length) {
        final fin = math.min(d + guion, metrica.length);
        canvas.drawPath(metrica.extractPath(d, fin), paint);
        d += guion + hueco;
      }
    }
  }

  @override
  bool shouldRepaint(covariant BordePainter old) =>
      old.radio != radio ||
      old.ancho != ancho ||
      old.color != color ||
      old.discontinuo != discontinuo ||
      old.arriba != arriba ||
      old.abajo != abajo ||
      old.interiores != interiores;
}

/// Línea horizontal discontinua (`.li + .li` / `.kv + .kv` en `o`).
class SeparadorDiscontinuo extends StatelessWidget {
  final Color color;
  final double grosor;
  const SeparadorDiscontinuo({super.key, required this.color, this.grosor = 1});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: grosor,
        width: double.infinity,
        child: CustomPaint(painter: _LineaPunteada(color: color, grosor: grosor)),
      );
}

class _LineaPunteada extends CustomPainter {
  final Color color;
  final double grosor;
  const _LineaPunteada({required this.color, required this.grosor});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = grosor;
    double x = 0;
    while (x < size.width) {
      canvas.drawLine(Offset(x, size.height / 2), Offset(math.min(x + 4, size.width), size.height / 2), paint);
      x += 7;
    }
  }

  @override
  bool shouldRepaint(covariant _LineaPunteada old) => old.color != color || old.grosor != grosor;
}
