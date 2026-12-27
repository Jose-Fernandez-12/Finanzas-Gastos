import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Encabezado de sección con acción opcional ("Ver todo").
///
/// Antes había tres copias idénticas privadas (Inicio, Finanzas y Más).
class SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const SectionHeader({
    super.key,
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: AppTheme.tituloSeccion),
          ),
          if (actionLabel != null)
            Semantics(
              button: true,
              label: '$actionLabel de $title',
              excludeSemantics: true,
              child: GestureDetector(
                onTap: onAction,
                behavior: HitTestBehavior.opaque,
                child: Text(actionLabel!, style: AppTheme.accionSeccion),
              ),
            ),
        ],
      ),
    );
  }
}
