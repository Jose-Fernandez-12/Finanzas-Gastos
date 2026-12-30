import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SUPERFICIES DE VIDRIO: cajas, fondo de la app y trazos, según las reglas de
// `design_overrides_datos.dart`.
// ─────────────────────────────────────────────────────────────────────────────

/// Caja con la superficie de un componente concreto.
///
/// - [clave]: componente en las reglas (`card`, `list`, `hero`, `notice`, `sheet`, `cc`…).
/// - [fondo], [bordeAncho] / [bordeColor] y [sombrasBase]: valores base, si la regla
///   no los reemplaza.
class FormaCaja extends StatelessWidget {
  final String clave;
  final Widget child;
  final Color fondo;
  final double radio;
  final double bordeAncho;
  final Color bordeColor;
  final List<BoxShadow> sombrasBase;
  final EdgeInsetsGeometry? padding;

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
    this.superiorSolo = false,
  });

  @override
  Widget build(BuildContext context) {
    final spec = FormaSistema.superficie(clave);
    final colorFondo = spec?.fondo != null ? FormaSistema.color(spec!.fondo!) : fondo;
    final colorBorde = spec?.bordeColor != null ? FormaSistema.color(spec!.bordeColor!) : bordeColor;

    // Sombras exteriores: el override reemplaza; `[]` = ninguna; null = hereda la base.
    final List<BoxShadow> sombras;
    final List<SombraSpec> interiores;
    if (spec?.sombras != null) {
      sombras = FormaSistema.sombras(spec!.sombras!);
      interiores = FormaSistema.interiores(spec.sombras!);
    } else {
      sombras = sombrasBase;
      interiores = clave == 'card' ? FormaSistema.interiores(FormaSistema.sombraCard) : const [];
    }

    Widget contenido = child;
    if (padding != null) contenido = Padding(padding: padding!, child: contenido);

    final degradado = spec?.capasFondo.whereType<LinearGradientSpec>().firstOrNull;

    // Borde uniforme, o solo arriba si la regla lo pide, y sombras interiores.
    final bordeArriba = spec?.bordeArriba;
    final bordeUniforme = bordeAncho > 0 && bordeArriba == null;
    final pintorBorde = (bordeUniforme || bordeArriba != null || interiores.isNotEmpty)
        ? BordePainter(
            radio: radio,
            ancho: bordeUniforme ? bordeAncho : 0,
            color: colorBorde,
            arriba: bordeArriba,
            interiores: interiores,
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
                  FormaSistema.color(degradado.inicio),
                  FormaSistema.color(degradado.fin),
                ],
              ),
      ),
      child: CustomPaint(
        foregroundPainter: pintorBorde,
        child: contenido,
      ),
    );

    final BorderRadius radioBorde =
        superiorSolo ? BorderRadius.vertical(top: Radius.circular(radio)) : BorderRadius.circular(radio);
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

/// Fondo de la app con sus halos.
/// Va en la raíz de `MaterialApp.builder`; las pantallas tienen Scaffold transparente.
class FondoRaiz extends StatelessWidget {
  final Widget child;
  const FondoRaiz({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final fondo = FormaSistema.activa.fondoApp;
    // Franja de la barra de estado: el contenido que hace scroll no se ve por debajo de la hora y los iconos.
    final arriba = MediaQuery.paddingOf(context).top;
    // Capa propia: el fondo no se vuelve a pintar cuando cambia el contenido.
    final lienzo = RepaintBoundary(
      child: CustomPaint(
        painter: CapasPainter(capas: fondo.capas, base: FormaSistema.color(ColorRef.token(fondo.baseToken))),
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

/// Pinta el fondo de la app: color plano y halos radiales.
class CapasPainter extends CustomPainter {
  final List<CapaFondo> capas;

  /// Color plano bajo las capas.
  final Color base;

  /// Tema con el que se creó: las capas son `const` y nombran tokens, así que al
  /// cambiar de paleta o de modo son la misma instancia con otros colores.
  final int _tema = Object.hash(AppTheme.paleta.id, AppTheme.oscuro);

  CapasPainter({required this.capas, required this.base});

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    canvas.drawRect(rect, Paint()..color = base);
    for (final halo in capas.whereType<RadialGradientSpec>()) {
      _radial(canvas, size, rect, halo);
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
    final color = FormaSistema.color(ColorRef.token(s.tokenColor, alpha: s.alpha));
    final grad = RadialGradient(
      center: Alignment(s.cx * 2 - 1, s.cy * 2 - 1),
      radius: radioPx / corto,
      colors: [color, color.withAlpha(0)],
    );
    canvas.drawRect(rect, Paint()..shader = grad.createShader(rect));
  }

  @override
  bool shouldRepaint(covariant CapasPainter old) =>
      old.capas != capas || old.base != base || old._tema != _tema;
}

/// Bordes del componente: uniforme, línea superior
/// y sombras interiores (`inset`), todo sobre el contenido recortado.
class BordePainter extends CustomPainter {
  final double radio;
  final double ancho;
  final Color color;
  final BordeLadoSpec? arriba;
  final List<SombraSpec> interiores;

  const BordePainter({
    required this.radio,
    required this.ancho,
    required this.color,
    this.arriba,
    this.interiores = const [],
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    if (ancho > 0) {
      final rr = RRect.fromRectAndRadius(
        Rect.fromLTWH(ancho / 2, ancho / 2, size.width - ancho, size.height - ancho),
        Radius.circular(math.max(0, radio - ancho / 2)),
      );
      canvas.drawRRect(
        rr,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = ancho,
      );
    }
    if (arriba != null) {
      canvas.drawRect(
        Rect.fromLTWH(0, 0, size.width, arriba!.ancho),
        Paint()..color = FormaSistema.color(arriba!.color),
      );
    }
    // Sombras interiores sin blur: `inset dx dy 0 spread color` ≈ franja interior.
    for (final s in interiores) {
      final c = FormaSistema.color(s.color);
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

  @override
  bool shouldRepaint(covariant BordePainter old) =>
      old.radio != radio ||
      old.ancho != ancho ||
      old.color != color ||
      old.arriba != arriba ||
      old.interiores != interiores;
}
