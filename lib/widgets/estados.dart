import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../core/theme.dart';
import 'forma_g.dart';

/// Estados comunes de una pantalla que carga datos: cargando, error y vacío.
/// Antes cada pantalla resolvía estos casos a su manera (a veces mostrando
/// el texto crudo de la excepción, o "No se pudo conectar al servidor"
/// aunque la app ya es local).

class EstadoCargando extends StatelessWidget {
  const EstadoCargando({super.key});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        label: 'Cargando',
        child: CircularProgressIndicator(color: Theme.of(context).colorScheme.primary),
      ),
    );
  }
}

class EstadoError extends StatelessWidget {
  final Object? error;
  final VoidCallback? onReintentar;
  final String mensaje;

  const EstadoError({
    super.key,
    this.error,
    this.onReintentar,
    this.mensaje = 'No pudimos cargar tus datos',
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppTheme.espacioXl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(AppTheme.espacioLg),
              decoration: BoxDecoration(color: AppTheme.danger.withAlpha(20), shape: BoxShape.circle),
              child: Icon(Icons.error_outline_rounded, color: AppTheme.danger, size: 40),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            Text(mensaje, style: AppTheme.tituloSeccion, textAlign: TextAlign.center),
            // El detalle técnico solo en desarrollo; al usuario no le sirve.
            if (kDebugMode && error != null) ...[
              const SizedBox(height: AppTheme.espacioSm),
              Text('$error', style: AppTheme.cuerpoSecundario, textAlign: TextAlign.center),
            ],
            if (onReintentar != null) ...[
              const SizedBox(height: AppTheme.espacioXl),
              ElevatedButton.icon(
                onPressed: onReintentar,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Reintentar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class EstadoVacio extends StatelessWidget {
  final IconData icono;
  final String mensaje;
  final String? accionLabel;
  final VoidCallback? onAccion;

  const EstadoVacio({
    super.key,
    this.icono = Icons.inbox_rounded,
    required this.mensaje,
    this.accionLabel,
    this.onAccion,
  });

  @override
  Widget build(BuildContext context) {
    // Estado vacío como `.empty` del tablero: tarjeta con la forma del sistema
    // (borde discontinuo por defecto; sólido en `e`).
    return Center(
      child: SizedBox(
        width: double.infinity,
        child: FormaCaja(
          clave: 'empty',
          fondo: AppTheme.bgCard,
          radio: AppTheme.radiusLg,
          bordeAncho: 1,
          bordeColor: AppTheme.borderStrong,
          padding: const EdgeInsets.all(AppTheme.espacioXl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
            Icon(icono, color: AppTheme.textMuted, size: 52),
            const SizedBox(height: AppTheme.espacioMd),
            Text(mensaje, style: AppTheme.cuerpoSecundario, textAlign: TextAlign.center),
            if (accionLabel != null && onAccion != null) ...[
              const SizedBox(height: AppTheme.espacioLg),
              OutlinedButton.icon(
                onPressed: onAccion,
                icon: const Icon(Icons.add_rounded),
                label: Text(accionLabel!),
              ),
            ],
          ],
          ),
        ),
      ),
    );
  }
}
