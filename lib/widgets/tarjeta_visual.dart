import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';
import 'forma_g.dart';

/// Tarjeta bancaria con profundidad: gradiente de la marca, brillo diagonal,
/// dos halos, chip dorado, número enmascarado y sombra suave.
///
/// Sirve para crédito, débito, billetera y efectivo: cambia el [color] de marca
/// y la [etiqueta]; la composición es la misma. El color del texto se elige
/// según la luminancia de la marca para cumplir contraste (p. ej. dorado→texto
/// oscuro; morado o negro→texto blanco).
class TarjetaVisual extends StatelessWidget {
  final Color color;
  final String nombre;
  final String etiqueta;
  final IconData icono;
  final String cifraEtiqueta;
  final String cifra;
  final bool negativa;
  final String pie;
  final String? pieDerecha;
  final double? ancho;
  final VoidCallback? onTap;

  /// Degradado propio de la marca (de claro a oscuro). Si se omite, se deriva
  /// de [color]. Con degradado propio el texto es blanco y hay un velo inferior.
  final List<Color>? gradiente;

  const TarjetaVisual({
    super.key,
    required this.color,
    required this.nombre,
    required this.etiqueta,
    required this.icono,
    required this.cifraEtiqueta,
    required this.cifra,
    required this.pie,
    this.negativa = false,
    this.pieDerecha,
    this.ancho,
    this.onTap,
    this.gradiente,
  });

  static const _blanco = Colors.white;
  static const _tinta = Color(0xFF1F1611);

  @override
  Widget build(BuildContext context) {
    final claro = Color.lerp(color, _blanco, 0.22)!;
    final oscuro = Color.lerp(color, Colors.black, 0.32)!;
    final sombra = Color.lerp(color, Colors.black, 0.45)!;

    // Texto oscuro sobre marcas claras; blanco sobre las demás.
    // Con degradado de marca (oscuro) el texto es blanco. Sin él, punto de
    // cruce: por encima de ~0.2 el texto oscuro tiene más contraste.
    final conMarca = gradiente != null;
    final fondoClaro = !conMarca && color.computeLuminance() > 0.2;
    final fg = fondoClaro ? _tinta : _blanco;
    final tono = fondoClaro ? _tinta : _blanco;
    final colores = conMarca ? gradiente! : [claro, color, oscuro];
    final paradas = conMarca ? const [0.0, 1.0] : const [0.0, 0.55, 1.0];

    // Forma del sistema (override `cc` del tablero): degradado, borde y sombras.
    // El degradado de marca (si lo hay) se conserva; sin él, lo pinta el sistema
    // cuando define un degradado propio; si no, queda el degradado base de la app.
    final spec = FormaSistema.superficie('cc');
    final pintaSistema = spec != null && spec.capasFondo.any((c) => c is LinearGradientSpec);
    final contenido = AspectRatio(
      aspectRatio: 1.586,
      child: FormaCaja(
        clave: 'cc',
        tarjeta: color,
        fondo: color,
        radio: AppTheme.radiusCc,
        bordeAncho: 1,
        bordeColor: _blanco.withAlpha(38),
        // Sombra del sistema (`--cc-shadow`): sombra dura en `e`, ninguna (`[]`) en `f`/`a`/`b`/`d`…;
        // si el sistema no la define (`null`), la sombra de la app.
        sombrasBase: FormaSistema.sombraCc != null
            ? FormaSistema.sombras(FormaSistema.sombraCc!, tarjeta: color)
            : [
                BoxShadow(color: sombra.withAlpha(110), blurRadius: 18, offset: const Offset(0, 10)),
                BoxShadow(color: sombra.withAlpha(50), blurRadius: 4, offset: const Offset(0, 2)),
              ],
        child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppTheme.radiusCc),
          gradient: pintaSistema && !conMarca
              ? null
              : LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: colores,
                  stops: paradas,
                ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AppTheme.radiusCc),
          child: Stack(
            children: [
              // Brillo diagonal (reflejo de vidrio).
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.center,
                      colors: [_blanco.withAlpha(56), _blanco.withAlpha(0)],
                    ),
                  ),
                ),
              ),
              // Halo grande arriba a la derecha.
              Positioned(
                top: -60,
                right: -40,
                child: Container(
                  width: 170,
                  height: 170,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: tono.withAlpha(fondoClaro ? 30 : 26)),
                ),
              ),
              // Halo pequeño abajo a la izquierda.
              Positioned(
                bottom: -50,
                left: -30,
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(shape: BoxShape.circle, color: tono.withAlpha(fondoClaro ? 16 : 14)),
                ),
              ),
              // Sombreado inferior para que el texto tenga contraste.
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        (fondoClaro ? Colors.white : Colors.black).withAlpha(
                          conMarca ? 107 : (fondoClaro ? 40 : 56)),
                      ],
                      stops: [conMarca ? 0.3 : 0.5, 1.0],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            nombre,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: tono.withAlpha(fondoClaro ? 60 : 44),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            etiqueta.toUpperCase(),
                            style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    // Chip dorado con líneas de circuito.
                    Container(
                      width: 36,
                      height: 27,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFFF7E08A), Color(0xFFC9A23F)],
                        ),
                        border: Border.all(color: const Color(0xFF8A6A1E).withAlpha(120), width: 0.5),
                      ),
                      child: CustomPaint(painter: _ChipPainter()),
                    ),
                    const Spacer(),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(cifraEtiqueta,
                                  style: TextStyle(color: fg.withAlpha(230), fontSize: 12, fontWeight: FontWeight.w500)),
                              FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  cifra,
                                  style: TextStyle(
                                    color: negativa ? (fondoClaro ? const Color(0xFF8A0F2E) : const Color(0xFFFFE3E8)) : fg,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.4,
                                    fontFeatures: const [FontFeature.tabularFigures()],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(icono, color: fg.withAlpha(214), size: 22),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            pie,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: fg.withAlpha(235),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              // Solo el número enmascarado va espaciado; el texto normal no.
                              letterSpacing: pie.startsWith('•') ? 1.2 : 0,
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ),
                        if (pieDerecha != null)
                          Text(pieDerecha!,
                              maxLines: 1,
                              style: TextStyle(color: fg.withAlpha(235), fontSize: 13, fontWeight: FontWeight.w500)),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );

    final envuelto = ancho == null ? contenido : SizedBox(width: ancho, child: contenido);
    if (onTap == null) return envuelto;
    return Semantics(
      button: true,
      label: '$nombre. $cifraEtiqueta $cifra',
      child: GestureDetector(onTap: onTap, behavior: HitTestBehavior.opaque, child: envuelto),
    );
  }
}

/// Líneas finas del chip (contactless / circuito).
class _ChipPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0xFF8A6A1E).withAlpha(110)
      ..strokeWidth = 0.6
      ..style = PaintingStyle.stroke;
    canvas.drawLine(Offset(0, size.height / 2), Offset(size.width, size.height / 2), p);
    canvas.drawLine(Offset(size.width / 3, 0), Offset(size.width / 3, size.height), p);
    canvas.drawLine(Offset(size.width * 2 / 3, 0), Offset(size.width * 2 / 3, size.height), p);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
