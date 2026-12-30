import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';
import 'forma_g.dart';

/// Navbar personalizado con 4 tabs + FAB central elevado.
/// El índice 2 es el FAB; al tocarlo dispara [onFabTap] en lugar de navegar.
///
/// Es una cápsula flotante de cristal.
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
    final mq = MediaQuery.of(context);
    final barra = FormaSistema.activa.barraInferior;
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
      child: SafeArea(
        top: false,
        child: Padding(padding: barra.margen, child: _superficie(barra, contenido)),
      ),
    );
  }

  /// Fondo y borde de la barra.
  Widget _superficie(BarraInferiorSpec barra, Widget hijo) {
    // Solo el FONDO se recorta a la forma de la barra. Las pestañas y el FAB van
    // encima sin recorte: el FAB elevado sobresale por arriba.
    // Sin desenfoque en vivo: el contenido no pasa por debajo de la barra (ver FormaCaja).
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(barra.radio),
            child: CustomPaint(
              foregroundPainter: BordePainter(
                radio: barra.radio,
                ancho: barra.bordeCompleto.ancho,
                color: FormaSistema.color(barra.bordeCompleto.color),
              ),
              child: ColoredBox(color: FormaSistema.color(barra.fondo)),
            ),
          ),
        ),
        Padding(padding: barra.padding, child: hijo),
      ],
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
                Icon(item.icon, size: 22, color: isActive ? AppTheme.primary : AppTheme.textMuted),
                const SizedBox(height: 3),
                Text(
                  item.label,
                  // Una sola línea: en la cápsula las pestañas son más estrechas.
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.2,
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
              Transform.translate(
                offset: Offset(0, AppTheme.fabLift),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: FormaSistema.sombras(FormaSistema.sombraFab),
                  ),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(gradient: AppTheme.heroGradient, shape: BoxShape.circle),
                    child: Icon(Icons.add_rounded, color: AppTheme.onPrimary, size: 26),
                  ),
                ),
              ),
              // La etiqueta conserva la distancia al icono.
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
