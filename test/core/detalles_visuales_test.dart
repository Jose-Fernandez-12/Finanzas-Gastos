import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gastos_e_ingresos/core/flujo_caja.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/models/compra_tarjeta.dart';
import 'package:gastos_e_ingresos/models/gasto_fijo.dart';
import 'package:gastos_e_ingresos/providers/balance_provider.dart';
import 'package:gastos_e_ingresos/providers/gastos_provider.dart';
import 'package:gastos_e_ingresos/providers/ingresos_provider.dart';
import 'package:gastos_e_ingresos/providers/pagos_tarjeta_provider.dart';
import 'package:gastos_e_ingresos/screens/movimientos_screen.dart';
import 'package:gastos_e_ingresos/widgets/g_donut.dart';

GastoFijo _gasto({int esFijo = 1, int dia = 15, String? pago}) => GastoFijo(
      id: 1,
      categoriaId: 1,
      nombre: 'Internet',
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
    expect(find.text('Gasto · Por pagar'), findsOneWidget);
    expect(find.text(etiqueta), findsOneWidget);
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
