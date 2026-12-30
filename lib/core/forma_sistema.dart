import 'package:flutter/material.dart';

import 'design_overrides_datos.dart';
import 'theme.dart';

/// Resuelve las reglas de superficie de Vidrio (`design_overrides_datos.dart`) a
/// valores de Flutter, con los colores de la paleta y el modo activos.
class FormaSistema {
  FormaSistema._();

  /// Reglas del modo activo.
  static SistemaOverrides get activa => AppTheme.oscuro ? kVidrioOscuro : kVidrioClaro;

  /// Especificación de un componente (`card`, `list`, `hero`, `sheet`…), o null.
  static SuperficieSpec? superficie(String clave) => activa.superficies[clave];

  /// Resuelve una referencia de color a [Color].
  static Color color(ColorRef r) {
    if (r.token == null) return r.literal ?? const Color(0x00000000);
    final base = _token(r.token!);
    return r.alpha >= 1.0 ? base : base.withAlpha((base.a * 255 * r.alpha).round());
  }

  /// Color de un token: primero los calculados (`tokensColorMix`), luego la paleta.
  /// `p-d-X` es siempre el del modo oscuro y `p-X` un paso fijo.
  static Color _token(String nombre) {
    const falta = Color(0xFFFF00FF);
    final mix = activa.tokensColorMix[nombre];
    if (mix != null) return color(mix);
    final p = AppTheme.paleta;
    if (nombre.startsWith('p-d-')) return p.oscuro[nombre.substring(4)] ?? falta;
    if (nombre.startsWith('p-')) return p.pasos[nombre] ?? falta;
    return (AppTheme.oscuro ? p.oscuro[nombre] : null) ?? p.claro[nombre] ?? falta;
  }

  /// Sombra de Flutter a partir de una `SombraSpec` no interior.
  static BoxShadow sombra(SombraSpec s) => BoxShadow(
        color: color(s.color),
        offset: Offset(s.dx, s.dy),
        blurRadius: s.blur,
        spreadRadius: s.spread,
      );

  /// Sombras exteriores de una lista de especificaciones.
  static List<BoxShadow> sombras(List<SombraSpec> lista) =>
      [for (final s in lista) if (!s.inset) sombra(s)];

  /// Sombras interiores (`inset`) de una lista.
  static List<SombraSpec> interiores(List<SombraSpec> lista) => [for (final s in lista) if (s.inset) s];

  /// Sombra de tarjeta.
  static List<SombraSpec> get sombraCard => activa.sombraCard;

  /// Sombra de tarjeta de crédito.
  static List<SombraSpec> get sombraCc => activa.sombraCc;

  /// Sombra del botón central.
  static List<SombraSpec> get sombraFab => activa.sombraFab;
}
