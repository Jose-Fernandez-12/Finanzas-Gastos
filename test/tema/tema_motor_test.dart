import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/forma_sistema.dart';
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
  setUpAll(() => AppTheme.usarFuentes = false);

  group('paletas', () {
    test('Bermellón y 19 más', () {
      expect(AppTheme.todasLasPaletas.map((p) => p.id).toList(),
          ['7', '9', '10', '11', '12', '13', '14', '15', '16', '17', '18',
            '19', '20', '21', '22', '23', '24', '25', '26', '27']);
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
  });

  group('motor de tokens', () {
    tearDown(() {
      AppTheme.oscuro = false;
      AppTheme.activar('7');
    });

    test('cambiar de paleta cambia el acento', () {
      AppTheme.activar('9');
      expect(AppTheme.primary, AppTheme.paletaPorId('9').claro['accent']);
      expect(AppTheme.primary, isNot(AppTheme.paletaPorId('7').claro['accent']));
    });

    test('un id desconocido cae a Bermellón', () {
      expect(AppTheme.paletaPorId('99').id, '7');
    });

    test('en claro la tarjeta es cristal claro y el héroe se lee sobre él', () {
      final tarjeta = FormaSistema.color(FormaSistema.superficie('card')!.fondo!);
      expect(tarjeta.a, lessThan(1));
      expect(tarjeta.computeLuminance(), greaterThan(0.9));
      expect(AppTheme.heroFg, AppTheme.paleta.claro['text']);
      expect(AppTheme.bgCanvas, AppTheme.paleta.pasos['p-bg-paper']);
    });

    test('en oscuro usa la variante oscura de la paleta', () {
      AppTheme.oscuro = true;
      final tarjeta = FormaSistema.color(FormaSistema.superficie('card')!.fondo!);
      expect(tarjeta.withAlpha(255), AppTheme.paleta.oscuro['surface']);
      expect(AppTheme.primary, AppTheme.paleta.oscuro['accent']);
      expect(AppTheme.bgCanvas, AppTheme.paleta.oscuro['bg']);
      expect(AppTheme.heroFg, AppTheme.paleta.oscuro['hero-fg']);
    });
  });

  group('persistencia', () {
    testWidgets('sin preferencias usa Bermellón', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PaletaNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      expect(c.read(paletaProvider), '7');
      expect(AppTheme.paleta.id, '7');
    });

    testWidgets('quien usaba otro diseño conserva su paleta y pasa a Vidrio', (tester) async {
      SharedPreferences.setMockInitialValues({'tema_paleta': '9', 'tema_sistema': 'e', 'tema_version': 2});
      await PaletaNotifier.cargar();
      expect(PaletaNotifier.inicial, '9');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getKeys(), {'tema_paleta'});
    });

    testWidgets('una paleta retirada cae a Bermellón', (tester) async {
      SharedPreferences.setMockInitialValues({'tema_paleta': '2'});
      await PaletaNotifier.cargar();
      expect(PaletaNotifier.inicial, '7');
    });

    testWidgets('elegir guarda la paleta', (tester) async {
      SharedPreferences.setMockInitialValues({});
      await PaletaNotifier.cargar();
      final c = ProviderContainer();
      addTearDown(c.dispose);
      await c.read(paletaProvider.notifier).elegir('22');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('tema_paleta'), '22');
      expect(AppTheme.primary, AppTheme.paletaPorId('22').claro['accent']);
      await c.read(paletaProvider.notifier).elegir('7');
      expect(prefs.getString('tema_paleta'), '7');
    });
  });

  testWidgets('cambiar paleta en Apariencia repinta TODO el árbol sin perder la pantalla', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await PaletaNotifier.cargar();
    AppTheme.activar('7');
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
