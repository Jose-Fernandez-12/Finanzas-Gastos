import 'dart:math' as math;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/design_overrides_datos.dart';
import 'package:gastos_e_ingresos/core/forma_sistema.dart';
import 'package:gastos_e_ingresos/core/theme.dart';

double contraste(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

/// Contraste sobre el cristal: la tarjeta es translúcida, así que el fondo real del
/// texto depende del halo que tenga detrás. Se mide en el centro de cada halo.
void main() {
  for (final p in AppTheme.todasLasPaletas) {
    for (final oscuro in [false, true]) {
      test('${p.nombre} se lee sobre Vidrio (${oscuro ? 'oscuro' : 'claro'})', () {
        AppTheme.activar(p.id, 'l');
        AppTheme.oscuro = oscuro;
        addTearDown(() => AppTheme.oscuro = false);

        final app = FormaSistema.activa!.fondoApp!;
        final base = FormaSistema.color(ColorRef.token(app.baseToken));
        final cristal = FormaSistema.color(FormaSistema.superficie('card')!.fondo!);
        final fondos = [
          Color.alphaBlend(cristal, base),
          for (final h in app.capas.whereType<RadialGradientSpec>())
            Color.alphaBlend(
              cristal,
              Color.alphaBlend(FormaSistema.color(ColorRef.token(h.tokenColor, alpha: h.alpha)), base),
            ),
        ];
        final textos = {
          'texto': AppTheme.textPrimary,
          'texto secundario': AppTheme.textSecondary,
          'atenuado': AppTheme.textMuted,
          'enlace': AppTheme.primaryTexto,
          'ingreso': AppTheme.posColor,
          'gasto': AppTheme.negColor,
          'aviso': AppTheme.warnColor,
        };
        for (final f in fondos) {
          textos.forEach((n, c) => expect(contraste(c, f), greaterThanOrEqualTo(4.5), reason: '$n sobre $f'));
          for (var i = 1; i <= 6; i++) {
            expect(contraste(AppTheme.chart(i), f), greaterThanOrEqualTo(2.8), reason: 'serie $i sobre $f');
          }
        }
        expect(contraste(AppTheme.onPrimary, AppTheme.primary), greaterThanOrEqualTo(4.5), reason: 'botón');
      });
    }
  }
}
