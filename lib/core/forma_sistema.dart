import 'package:flutter/material.dart';

import 'design_overrides_datos.dart';
import 'theme.dart';

/// Resolución de las reglas de FORMA del tablero (`design_overrides_datos.dart`)
/// a valores de Flutter, con los colores de la paleta y del sistema activos.
///
/// Solo lee `AppTheme` (paleta, sistema, modo). No cambia el motor.
class FormaSistema {
  FormaSistema._();

  /// Reglas de forma del sistema activo (los 19 tienen entrada en `kOverrides`).
  /// En modo claro gana la variante de `kOverridesClaro`, si el sistema la tiene.
  static SistemaOverrides? get activa {
    final id = AppTheme.sistema.id;
    return (AppTheme.oscuro ? null : kOverridesClaro[id]) ?? kOverrides[id];
  }

  /// Especificación de un componente (`card`, `list`, `hero`, `sheet`…), o null.
  static SuperficieSpec? superficie(String clave) => activa?.superficies[clave];

  /// Color CSS `var(--c)` de una tarjeta de crédito concreta (`c` en las reglas).
  static Color colorCard(Color? tarjeta) => tarjeta ?? AppTheme.primary;

  /// Resuelve una referencia de color del tablero a [Color].
  static Color color(ColorRef r, {Color? tarjeta}) => _resolverColor(r, tarjeta: tarjeta);

  static Color _resolverColor(ColorRef r, {Color? tarjeta, Set<String>? visitados}) {
    if (r.token == null) return r.literal ?? const Color(0x00000000);
    Color base = _token(r.token!, tarjeta: tarjeta, visitados: visitados);
    if (r.mezclarConToken != null) {
      final otro = _token(r.mezclarConToken!, tarjeta: tarjeta, visitados: visitados);
      // color-mix(in srgb, A p%, B) = lerp(B, A, p)
      base = Color.lerp(otro, base, r.alpha)!;
      return base;
    }
    if (r.mezclarConColor != null) {
      return Color.lerp(r.mezclarConColor!, base, r.alpha)!;
    }
    if (r.alpha >= 1.0) return base;
    return base.withAlpha((base.a * 255 * r.alpha).round());
  }

  /// Color de una clave CSS sin `--`, respetando `tokensColorMix` y `extra` del sistema.
  static Color _token(String nombre, {Color? tarjeta, Set<String>? visitados}) {
    if (nombre == 'c') return colorCard(tarjeta);
    final mix = activa?.tokensColorMix[nombre];
    if (mix != null && !(visitados?.contains(nombre) ?? false)) {
      return _resolverColor(mix, tarjeta: tarjeta, visitados: {...?visitados, nombre});
    }
    final extra = (AppTheme.oscuro ? null : AppTheme.sistema.extraClaro[nombre]) ?? AppTheme.sistema.extra[nombre];
    if (extra != null) {
      final c = _valorExtra(extra.trim(), tarjeta: tarjeta);
      if (c != null) return c;
    }
    final p = AppTheme.paleta;
    if (nombre.startsWith('p-d-')) {
      final k = nombre.substring(4);
      return p.oscuro[k] ?? p.claro[k] ?? const Color(0xFFFF00FF);
    }
    if (nombre.startsWith('p-')) {
      return p.pasos[nombre] ?? p.claro[nombre] ?? p.oscuro[nombre] ?? const Color(0xFFFF00FF);
    }
    final mapa = AppTheme.oscuro ? p.oscuro : p.claro;
    return mapa[nombre] ?? p.claro[nombre] ?? const Color(0xFFFF00FF);
  }

  /// Valor CSS de `extra` (`#hex`, `var(--…)`, `transparent`) a color.
  static Color? _valorExtra(String v, {Color? tarjeta}) {
    if (v == 'transparent') return const Color(0x00000000);
    if (v.startsWith('#')) {
      final hex = v.substring(1);
      final n = int.tryParse(hex.length == 6 ? 'FF$hex' : hex, radix: 16);
      return n == null ? null : Color(n);
    }
    final m = RegExp(r'^var\(--(p-d-|p-)?([a-z0-9-]+)\)$').firstMatch(v);
    if (m == null) return null;
    final prefijo = m.group(1);
    final nombre = m.group(2)!;
    final clave = prefijo == null ? nombre : '$prefijo$nombre';
    if (clave == 'c') return colorCard(tarjeta);
    final p = AppTheme.paleta;
    if (prefijo == 'p-d-') return p.oscuro[nombre];
    if (prefijo == 'p-') return p.pasos['p-$nombre'];
    final mapa = AppTheme.oscuro ? p.oscuro : p.claro;
    return mapa[nombre] ?? p.claro[nombre];
  }

  /// Sombra de Flutter a partir de una `SombraSpec` no interior.
  static BoxShadow sombra(SombraSpec s, {Color? tarjeta}) => BoxShadow(
        color: color(s.color, tarjeta: tarjeta),
        offset: Offset(s.dx, s.dy),
        blurRadius: s.blur,
        spreadRadius: s.spread,
      );

  /// Sombras exteriores de una lista de especificaciones.
  static List<BoxShadow> sombras(List<SombraSpec> lista, {Color? tarjeta}) =>
      [for (final s in lista) if (!s.inset) sombra(s, tarjeta: tarjeta)];

  /// Sombras interiores (`inset`) de una lista.
  static List<SombraSpec> interiores(List<SombraSpec> lista) => [for (final s in lista) if (s.inset) s];

  /// Sombra de tarjeta del sistema activo (`--shadow-card`).
  static List<SombraSpec> get sombraCard => activa?.sombraCard ?? const [];

  /// Sombra de tarjeta de crédito (`--cc-shadow`).
  /// `null` si el sistema activo no define `--cc-shadow` (la tarjeta usa la sombra de la app).
  static List<SombraSpec>? get sombraCc => activa?.sombraCc;

  /// Sombra del FAB (`--fab-shadow`).
  static List<SombraSpec> get sombraFab => activa?.sombraFab ?? const [];
}
