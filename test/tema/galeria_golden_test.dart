import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/widgets/diseno_g.dart';
import 'package:gastos_e_ingresos/widgets/forma_g.dart';

/// Pantalla de muestra con las piezas compartidas: cabecera, héroe, tarjeta,
/// cifras, etiquetas, botón y colores semánticos. Lee los tokens activos.
class _Galeria extends StatelessWidget {
  const _Galeria();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const GCabecera(eyebrow: 'Hoy', titulo: 'Inicio'),
            GHero(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const GEtiqueta('Disponible'),
                  const SizedBox(height: 4),
                  Text('\$ 1.250.000',
                      style: AppTheme.display.copyWith(color: AppTheme.heroBlanco ? AppTheme.textPrimary : AppTheme.heroNum)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            GTarjeta(
              child: Row(
                children: [
                  Expanded(child: Text('Gastos del mes', style: AppTheme.cuerpo)),
                  Text('\$ 480.000', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 15)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppTheme.accentSoft, borderRadius: BorderRadius.circular(AppTheme.radiusPill)),
                  child: Text('Mensual', style: AppTheme.etiqueta.copyWith(color: AppTheme.primaryTexto)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppTheme.posSoft, borderRadius: BorderRadius.circular(AppTheme.radiusPill)),
                  child: Text('Al día', style: AppTheme.etiqueta.copyWith(color: AppTheme.posColor)),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: AppTheme.negSoft, borderRadius: BorderRadius.circular(AppTheme.radiusPill)),
                  child: Text('En mora', style: AppTheme.etiqueta.copyWith(color: AppTheme.negColor)),
                ),
              ],
            ),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: () {}, child: const Text('Registrar')),
            const SizedBox(height: 16),
            GTarjeta(
              child: Text('Ahorro del mes', style: AppTheme.tituloSeccion),
            ),
          ],
        ),
      ),
    );
  }
}

void main() {
  setUpAll(() => AppTheme.usarGoogleFonts = false);

  // Matriz: Bermellón × cada sistema y cada paleta × Vidrio, en claro y oscuro. Los sistemas con
  // siempreOscuro solo se prueban en oscuro (en claro no existen).
  for (final p in AppTheme.todasLasPaletas) {
    for (final s in AppTheme.todosLosSistemas) {
      if (p.id != '7' && s.id != 'l') continue;
      for (final oscuro in [false, true]) {
        if (s.siempreOscuro && !oscuro) continue;
        final modo = (oscuro || s.siempreOscuro) ? ThemeMode.dark : ThemeMode.light;
        testWidgets('galeria ${p.id}-${s.id}-${modo.name}', (tester) async {
          await tester.binding.setSurfaceSize(const Size(390, 640));
          addTearDown(() => tester.binding.setSurfaceSize(null));
          AppTheme.activar(p.id, s.id);
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              darkTheme: AppTheme.darkTheme,
              themeMode: modo,
              debugShowCheckedModeBanner: false,
              builder: (context, child) {
                AppTheme.oscuro = Theme.of(context).brightness == Brightness.dark;
                return FondoRaiz(child: child!);
              },
              home: const _Galeria(),
            ),
          );
          await tester.pump();
          await expectLater(
            find.byType(MaterialApp),
            matchesGoldenFile('goldens/galeria_${p.id}_${s.id}_${modo.name}.png'),
          );
        });
      }
    }
  }
}
