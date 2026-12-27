import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';
import 'forma_g.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MODALES de G (`.sheet`, `.field`, `.money`, `.actions` del tablero).
// Solo tokens de AppTheme: sin colores ni radios literales.
// ─────────────────────────────────────────────────────────────────────────────

/// Hoja inferior de G: asa, título (`.sheet-head`) y contenido. Las esquinas
/// superiores usan el radio de hoja del sistema (`--r-sheet`).
class GHoja extends StatelessWidget {
  final String titulo;
  final Widget child;

  const GHoja({super.key, required this.titulo, required this.child});

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.of(context).viewInsets.bottom;
    return FormaCaja(
      clave: 'sheet',
      fondo: AppTheme.bgCard,
      radio: AppTheme.radiusSheet,
      superiorSolo: true,
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            AppTheme.espacioXl,
            AppTheme.espacioSm,
            AppTheme.espacioXl,
            AppTheme.espacioLg + teclado,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.borderStrong,
                    borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  ),
                ),
              ),
              const SizedBox(height: AppTheme.espacioMd),
              Row(
                children: [
                  Expanded(child: Text(titulo, style: AppTheme.titulo)),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: Icon(Icons.close_rounded, color: AppTheme.textSecondary),
                  ),
                ],
              ),
              const SizedBox(height: AppTheme.espacioSm),
              child,
            ],
          ),
        ),
      ),
    );
  }
}

/// Campo con etiqueta encima (`.field > label`). «· obligatorio» en tono muted.
class GCampo extends StatelessWidget {
  final String etiqueta;
  final bool obligatorio;
  final Widget child;

  const GCampo({super.key, required this.etiqueta, required this.child, this.obligatorio = false});

  @override
  Widget build(BuildContext context) {
    final base = AppTheme.cuerpoSecundario.copyWith(fontWeight: FontWeight.w600, color: AppTheme.textSecondary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(TextSpan(children: [
          TextSpan(text: etiqueta, style: base),
          if (obligatorio)
            TextSpan(
              text: ' · obligatorio',
              style: base.copyWith(fontWeight: FontWeight.w500, color: AppTheme.textMuted),
            ),
        ])),
        const SizedBox(height: AppTheme.espacioXs + 2),
        child,
      ],
    );
  }
}

/// Decoración de campos de G (`.input`) e importes (`.money`).
class GEntrada {
  GEntrada._();

  /// Relleno del campo: `--input-bg` de la paleta (`.input` del tablero).
  static Color get _relleno => FormaSistema.color(const ColorRef.token('input-bg'));

  /// Foco: `--accent-line` (`.input:focus` del tablero).
  static Color get _foco => FormaSistema.color(const ColorRef.token('accent-line'));

  static InputDecoration texto({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppTheme.textMuted),
        filled: true,
        fillColor: _relleno,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg - 2, vertical: 14),
        border: _borde(AppTheme.borderStrong),
        enabledBorder: _borde(AppTheme.borderStrong),
        focusedBorder: _borde(_foco, ancho: 2),
        errorBorder: _borde(AppTheme.negColor),
        focusedErrorBorder: _borde(AppTheme.negColor, ancho: 2),
        errorStyle: TextStyle(color: AppTheme.negColor),
      );

  /// Importe grande con prefijo de moneda (`.money`).
  static InputDecoration importe({String? hint}) => texto(hint: hint).copyWith(
        prefixText: '\$ ',
        prefixStyle: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 24),
        contentPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg - 2, vertical: AppTheme.espacioMd),
      );

  static OutlineInputBorder _borde(Color c, {double ancho = 1}) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        borderSide: BorderSide(color: c, width: ancho),
      );
}

/// Fila de acciones de G (`.actions`: 1fr 1.4fr). El principal va en el acento.
class GAcciones extends StatelessWidget {
  final String textoSecundario;
  final VoidCallback? onSecundario;
  final String textoPrincipal;
  final VoidCallback? onPrincipal;
  final bool cargando;
  final Color? colorPrincipal;

  const GAcciones({
    super.key,
    required this.textoSecundario,
    required this.onSecundario,
    required this.textoPrincipal,
    required this.onPrincipal,
    this.cargando = false,
    this.colorPrincipal,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 10,
          child: OutlinedButton(
            onPressed: onSecundario,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              foregroundColor: AppTheme.textPrimary,
              side: BorderSide(color: AppTheme.borderStrong),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
            ),
            child: Text(textoSecundario, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
        const SizedBox(width: AppTheme.espacioMd),
        Expanded(
          flex: 14,
          child: FilledButton(
            onPressed: cargando ? null : onPrincipal,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              backgroundColor: colorPrincipal ?? AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
            ),
            child: cargando
                ? SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary),
                  )
                : Text(textoPrincipal, style: const TextStyle(fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}
