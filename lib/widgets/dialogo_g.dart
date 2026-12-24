import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'forma_g.dart';
import 'modal_g.dart';

/// Diálogo centrado de G (`.sheet--dialog` del tablero): icono de 48 px,
/// título, texto o contenido opcional y acciones. Sigue la forma del sistema activo.
class GDialogo extends StatelessWidget {
  final IconData icono;
  final bool peligro;
  final String titulo;
  final String? detalle;
  final Widget? contenido;
  final String? textoSecundario;
  final String textoPrincipal;
  final VoidCallback? onSecundario;
  final VoidCallback? onPrincipal;
  final Color? colorPrincipal;

  const GDialogo({
    super.key,
    required this.icono,
    required this.titulo,
    this.textoSecundario,
    required this.textoPrincipal,
    this.onSecundario,
    required this.onPrincipal,
    this.peligro = false,
    this.detalle,
    this.contenido,
    this.colorPrincipal,
  });

  @override
  Widget build(BuildContext context) {
    final color = peligro ? AppTheme.negColor : AppTheme.warnColor;
    final fondo = peligro ? AppTheme.negSoft : AppTheme.warnSoft;
    return FormaCaja(
      clave: 'sheet',
      fondo: AppTheme.bgCard,
      radio: AppTheme.radiusLg,
      bordeAncho: AppTheme.bordeTarjeta,
      bordeColor: AppTheme.borderLight,
      padding: const EdgeInsets.all(AppTheme.espacioXl),
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
                  child: Icon(icono, color: color, size: 24),
                ),
              ),
              const SizedBox(height: AppTheme.espacioMd),
              Text(titulo, style: AppTheme.titulo),
              if (detalle != null) ...[
                const SizedBox(height: AppTheme.espacioXs),
                Text(detalle!, style: AppTheme.cuerpoSecundario),
              ],
              if (contenido != null) ...[
                const SizedBox(height: AppTheme.espacioMd),
                contenido!,
              ],
              const SizedBox(height: AppTheme.espacioLg),
              if (textoSecundario != null)
                GAcciones(
                  textoSecundario: textoSecundario!,
                  onSecundario: onSecundario,
                  textoPrincipal: textoPrincipal,
                  onPrincipal: onPrincipal,
                  colorPrincipal: colorPrincipal ?? (peligro ? AppTheme.negColor : null),
                )
              else
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: onPrincipal,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: colorPrincipal ?? (peligro ? AppTheme.negColor : AppTheme.primary),
                      foregroundColor: AppTheme.onPrimary,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
                    ),
                    child: Text(textoPrincipal),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Muestra un [GDialogo] centrado con fondo transparente.
Future<T?> mostrarGDialogo<T>(
  BuildContext context, {
  required IconData icono,
  required String titulo,
  String? detalle,
  Widget? contenido,
  String? textoSecundario,
  required String textoPrincipal,
  VoidCallback? onSecundario,
  required VoidCallback? onPrincipal,
  bool peligro = false,
  Color? colorPrincipal,
}) {
  return showDialog<T>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
      child: GDialogo(
        icono: icono,
        peligro: peligro,
        titulo: titulo,
        detalle: detalle,
        contenido: contenido,
        textoSecundario: textoSecundario,
        textoPrincipal: textoPrincipal,
        onSecundario: onSecundario ?? () => Navigator.pop(ctx),
        onPrincipal: onPrincipal,
        colorPrincipal: colorPrincipal,
      ),
    ),
  );
}

/// Diálogo simple de error/aviso con botón Aceptar.
Future<void> mostrarErrorG(BuildContext context, String mensaje, {String titulo = 'Error'}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
      child: GDialogo(
        icono: Icons.error_outline_rounded,
        peligro: true,
        titulo: titulo,
        detalle: mensaje,
        textoPrincipal: 'Aceptar',
        onPrincipal: () => Navigator.pop(ctx),
      ),
    ),
  );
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
