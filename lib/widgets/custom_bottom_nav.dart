import 'package:flutter/material.dart';
import '../core/design_tokens_modelo.dart';
import '../core/theme.dart';

/// Navbar personalizado con 4 tabs + FAB central elevado.
/// El índice 2 es el FAB; al tocarlo dispara [onFabTap] en lugar de navegar.
///
/// La forma sigue al sistema activo (`.tabbar` del tablero): barra a todo el
/// ancho con borde superior, o cápsula flotante con margen (I, L, N).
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
    final nav = AppTheme.nav;
    final contenido = SizedBox(
      height: 64,
      child: Row(
        children: List.generate(_items.length, (i) {
          if (i == 2) return _buildFab();
          return _buildTab(i);
        }),
      ),
    );
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.0)),
      child: nav.pildora
          ? SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: _superficie(nav, contenido, radio: nav.radioPildora, padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
              ),
            )
          : _superficie(
              nav,
              SafeArea(top: false, child: contenido),
              radio: 0,
              padding: EdgeInsets.zero,
            ),
    );
  }

  /// Fondo, borde y sombra de la barra según [nav].
  Widget _superficie(NavEstilo nav, Widget hijo, {required double radio, required EdgeInsetsGeometry padding}) {
    final Color fondo;
    if (nav.fondoTinta) {
      fondo = AppTheme.heroBg;
    } else if (nav.translucido) {
      fondo = AppTheme.bgCard.withAlpha(214);
    } else {
      fondo = AppTheme.bgCard;
    }
    final colorBorde = nav.bordeFuerte ? AppTheme.borderStrong : AppTheme.borderSoft;
    final BoxBorder borde = nav.pildora
        ? Border.all(color: nav.bordeFuerte ? AppTheme.borderStrong : AppTheme.borderLight, width: nav.borde)
        : Border(top: BorderSide(color: colorBorde, width: nav.borde));
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: fondo,
        border: borde,
        borderRadius: nav.pildora ? BorderRadius.circular(radio) : null,
        boxShadow: nav.pildora
            ? [BoxShadow(color: AppTheme.sombra(40), blurRadius: 24, offset: const Offset(0, 10))]
            : [BoxShadow(color: AppTheme.sombra(10), blurRadius: 16, offset: const Offset(0, -4))],
      ),
      child: hijo,
    );
  }

  Widget _buildTab(int index) {
    // Mapeo de index real → index de pantalla (saltamos el 2 del FAB)
    final screenIndex = index < 2 ? index : index - 1;
    final isActive = currentIndex == screenIndex;
    final item = _items[index];
    final nav = AppTheme.nav;
    // En la barra de tinta (N) el activo va en el color del héroe.
    final colorActivo = nav.fondoTinta ? AppTheme.heroFg : AppTheme.primary;
    final colorActivoTexto = nav.fondoTinta ? AppTheme.heroFg : AppTheme.primaryTexto;
    final colorInactivo = nav.fondoTinta ? AppTheme.heroMuted : AppTheme.textMuted;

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
                color: isActive ? colorActivo : colorInactivo,
              ),
              const SizedBox(height: 3),
              Text(
                item.label,
                // Una sola línea: en la cápsula (pestañas más estrechas) un rótulo
                // que salta de línea desborda la altura fija de 64.
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.2,
                  // Texto: mandarina profunda para pasar 4,5:1 sobre blanco.
                  color: isActive ? colorActivoTexto : colorInactivo,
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
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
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
