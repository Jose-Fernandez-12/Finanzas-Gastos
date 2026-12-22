import 'package:flutter/material.dart';
import '../core/theme.dart';

/// Navbar personalizado con 4 tabs + FAB central elevado.
/// El índice 2 es el FAB; al tocarlo dispara [onFabTap] en lugar de navegar.
class CustomBottomNav extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTabSelected;
  final VoidCallback onFabTap;

  const CustomBottomNav({
    super.key,
    required this.currentIndex,
    required this.onTabSelected,
    required this.onFabTap,
  });

  static const _items = [
    _NavItem(icon: Icons.home_rounded,        label: 'Inicio'),
    _NavItem(icon: Icons.swap_horiz_rounded,  label: 'Movimientos'),
    _NavItem(icon: null,                       label: 'Agregar'),   // FAB — index 2
    _NavItem(icon: Icons.credit_card_rounded,  label: 'Finanzas'),
    _NavItem(icon: Icons.more_horiz_rounded,   label: 'Más'),
  ];

  @override
  Widget build(BuildContext context) {
    // La barra tiene altura fija (64): con texto de sistema muy grande los
    // rótulos se desbordan. Limitamos la escala solo dentro de la barra.
    final mq = MediaQuery.of(context);
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.0)),
      child: Container(
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        border: Border(top: BorderSide(color: AppTheme.borderSoft)),
        boxShadow: [
          BoxShadow(
            color: AppTheme.sombra(10),
            blurRadius: 16,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: List.generate(_items.length, (i) {
              if (i == 2) return _buildFab();
              return _buildTab(i);
            }),
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildTab(int index) {
    // Mapeo de index real → index de pantalla (saltamos el 2 del FAB)
    final screenIndex = index < 2 ? index : index - 1;
    final isActive = currentIndex == screenIndex;
    final item = _items[index];

    return Expanded(
      child: Semantics(
        button: true,
        selected: isActive,
        label: item.label,
        excludeSemantics: true,
        child: GestureDetector(
        onTap: () => onTabSelected(screenIndex),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                item.icon,
                size: 22,
                color: isActive ? AppTheme.primary : AppTheme.textMuted,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  // Texto: mandarina profunda para pasar 4,5:1 sobre blanco.
                  color: isActive ? AppTheme.primaryTexto : AppTheme.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildFab() {
    return Expanded(
      child: Semantics(
        button: true,
        label: 'Agregar movimiento',
        excludeSemantics: true,
        child: GestureDetector(
        onTap: onFabTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // FAB elevado — se sale 18px hacia arriba
            // Forma y elevación del sistema activo (fabRadius null = círculo; fabLift negativo = subida).
            Transform.translate(
              offset: Offset(0, AppTheme.fabLift),
              child: Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: AppTheme.heroGradient,
                  shape: AppTheme.fabRadius == null ? BoxShape.circle : BoxShape.rectangle,
                  borderRadius: AppTheme.fabRadius == null ? null : BorderRadius.circular(AppTheme.fabRadius!),
                  boxShadow: AppTheme.fabShadow,
                ),
                child: Icon(Icons.add_rounded, color: AppTheme.onPrimary, size: 26),
              ),
            ),
            // La etiqueta conserva la distancia al icono (en G: -10 y -8).
            Transform.translate(
              offset: Offset(0, AppTheme.fabLift + 2),
              child: Text(
                'Agregar',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  color: AppTheme.primaryTexto,
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

class _NavItem {
  final IconData? icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}
