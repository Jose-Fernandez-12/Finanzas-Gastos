import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/models/tarjeta_credito.dart';
import 'package:gastos_e_ingresos/providers/ahorros_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_cobrar_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_provider.dart';
import 'package:gastos_e_ingresos/providers/radiografia_tarjetas_provider.dart';
import 'package:gastos_e_ingresos/providers/tarjetas_provider.dart';
import 'package:gastos_e_ingresos/screens/finanzas_screen.dart';

TarjetaCredito _tarjeta(int id, String nombre, double cupo, double disponible) => TarjetaCredito(
      id: id,
      banco: nombre,
      nombreTarjeta: nombre,
      cupoTotal: cupo,
      cupoDisponible: disponible,
      fechaCorte: 15,
      fechaPago: 4,
      tasaInteresMensual: 0.02,
      cupoAvancesTotal: 0,
      cuotaManejo: 0,
      color: '#3B82F6',
      activa: 1,
    );

Map<String, dynamic> _compra(int id, String nombre, double saldo, {bool pagada = false}) => {
      'id': id,
      'descripcion': nombre,
      'nombre_tarjeta': 'Azul',
      'num_cuotas': 2,
      'cuota_actual': 1,
      'valor_cuota': saldo / 2,
      'saldo_capital': saldo,
      'pagada': pagada,
    };

void main() {
  Future<void> abrir(WidgetTester tester, {List<Map<String, dynamic>> compras = const []}) async {
    tester.view.physicalSize = const Size(1080, 4800);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        tarjetasProvider.overrideWith((ref) async => [_tarjeta(1, 'Azul', 1000, 700), _tarjeta(2, 'Verde', 1000, 900)]),
        mejorTarjetaHoyProvider.overrideWith((ref) async => const []),
        comprasActivasProvider.overrideWith((ref) async => const []),
        todasLasComprasProvider.overrideWith((ref) async => compras),
        cuentasProvider.overrideWith((ref) async => const []),
        cuentasCobrarProvider.overrideWith((ref) async => const []),
        ahorrosProvider.overrideWith((ref) async => const []),
      ],
      child: const MaterialApp(home: FinanzasScreen()),
    ));
    await tester.pumpAndSettle();
  }

  testWidgets('las tarjetas van antes de la deuda, que se reparte en una sola tarjeta', (tester) async {
    await abrir(tester);
    expect(tester.getTopLeft(find.text('Tus tarjetas y cuentas')).dy,
        lessThan(tester.getTopLeft(find.text('DEUDA TOTAL')).dy));
    expect(find.text('DEUDA POR TARJETA'), findsNothing);
    expect(find.text('Usas 20% de ${formatCOP(2000)} entre 2 tarjetas'), findsOneWidget);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);
  });

  testWidgets('las compras empiezan recogidas y se despliegan y recogen al tocar', (tester) async {
    await abrir(tester, compras: [
      _compra(1, 'Nevera', 600),
      _compra(2, 'Zapatos', 400),
      _compra(3, 'Libro', 0, pagada: true),
    ]);
    expect(find.text('2 compras activas'), findsOneWidget);
    expect(find.text('Faltan ${formatCOP(1000)}'), findsOneWidget);
    expect(find.text('Nevera'), findsNothing);

    await tester.tap(find.text('2 compras activas'));
    await tester.pumpAndSettle();
    expect(find.text('Nevera'), findsOneWidget);
    expect(find.text('Libro'), findsNothing);

    await tester.tap(find.text('Pagadas'));
    await tester.pumpAndSettle();
    expect(find.text('Libro'), findsOneWidget);

    await tester.tap(find.text('2 compras activas'));
    await tester.pumpAndSettle();
    expect(find.text('Libro'), findsNothing);
  });
}
