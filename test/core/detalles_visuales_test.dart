import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gastos_e_ingresos/core/flujo_caja.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/models/compra_tarjeta.dart';
import 'package:gastos_e_ingresos/models/gasto_fijo.dart';
import 'package:gastos_e_ingresos/models/ingreso.dart';
import 'package:gastos_e_ingresos/providers/balance_provider.dart';
import 'package:gastos_e_ingresos/providers/gastos_provider.dart';
import 'package:gastos_e_ingresos/providers/ingresos_provider.dart';
import 'package:gastos_e_ingresos/providers/pagos_tarjeta_provider.dart';
import 'package:gastos_e_ingresos/screens/gastos_screen.dart';
import 'package:gastos_e_ingresos/screens/ingresos_screen.dart';
import 'package:gastos_e_ingresos/screens/historial_movimientos_screen.dart';
import 'package:gastos_e_ingresos/screens/movimientos_screen.dart';
import 'package:gastos_e_ingresos/widgets/g_donut.dart';
import 'package:gastos_e_ingresos/widgets/resaltar_al_llegar.dart';

GastoFijo _gasto({int id = 1, String nombre = 'Internet', int esFijo = 1, int dia = 15, String? pago}) => GastoFijo(
      id: id,
      categoriaId: 1,
      nombre: nombre,
      monto: 100000,
      diaPago: dia,
      esFijo: esFijo,
      mesReferencia: '2026-12',
      activo: 1,
      fechaUltimoPago: pago,
    );

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  group('GastoFijo.fechaEn', () {
    test('un fijo pendiente usa su día de pago del mes, no el último pago', () {
      expect(_gasto(pago: '2026-12-27').fechaEn('2027-01'), '2027-01-15');
      expect(_gasto().fechaEn('2027-01'), '2027-01-15');
    });

    test('el día 31 no se pasa al mes siguiente', () {
      expect(_gasto(dia: 31, pago: '2027-01-31').fechaEn('2027-02'), '2027-02-28');
    });

    test('un fijo ya pagado o un gasto variable conservan su fecha real', () {
      expect(_gasto(pago: '2027-01-03').fechaEn('2027-01'), '2027-01-03');
      expect(_gasto(esFijo: 0, pago: '2026-12-27').fechaEn('2027-01'), '2026-12-27');
    });
  });

  test('avanceCuotas cuenta solo las cuotas ya pagadas', () {
    expect(avanceCuotas(1, 1), 0);
    expect(avanceCuotas(2, 2), 0.5);
    expect(avanceCuotas(3, 2), 1);
    expect(avanceCuotas(1, 0), 0);
  });

  testWidgets('Movimientos agrupa el fijo pendiente en el mes actual', (tester) async {
    final hoy = DateTime.now();
    final anterior = DateTime(hoy.year, hoy.month - 1, 27).toIso8601String().substring(0, 10);
    final esperado = diaDelMes(hoy.year, hoy.month, 15);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        ingresosProvider.overrideWith((ref, mes) async => const []),
        gastosProvider.overrideWith((ref, mes) async => [_gasto(pago: anterior)]),
        pagosTarjetaProvider.overrideWith((ref, mes) async => const []),
        balanceProvider.overrideWith((ref) async => null),
      ],
      child: const MaterialApp(home: MovimientosScreen()),
    ));
    await tester.pumpAndSettle();

    final dias = DateTime.utc(hoy.year, hoy.month, hoy.day)
        .difference(DateTime.utc(esperado.year, esperado.month, esperado.day))
        .inDays;
    final etiqueta = switch (dias) { 0 => 'Hoy', 1 => 'Ayer', _ => fechaLarga(esperado) };
    expect(find.text('Por pagar'), findsOneWidget);
    expect(find.byIcon(Icons.schedule_rounded), findsOneWidget);
    // Aquí solo se ve: nada de eliminar.
    expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
    expect(find.text(etiqueta), findsOneWidget);
  });

  group('Movimientos lleva a la vista de cada registro', () {
    final mes = mesActual();
    final variables = [for (var i = 1; i <= 40; i++) _gasto(id: i, nombre: 'Gasto $i', esFijo: 0, pago: '$mes-01')];
    final ingreso = Ingreso(
        id: 7, categoriaId: 1, descripcion: 'Pago', monto: 500, esFijo: 0, fecha: '$mes-01', mesReferencia: mes);

    Future<void> abrir(WidgetTester tester, Widget pantalla, List<GastoFijo> gastos) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ingresosProvider.overrideWith((ref, mes) async => [ingreso]),
          gastosProvider.overrideWith((ref, mes) async => gastos),
          allIngresosProvider.overrideWith((ref) async => const []),
          allGastosProvider.overrideWith((ref) async => gastos),
          nominaPorLlegarProvider.overrideWith((ref, mes) async => const []),
          pagosTarjetaProvider.overrideWith((ref, mes) async => const []),
          balanceProvider.overrideWith((ref) async => null),
        ],
        child: MaterialApp(home: pantalla),
      ));
      await tester.pumpAndSettle();
    }

    /// La fila iluminada, que debe haber quedado dentro de la pantalla.
    void esperaEnPantalla(WidgetTester tester, String texto) {
      final fila = find.descendant(
          of: find.byWidgetPredicate((w) => w is ResaltarAlLlegar && w.activo), matching: find.text(texto));
      expect(fila, findsOneWidget);
      expect(tester.getRect(fila).top, inInclusiveRange(0, 2400 / 2.5 - 40));
    }

    testWidgets('Entradas y Salidas abren Ingresos y Gastos', (tester) async {
      await abrir(tester, const MovimientosScreen(), variables);
      await tester.tap(find.text('ENTRADAS'));
      await tester.pumpAndSettle();
      expect(find.byType(IngresosScreen), findsOneWidget);
      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('SALIDAS'));
      await tester.pumpAndSettle();
      expect(find.byType(GastosScreen), findsOneWidget);
    });

    testWidgets('un gasto del final de la lista queda a la vista en Gastos', (tester) async {
      await abrir(tester, const MovimientosScreen(), variables);
      await tester.ensureVisible(find.text('Gasto 40'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Gasto 40'));
      await tester.pumpAndSettle();
      expect(find.byType(FormGasto), findsNothing);
      esperaEnPantalla(tester, 'Gasto 40');
    });

    testWidgets('un ingreso abre Ingresos en su fila', (tester) async {
      await abrir(tester, const MovimientosScreen(), const []);
      await tester.tap(find.text('Pago'));
      await tester.pumpAndSettle();
      expect(find.byType(FormIngreso), findsNothing);
      esperaEnPantalla(tester, 'Pago');
    });

    testWidgets('un fijo por pagar lleva a su fila con «Marcar pagado»', (tester) async {
      await abrir(tester, const MovimientosScreen(), [_gasto()]);
      await tester.tap(find.text('Internet'));
      await tester.pumpAndSettle();
      esperaEnPantalla(tester, 'Marcar pagado');
    });

    testWidgets('desde el historial se abre Gastos en el mes del gasto, sin pagar ni crear', (tester) async {
      await abrir(tester, const HistorialMovimientosScreen(), [_gasto(pago: '2026-11-15')]);
      await tester.tap(find.text('Internet'));
      await tester.pumpAndSettle();
      expect(tester.widget<GastosScreen>(find.byType(GastosScreen)).mes, '2026-11');
      esperaEnPantalla(tester, 'Internet');
      expect(find.text('Nuevo gasto'), findsNothing);
      expect(find.text('Marcar pagado'), findsNothing);
    });
  });

  testWidgets('la cifra central de GDonut cabe en el hueco del anillo', (tester) async {
    final cifra = formatCOP(123456789);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: GDonut(items: const [('Nu', 1, Colors.blue)], centro: cifra, etiquetaCentro: 'deuda'),
      ),
    ));
    expect(tester.getRect(find.text(cifra)).width, lessThanOrEqualTo(68));
  });
}
