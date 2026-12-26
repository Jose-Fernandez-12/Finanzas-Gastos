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

  // Combinaciones que pide el encargo (Mandarina+G, Cobalto+A, Menta+E, Bermellón+H,
  // Turquesa+B, Lima+Q) más las tres formas nuevas de barra (I, L, N).
  // Ids de paleta por orden del tablero: 1 Cobalto, 2 Mandarina, 3 Menta, 4 Turquesa,
  // 7 Bermellón, 8 Lima.
  const combinaciones = [
    ('2', 'g'), ('1', 'a'), ('3', 'e'), ('7', 'h'), ('4', 'b'), ('8', 'q'),
    ('2', 'i'), ('2', 'l'), ('2', 'n'),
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
