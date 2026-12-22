import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/providers/tema_provider.dart';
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
    test('8 paletas y 19 sistemas, con los ids del tablero', () {
      expect(AppTheme.todasLasPaletas.map((p) => p.id).toList(),
          ['1', '2', '3', '4', '5', '6', '7', '8']);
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
      ];
      for (final p in AppTheme.todasLasPaletas) {
        for (final k in claro) {
          expect(p.claro.containsKey(k), isTrue, reason: 'paleta ${p.id} claro sin "$k"');
        }
        for (final k in const ['bg', 'surface', 'text', 'accent', 'pos', 'neg']) {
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
    test('por defecto Mandarina + G (iOS)', () {
      AppTheme.activar('2', 'g');
      AppTheme.oscuro = false;
      expect(AppTheme.paleta.id, '2');
      expect(AppTheme.primary, AppTheme.paletaPorId('2').claro['accent']);
      expect(AppTheme.sistema.id, 'g');
      expect(AppTheme.heroBlanco, isTrue);
      expect(AppTheme.radiusMd, AppTheme.sistemaPorId('g').rMd);
      expect(AppTheme.bordeTarjeta, 1);
      expect(AppTheme.sombraTarjeta, isEmpty);
      expect(AppTheme.sistema.labelMayusculas, isTrue);
    });

    test('brutalista E: borde 2, sombra dura sin desenfoque, radios 0, FAB cuadrado', () {
      AppTheme.activar('2', 'e');
      expect(AppTheme.bordeTarjeta, 2);
      expect(AppTheme.sombraTarjeta, hasLength(1));
      expect(AppTheme.sombraTarjeta.single.blurRadius, 0);
      expect(AppTheme.radiusMd, 0);
      expect(AppTheme.fabRadius, 0);
      expect(AppTheme.heroBlanco, isFalse);
      AppTheme.activar('2', 'g');
    });

    test('cambiar de paleta cambia el acento', () {
      AppTheme.activar('1', 'g');
      expect(AppTheme.primary, AppTheme.paletaPorId('1').claro['accent']);
      expect(AppTheme.primary, isNot(AppTheme.paletaPorId('2').claro['accent']));
      AppTheme.activar('2', 'g');
    });

    test('modo oscuro lee la variante oscura de la paleta', () {
      AppTheme.activar('2', 'g');
      AppTheme.oscuro = true;
      expect(AppTheme.primary, AppTheme.paletaPorId('2').oscuro['accent']);
      expect(AppTheme.bgCard, AppTheme.paletaPorId('2').oscuro['surface']);
      AppTheme.oscuro = false;
      expect(AppTheme.bgCard, AppTheme.paletaPorId('2').claro['surface']);
    });

    test('OLED (Q) pinta el fondo oscuro en #000000 (extra del sistema)', () {
      AppTheme.activar('2', 'q');
      AppTheme.oscuro = true;
      expect(AppTheme.bgCanvas, const Color(0xFF000000));
      AppTheme.oscuro = false;
      AppTheme.activar('2', 'g');
    });

    test('id desconocido cae al valor por defecto', () {
      expect(AppTheme.sistemaPorId('zz').id, 'g');
      expect(AppTheme.paletaPorId('99').id, '2');
    });
  });

  group('persistencia', () {
    testWidgets('sin preferencias usa Mandarina + G', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(temaVisualProvider), EleccionTema.porDefecto);
      expect(AppTheme.paleta.id, '2');
      expect(AppTheme.sistema.id, 'g');
    });

    testWidgets('recupera la elección guardada y valida ids inexistentes', (tester) async {
      SharedPreferences.setMockInitialValues({'tema_paleta': '1', 'tema_sistema': 'e'});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(temaVisualProvider), const EleccionTema(paletaId: '1', sistemaId: 'e'));
      AppTheme.activar('2', 'g');

      SharedPreferences.setMockInitialValues({'tema_paleta': '99', 'tema_sistema': 'zz'});
      await TemaVisualNotifier.cargar();
      expect(TemaVisualNotifier.inicial, EleccionTema.porDefecto);
    });

    testWidgets('elegir guarda en SharedPreferences y restablecer vuelve a Mandarina + G', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await TemaVisualNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final n = c.read(temaVisualProvider.notifier);
      await n.elegirPaleta('4');
      await n.elegirSistema('m');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('tema_paleta'), '4');
      expect(prefs.getString('tema_sistema'), 'm');
      await n.restablecer();
      expect(prefs.getString('tema_paleta'), '2');
      expect(prefs.getString('tema_sistema'), 'g');
      expect(AppTheme.primary, AppTheme.paletaPorId('2').claro['accent']);
    });
  });

  testWidgets('cambiar paleta en Apariencia repinta TODO el árbol sin perder la pantalla', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await TemaVisualNotifier.cargar();
    AppTheme.activar('2', 'g');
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
    expect(colorSonda(), AppTheme.paletaPorId('2').claro['accent']);

    await tester.tap(find.text('Cobalto'));
    await tester.pump();
    await tester.pump();

    expect(AppTheme.paleta.id, '1');
    expect(colorSonda(), AppTheme.paletaPorId('1').claro['accent']);
    expect(find.byType(AparienciaScreen), findsOneWidget);
  });
}
