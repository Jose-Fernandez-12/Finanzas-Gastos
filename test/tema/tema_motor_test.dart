import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/forma_sistema.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/providers/tema_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:gastos_e_ingresos/screens/apariencia_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Widget con `const` y sin dependencias: solo cambia de color si el árbol se repinta de verdad.
class _Sonda extends StatelessWidget {
  const _Sonda();
  @override
  Widget build(BuildContext context) => Container(key: const ValueKey('sonda'), color: AppTheme.primary);
}

void main() {
  setUpAll(() => AppTheme.usarGoogleFonts = false);

  group('datos del tablero', () {
    test('Bermellón + 10 paletas de Vidrio y 19 sistemas', () {
      expect(AppTheme.todasLasPaletas.map((p) => p.id).toList(),
          ['7', '9', '10', '11', '12', '13', '14', '15', '16', '17', '18']);
      expect(AppTheme.todosLosSistemas.map((s) => s.id).toList(), [
        'actual', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i',
        'k', 'm', 'n', 'o', 'p', 'r', 'j', 'l', 'q',
      ]);
    });

    test('cada paleta trae los tokens que usa el motor (claro, oscuro y pasos)', () {
      const claro = [
        'accent', 'accent-hover', 'accent-text', 'on-accent', 'bg', 'surface', 'surface-2', 'border',
        'text', 'text-2', 'muted', 'pos', 'neg', 'warn', 'neg-strong', 'accent-soft', 'pos-soft',
        'neg-soft', 'warn-soft', 'hero-bg', 'hero-fg', 'hero-muted', 'hero-num', 'seg-1', 'seg-2', 'seg-3',
        'ch-1', 'ch-2', 'ch-3', 'ch-4', 'ch-5', 'ch-6', 'ch-bar', 'ch-hi', 'grid',
      ];
      for (final p in AppTheme.todasLasPaletas) {
        for (final k in claro) {
          expect(p.claro.containsKey(k), isTrue, reason: 'paleta ${p.id} claro sin "$k"');
        }
        for (final k in const ['bg', 'surface', 'text', 'accent', 'pos', 'neg', 'ch-1', 'ch-2', 'ch-3', 'ch-4', 'ch-5', 'ch-6', 'ch-bar', 'ch-hi', 'grid']) {
          expect(p.oscuro.containsKey(k), isTrue, reason: 'paleta ${p.id} oscuro sin "$k"');
        }
        for (final k in const ['p-bg-flat', 'p-bg-paper', 'p-bg-grouped']) {
          expect(p.pasos.containsKey(k), isTrue, reason: 'paleta ${p.id} sin paso "$k"');
        }
      }
    });

    test('sistemas: G héroe blanco sin sombra; E brutalista; B y Q siempre oscuro', () {
      final g = AppTheme.sistemaPorId('g');
      expect(g.heroBlanco, isTrue);
      expect(g.sombraTarjeta, 0);
      expect(g.bordeTarjeta, 1.0);
      final e = AppTheme.sistemaPorId('e');
      expect(e.bordeTarjeta, 2.0);
      expect(e.sombraTarjeta, 2);
      expect(e.rMd, 0.0);
      expect(AppTheme.sistemaPorId('b').siempreOscuro, isTrue);
      expect(AppTheme.sistemaPorId('q').siempreOscuro, isTrue);
      expect(AppTheme.sistemaPorId('g').siempreOscuro, isFalse);
    });
  });

  group('motor de tokens', () {
    test('G (iOS): héroe blanco, borde fino y sin sombra', () {
      AppTheme.activar('7', 'g');
      AppTheme.oscuro = false;
      expect(AppTheme.paleta.id, '7');
      expect(AppTheme.primary, AppTheme.paletaPorId('7').claro['accent']);
      expect(AppTheme.sistema.id, 'g');
      expect(AppTheme.heroBlanco, isTrue);
      expect(AppTheme.radiusMd, AppTheme.sistemaPorId('g').rMd);
      expect(AppTheme.bordeTarjeta, 1);
      expect(AppTheme.sombraTarjeta, isEmpty);
      expect(AppTheme.sistema.labelMayusculas, isTrue);
    });

    test('brutalista E: borde 2, sombra dura sin desenfoque, radios 0, FAB cuadrado', () {
      AppTheme.activar('7', 'e');
      expect(AppTheme.bordeTarjeta, 2);
      expect(AppTheme.sombraTarjeta, hasLength(1));
      expect(AppTheme.sombraTarjeta.single.blurRadius, 0);
      expect(AppTheme.radiusMd, 0);
      expect(AppTheme.fabRadius, 0);
      expect(AppTheme.heroBlanco, isFalse);
      AppTheme.activar('7', 'g');
    });

    test('cambiar de paleta cambia el acento', () {
      AppTheme.activar('9', 'g');
      expect(AppTheme.primary, AppTheme.paletaPorId('9').claro['accent']);
      expect(AppTheme.primary, isNot(AppTheme.paletaPorId('7').claro['accent']));
      AppTheme.activar('7', 'g');
    });

    test('modo oscuro lee la variante oscura de la paleta', () {
      AppTheme.activar('7', 'g');
      AppTheme.oscuro = true;
      expect(AppTheme.primary, AppTheme.paletaPorId('7').oscuro['accent']);
      expect(AppTheme.bgCard, AppTheme.paletaPorId('7').oscuro['surface']);
      AppTheme.oscuro = false;
      expect(AppTheme.bgCard, AppTheme.paletaPorId('7').claro['surface']);
    });

    test('OLED (Q) pinta el fondo oscuro en #000000 (extra del sistema)', () {
      AppTheme.activar('7', 'q');
      AppTheme.oscuro = true;
      expect(AppTheme.bgCanvas, const Color(0xFF000000));
      AppTheme.oscuro = false;
      AppTheme.activar('7', 'g');
    });

    test('id desconocido cae al valor por defecto', () {
      expect(AppTheme.sistemaPorId('zz').id, 'l');
      expect(AppTheme.paletaPorId('99').id, '7');
    });
  });

  group('Vidrio', () {
    tearDown(() {
      AppTheme.oscuro = false;
      AppTheme.activar('7', 'l');
    });

    test('tiene modo claro: superficie clara translúcida y héroe legible', () {
      AppTheme.activar('7', 'l');
      expect(AppTheme.sistema.siempreOscuro, isFalse);
      AppTheme.oscuro = false;
      final tarjeta = FormaSistema.color(FormaSistema.superficie('card')!.fondo!);
      expect(tarjeta.a, lessThan(1));
      expect(tarjeta.computeLuminance(), greaterThan(0.9));
      expect(AppTheme.heroFg, AppTheme.paleta.claro['text']);
      expect(AppTheme.bgCanvas, AppTheme.paleta.pasos['p-bg-paper']);
    });

    test('en oscuro conserva las reglas del tablero', () {
      AppTheme.activar('7', 'l');
      AppTheme.oscuro = true;
      final tarjeta = FormaSistema.color(FormaSistema.superficie('card')!.fondo!);
      expect(tarjeta.withAlpha(255), AppTheme.paleta.oscuro['surface']);
      expect(AppTheme.heroFg, AppTheme.paleta.oscuro['hero-fg']);
    });
  });

  group('overrides del sistema (extra)', () {
    test('E (brutalista) pone el acento en tinta: accent = var(--p-ink) → paso p-ink', () {
      AppTheme.activar('7', 'e');
      AppTheme.oscuro = false;
      expect(AppTheme.primary, AppTheme.paleta.pasos['p-ink']);
      expect(AppTheme.primary, isNot(AppTheme.paleta.claro['accent']));
      AppTheme.activar('7', 'g');
    });

    test('G en oscuro NO usa el fondo claro de la paleta (var(--p-bg-grouped) solo vale en claro)', () {
      AppTheme.activar('7', 'g');
      AppTheme.oscuro = true;
      expect(AppTheme.bgCanvas, AppTheme.paleta.oscuro['bg']);
      expect(AppTheme.bgCanvas, isNot(AppTheme.paleta.pasos['p-bg-grouped']));
      AppTheme.oscuro = false;
    });

    test('G en claro usa el fondo agrupado del sistema', () {
      AppTheme.activar('7', 'g');
      AppTheme.oscuro = false;
      expect(AppTheme.bgCanvas, AppTheme.paleta.pasos['p-bg-grouped']);
    });

    test('M (editorial) deja el héroe transparente (hero-bg: transparent)', () {
      AppTheme.activar('7', 'm');
      AppTheme.oscuro = false;
      expect(AppTheme.heroBg, const Color(0x00000000));
      AppTheme.activar('7', 'g');
    });

    test('un héroe de color usa hero-bg de la paleta, no el blanco de G', () {
      AppTheme.activar('7', 'e');
      AppTheme.oscuro = false;
      expect(AppTheme.heroBlanco, isFalse);
      // E define hero-bg: var(--p-ink), que gana sobre el hero-bg de la paleta.
      expect(AppTheme.heroBg, AppTheme.paleta.pasos['p-ink']);
      expect(AppTheme.heroBg, isNot(AppTheme.paleta.claro['hero-bg']));
      AppTheme.activar('7', 'g');
    });
  });

  group('familias de fuente', () {
    test('las familias (no system) las acepta google_fonts, salvo las conocidas', () {
      // google_fonts 6.2.1 no trae Geist ni Geist Mono: esas caen a la fuente del sistema.
      // Si aparece otra familia rechazada, esta prueba falla y hay que decidir.
      const conocidasAusentes = {'Geist', 'Geist Mono'};
      final catalogo = GoogleFonts.asMap().keys.toSet();
      final faltan = <String>{};
      for (final s in AppTheme.todosLosSistemas) {
        for (final f in [s.fontDisplay, s.fontBody, s.fontNum]) {
          if (f != 'system' && !catalogo.contains(f)) faltan.add(f);
        }
      }
      expect(faltan, conocidasAusentes);
    });
  });

  group('modo efectivo', () {
    testWidgets('B (siempre oscuro) fuerza oscuro aunque la preferencia sea claro', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(temaVisualProvider.notifier).elegirSistema('b');
      await c.read(temaProvider.notifier).cambiar(ThemeMode.light);
      expect(c.read(temaModoEfectivoProvider), ThemeMode.dark);

      await c.read(temaVisualProvider.notifier).elegirSistema('g');
      expect(c.read(temaModoEfectivoProvider), ThemeMode.light);
    });
  });

  group('persistencia', () {
    testWidgets('sin preferencias usa Bermellón + Vidrio', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(temaVisualProvider), EleccionTema.porDefecto);
      expect(AppTheme.paleta.id, '7');
      expect(AppTheme.sistema.id, 'l');
    });

    testWidgets('recupera la elección guardada y valida ids inexistentes', (tester) async {
      SharedPreferences.setMockInitialValues({'tema_paleta': '9', 'tema_sistema': 'e', 'tema_version': 2});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(temaVisualProvider), const EleccionTema(paletaId: '9', sistemaId: 'e'));
      AppTheme.activar('7', 'g');

      SharedPreferences.setMockInitialValues({'tema_paleta': '99', 'tema_sistema': 'zz'});
      await TemaVisualNotifier.cargar();
      expect(TemaVisualNotifier.inicial, EleccionTema.porDefecto);
    });

    testWidgets('quien venía de la versión anterior pasa a Vidrio una sola vez', (tester) async {
      SharedPreferences.setMockInitialValues({'tema_paleta': '2', 'tema_sistema': 'g'});
      await TemaVisualNotifier.cargar();
      expect(TemaVisualNotifier.inicial, EleccionTema.porDefecto);
      // Si después elige otro diseño, se respeta.
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('tema_sistema', 'g');
      await TemaVisualNotifier.cargar();
      expect(TemaVisualNotifier.inicial.sistemaId, 'g');
    });

    testWidgets('elegir guarda en SharedPreferences y restablecer vuelve a Bermellón + Vidrio', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final n = c.read(temaVisualProvider.notifier);
      await n.elegirPaleta('12');
      await n.elegirSistema('m');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('tema_paleta'), '12');
      expect(prefs.getString('tema_sistema'), 'm');
      await n.restablecer();
      expect(prefs.getString('tema_paleta'), '7');
      expect(prefs.getString('tema_sistema'), 'l');
      expect(AppTheme.primary, AppTheme.paletaPorId('7').claro['accent']);
    });
  });

  testWidgets('cambiar paleta en Apariencia repinta TODO el árbol sin perder la pantalla', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TemaVisualNotifier.cargar();
    AppTheme.activar('7', 'g');
    await tester.binding.setSurfaceSize(const Size(400, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          home: const Scaffold(
            body: Column(children: [
              _Sonda(),
              Expanded(child: AparienciaScreen()),
            ]),
          ),
        ),
      ),
    );
    await tester.pump();
    Color colorSonda() => (tester.widget<Container>(find.byKey(const ValueKey('sonda'))).color)!;
    expect(colorSonda(), AppTheme.paletaPorId('7').claro['accent']);

    await tester.tap(find.text('Aurora'));
    await tester.pump();
    await tester.pump();

    expect(AppTheme.paleta.id, '9');
    expect(colorSonda(), AppTheme.paletaPorId('9').claro['accent']);
    expect(find.byType(AparienciaScreen), findsOneWidget);
  });
}
