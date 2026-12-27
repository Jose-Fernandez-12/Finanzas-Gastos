import 'package:flutter/widgets.dart';

/// Ejecuta [alIniciar] una sola vez, después del primer frame, si [activo].
///
/// Lo usan las pantallas de lista para abrir su formulario de "nuevo" cuando
/// se llega desde el botón Agregar, en vez de dejar al usuario en la lista.
class AbrirAlIniciar extends StatefulWidget {
  final bool activo;
  final VoidCallback alIniciar;
  final Widget child;

  const AbrirAlIniciar({
    super.key,
    required this.activo,
    required this.alIniciar,
    required this.child,
  });

  @override
  State<AbrirAlIniciar> createState() => _AbrirAlIniciarState();
}

class _AbrirAlIniciarState extends State<AbrirAlIniciar> {
  @override
  void initState() {
    super.initState();
    if (widget.activo) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.alIniciar();
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
