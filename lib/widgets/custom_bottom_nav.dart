import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';
import 'forma_g.dart';

/// Navbar personalizado con 4 tabs + FAB central elevado.
/// El índice 2 es el FAB; al tocarlo dispara [onFabTap] en lugar de navegar.
///
/// La forma sale de `.tabbar`, `.tab`, `.tab-ic` y `.fab` del tablero (por sistema):
/// barra a todo el ancho con borde superior, o cápsula flotante con margen.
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
    final barra = FormaSistema.activa?.barraInferior ?? const BarraInferiorSpec();
    final contenido = SizedBox(
      height: 64,
      child: Row(
        children: List.generate(_items.length, (i) {
          if (i == 2) return _buildFab();
          return _buildTab(i, barra);
        }),
      ),
    );
    return MediaQuery(
      data: mq.copyWith(textScaler: mq.textScaler.clamp(maxScaleFactor: 1.0)),
      child: barra.esCapsula
          ? SafeArea(
              top: false,
              child: Padding(
                padding: barra.margen ?? const EdgeInsets.fromLTRB(14, 6, 14, 10),
                child: _superficie(barra, contenido,
                    padding: barra.padding ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 6)),
              ),
            )
          : _superficie(barra, SafeArea(top: false, child: contenido), padding: EdgeInsets.zero),
    );
  }

  /// Fondo, borde, sombra y desenfoque de la barra según las reglas del sistema.
  Widget _superficie(BarraInferiorSpec barra, Widget hijo, {required EdgeInsetsGeometry padding}) {
    final fondo = barra.fondo != null
        ? FormaSistema.color(barra.fondo!)
        : (barra.esCapsula ? AppTheme.bgCard : AppTheme.bgCard);
    final radio = barra.radio ?? 0;
    final completo = barra.bordeCompleto;
    final superior = barra.bordeSuperior;
    final sombras = FormaSistema.sombras(barra.sombras);

    // Solo el FONDO (color, borde, desenfoque) se recorta a la forma de la barra.
    // Las pestañas y el FAB van encima sin recorte: el FAB elevado (fabLift) sobresale
    // por arriba como en el tablero, en vez de quedar cortado por la cápsula.
    Widget fondoBarra = CustomPaint(
      foregroundPainter: BordePainter(
        radio: radio,
        ancho: completo?.ancho ?? 0,
        color: completo?.color != null ? FormaSistema.color(completo!.color!) : AppTheme.borderLight,
        discontinuo: completo?.estilo == EstiloBorde.discontinuo,
        arriba: barra.esCapsula ? null : superior,
        tarjeta: null,
      ),
      child: ColoredBox(color: fondo),
    );
    if (barra.blurSigma != null && barra.blurSigma! > 0) {
      fondoBarra = BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: barra.blurSigma!, sigmaY: barra.blurSigma!),
        child: fondoBarra,
      );
    }
    if (radio > 0 || (barra.blurSigma ?? 0) > 0) {
      fondoBarra = ClipRRect(borderRadius: BorderRadius.circular(radio), child: fondoBarra);
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: radio > 0 ? BorderRadius.circular(radio) : null,
              boxShadow: sombras,
            ),
            child: fondoBarra,
          ),
        ),
        Padding(padding: padding, child: hijo),
      ],
    );
  }

  Widget _buildTab(int index, BarraInferiorSpec barra) {
    // Mapeo de index real → index de pantalla (saltamos el 2 del FAB)
    final screenIndex = index < 2 ? index : index - 1;
    final isActive = currentIndex == screenIndex;
    final item = _items[index];
    final colorActivo = barra.colorTabActivo != null
        ? FormaSistema.color(barra.colorTabActivo!)
        : AppTheme.primary;
    final colorActivoTexto = barra.colorTabActivo != null
        ? FormaSistema.color(barra.colorTabActivo!)
        : AppTheme.primaryTexto;
    final colorInactivo = barra.colorTabInactivo != null
        ? FormaSistema.color(barra.colorTabInactivo!)
        : AppTheme.textMuted;

    final icono = Icon(item.icon, size: 22, color: isActive ? colorActivo : colorInactivo);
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
                if (isActive && barra.indicadorActivo != null)
                  _IndicadorActivo(spec: barra.indicadorActivo!, child: icono)
                else
                  icono,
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
    final fab = FormaSistema.superficie('fab');
    final borde = fab?.bordeAncho ?? 0;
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
              // Forma y elevación del sistema activo (fabRadius null = círculo; fabLift negativo = subida).
              Transform.translate(
                offset: Offset(0, AppTheme.fabLift),
                child: DecoratedBox(
                  // La sombra (y su spread, p. ej. el anillo de `b`) sigue la forma del FAB;
                  // sin forma se pintaría como rectángulo.
                  decoration: BoxDecoration(
                    shape: AppTheme.fabRadius == null ? BoxShape.circle : BoxShape.rectangle,
                    borderRadius: AppTheme.fabRadius == null ? null : BorderRadius.circular(AppTheme.fabRadius!),
                    boxShadow: FormaSistema.sombras(FormaSistema.sombraFab),
                  ),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: AppTheme.heroGradient,
                      shape: AppTheme.fabRadius == null ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: AppTheme.fabRadius == null ? null : BorderRadius.circular(AppTheme.fabRadius!),
                    ),
                    foregroundDecoration: borde > 0
                        ? BoxDecoration(
                            border: Border.all(
                              color: fab?.bordeColor != null
                                  ? FormaSistema.color(fab!.bordeColor!)
                                  : AppTheme.primary,
                              width: borde,
                            ),
                            shape: AppTheme.fabRadius == null ? BoxShape.circle : BoxShape.rectangle,
                            borderRadius: AppTheme.fabRadius == null ? null : BorderRadius.circular(AppTheme.fabRadius!),
                          )
                        : null,
                    child: Icon(Icons.add_rounded, color: AppTheme.onPrimary, size: 26),
                  ),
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

/// Indicador de pestaña activa (`.tab[aria-current] .tab-ic`): píldora o recuadro tintado.
class _IndicadorActivo extends StatelessWidget {
  final SuperficieSpec spec;
  final Widget child;
  const _IndicadorActivo({required this.spec, required this.child});

  @override
  Widget build(BuildContext context) {
    final fondo = spec.fondo != null ? FormaSistema.color(spec.fondo!) : AppTheme.accentSoft;
    return Container(
      width: 56,
      height: 30,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: fondo,
        borderRadius: BorderRadius.circular(spec.radio ?? 999),
      ),
      child: child,
    );
  }
}

class _NavItem {
  final IconData? icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}
