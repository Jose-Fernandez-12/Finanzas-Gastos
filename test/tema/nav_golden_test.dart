import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/widgets/custom_bottom_nav.dart';

/// Pantalla de muestra: una tarjeta encima y la barra inferior real.
class _Muestra extends StatelessWidget {
  const _Muestra();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Align(
          alignment: Alignment.topLeft,
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.bgCard,
              borderRadius: BorderRadius.circular(AppTheme.radiusCc),
            ),
            child: Text('Inicio', style: AppTheme.titulo),
          ),
        ),
      ),
      bottomNavigationBar: CustomBottomNav(
        currentIndex: 0,
        onTabSelected: (_) {},
        onFabTap: () {},
      ),
    );
  }
}

void main() {
  setUpAll(() => AppTheme.usarGoogleFonts = false);

  // Cada forma de barra una vez con Bermellón, y Vidrio también con dos paletas nuevas.
  const combinaciones = [
    ('7', 'g'), ('7', 'a'), ('7', 'e'), ('7', 'h'), ('7', 'b'), ('7', 'q'),
    ('7', 'i'), ('7', 'l'), ('7', 'n'), ('9', 'l'), ('14', 'l'),
  ];

  for (final (paletaId, sistemaId) in combinaciones) {
    final sistema = AppTheme.sistemaPorId(sistemaId);
    for (final oscuro in [false, true]) {
      if (sistema.siempreOscuro && !oscuro) continue;
      final modo = (oscuro || sistema.siempreOscuro) ? ThemeMode.dark : ThemeMode.light;
      testWidgets('barra $paletaId-$sistemaId-${modo.name}', (tester) async {
        await tester.binding.setSurfaceSize(const Size(390, 640));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        AppTheme.activar(paletaId, sistemaId);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            darkTheme: AppTheme.darkTheme,
            themeMode: modo,
            debugShowCheckedModeBanner: false,
            builder: (context, child) {
              AppTheme.oscuro = Theme.of(context).brightness == Brightness.dark;
              return child!;
            },
            home: const _Muestra(),
          ),
        );
        await tester.pump();
        await expectLater(
          find.byType(_Muestra),
          matchesGoldenFile('goldens/nav_${paletaId}_${sistemaId}_${modo.name}.png'),
        );
      });
    }
  }
}
