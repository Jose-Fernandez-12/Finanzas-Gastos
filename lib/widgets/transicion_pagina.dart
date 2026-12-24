import 'package:flutter/cupertino.dart';

import 'forma_g.dart';

/// Deslizamiento lateral de iOS con la página nueva sobre su propio fondo.
///
/// El fondo de la app (`FondoRaiz`) se pinta una sola vez detrás del Navigator y
/// todas las pantallas usan `Scaffold(backgroundColor: transparent)`. Con la
/// transición de Cupertino tal cual, la página que entra era transparente y se
/// veía la anterior a través de ella: textos y tarjetas de las dos pantallas
/// cruzados durante la animación. Aquí cada ruta lleva el fondo debajo, así que
/// tapa por completo a la que queda detrás.
class TransicionPaginaOpaca extends PageTransitionsBuilder {
  const TransicionPaginaOpaca();

  static const _cupertino = CupertinoPageTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    return _cupertino.buildTransitions<T>(
      route,
      context,
      animation,
      secondaryAnimation,
      // La primera ruta ya está sobre el FondoRaiz de MaterialApp.builder.
      route.isFirst ? child : FondoRaiz(child: child),
    );
  }
}
