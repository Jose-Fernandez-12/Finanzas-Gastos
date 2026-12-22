import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'modal_g.dart';

/// Diálogo centrado de G (`.sheet--dialog` del tablero): icono de 48 px,
/// título, texto opcional y acciones. Solo tokens de AppTheme.
class GDialogo extends StatelessWidget {
  final IconData icono;
  final bool peligro;
  final String titulo;
  final String? detalle;
  final String textoSecundario;
  final String textoPrincipal;
  final VoidCallback onSecundario;
  final VoidCallback onPrincipal;

  const GDialogo({
    super.key,
    required this.icono,
    required this.titulo,
    required this.textoSecundario,
    required this.textoPrincipal,
    required this.onSecundario,
    required this.onPrincipal,
    this.peligro = false,
    this.detalle,
  });

  @override
  Widget build(BuildContext context) {
    final color = peligro ? AppTheme.negColor : AppTheme.warnColor;
    final fondo = peligro ? AppTheme.negSoft : AppTheme.warnSoft;
    return Container(
      padding: const EdgeInsets.all(AppTheme.espacioXl),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
            child: Icon(icono, color: color, size: 24),
          ),
          const SizedBox(height: AppTheme.espacioMd),
          Text(titulo, style: AppTheme.titulo),
          if (detalle != null) ...[
            const SizedBox(height: AppTheme.espacioXs),
            Text(detalle!, style: AppTheme.cuerpoSecundario),
          ],
          const SizedBox(height: AppTheme.espacioLg),
          GAcciones(
            textoSecundario: textoSecundario,
            onSecundario: onSecundario,
            textoPrincipal: textoPrincipal,
            onPrincipal: onPrincipal,
            colorPrincipal: peligro ? AppTheme.negColor : null,
          ),
        ],
      ),
    );
  }
}

/// Confirmación de borrado de G. Devuelve true si el usuario confirma.
Future<bool?> mostrarConfirmarBorrado(
  BuildContext context, {
  required String titulo,
  String? detalle,
}) {
  return showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
      child: GDialogo(
        icono: Icons.delete_outline_rounded,
        peligro: true,
        titulo: titulo,
        detalle: detalle,
        textoSecundario: 'Cancelar',
        textoPrincipal: 'Eliminar',
        onSecundario: () => Navigator.pop(ctx, false),
        onPrincipal: () => Navigator.pop(ctx, true),
      ),
    ),
  );
}
