import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/proximos_pagos.dart';
import 'package:gastos_e_ingresos/screens/dashboard/inicio_widgets_tablero.dart';

Map<String, dynamic> _cuota(int tarjeta, String fecha, double valor, String compra) => {
      'tarjeta_id': tarjeta,
      'nombre_tarjeta': 'Tarjeta $tarjeta',
      'fecha_vencimiento': fecha,
      'valor_cuota': valor,
      'compra_descripcion': compra,
    };

void main() {
  setUpAll(() => initializeDateFormatting('es'));

  test('junta las cuotas de la misma tarjeta y fecha, y ordena por vencimiento', () {
    final pagos = agruparProximosPagos([
      _cuota(1, '2027-02-01', 100, 'Nevera'),
      _cuota(2, '2027-01-20', 50, 'Libro'),
      _cuota(1, '2027-02-01', 40, 'Zapatos'),
      _cuota(1, '2027-03-01', 100, 'Nevera'),
    ]);
    expect([for (final p in pagos) (p.tarjetaId, p.fecha.month, p.monto, p.compras.length)],
        [(2, 1, 50.0, 1), (1, 2, 140.0, 2), (1, 3, 100.0, 1)]);
  });

  test('cuantoFalta cuenta días de calendario', () {
    final noche = DateTime(2027, 1, 31, 23, 50);
    expect(cuantoFalta(DateTime(2027, 1, 31), noche), 'hoy');
    expect(cuantoFalta(DateTime(2027, 2, 1), noche), 'mañana');
    expect(cuantoFalta(DateTime(2027, 2, 12), noche), 'en 12 días');
  });

  testWidgets('una fila por pago, con el total, que abre su tarjeta', (tester) async {
    final f = DateTime.now().add(const Duration(days: 20)).toIso8601String().substring(0, 10);
    final abiertas = <int>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ProximosPagos(
          pagos: agruparProximosPagos([_cuota(7, f, 100, 'Nevera'), _cuota(7, f, 40, 'Zapatos')]),
          onAbrir: abiertas.add,
        ),
      ),
    ));
    expect(find.text('2 cuotas · en 20 días'), findsOneWidget);
    expect(find.text(formatCOP(140)), findsOneWidget);
    await tester.tap(find.text('Tarjeta 7'));
    expect(abiertas, [7]);
  });
}
