import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Lleva el scroll hasta [child] al abrir la pantalla y lo ilumina un momento.
///
/// Lo usan las listas a las que se llega tocando un movimiento concreto. El hijo
/// debe estar construido: si la lista es perezosa, dale `scrollCacheExtent`.
class ResaltarAlLlegar extends StatefulWidget {
  final bool activo;

  /// Radio si el hijo es una tarjeta: tiene fondo propio y el brillo va encima.
  final double? radioTarjeta;
  final Widget child;

  const ResaltarAlLlegar({super.key, required this.activo, this.radioTarjeta, required this.child});

  @override
  State<ResaltarAlLlegar> createState() => _ResaltarAlLlegarState();
}

class _ResaltarAlLlegarState extends State<ResaltarAlLlegar> with SingleTickerProviderStateMixin {
  late final _brillo = AnimationController(vsync: this, duration: const Duration(milliseconds: 2500));

  @override
  void initState() {
    super.initState();
    if (!widget.activo) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      Scrollable.ensureVisible(context,
          alignment: 0.4, duration: const Duration(milliseconds: 350), curve: Curves.easeOut);
      _brillo.forward();
    });
  }

  @override
  void dispose() {
    _brillo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.activo) return widget.child;
    final radio = widget.radioTarjeta;
    return AnimatedBuilder(
      animation: _brillo,
      builder: (_, child) => DecoratedBox(
        position: radio == null ? DecorationPosition.background : DecorationPosition.foreground,
        decoration: BoxDecoration(
          // Se mantiene encendido al principio y luego se apaga.
          color: AppTheme.primary.withAlpha(
              ((radio == null ? 70 : 40) * (1 - const Interval(0.5, 1).transform(_brillo.value))).round()),
          borderRadius: radio == null ? null : BorderRadius.circular(radio),
        ),
        child: child,
      ),
      child: widget.child,
    );
  }
}
