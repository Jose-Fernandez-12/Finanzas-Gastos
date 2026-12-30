import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/gasto_detectado_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = DatabaseService.instance;
  late Directory dir;
  late int ahorro, diario;

  const entrada = {
    'app_label': 'Ahorro', 'titulo': 'Ahorro', 'cuerpo': r'Recibiste $500 de PERSONA EJEMPLO',
    'comercio': 'PERSONA EJEMPLO', 'monto': 500.0, 'tipo_tarjeta': 'ingreso',
  };
  const salida = {
    'app_label': 'Diario', 'titulo': 'Diario', 'cuerpo': r'Transferiste $500 a PERSONA EJEMPLO',
    'comercio': 'PERSONA EJEMPLO', 'monto': 500.0, 'tipo_tarjeta': 'debito',
  };

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('transferencia');
    db.documentsDirectoryProvider = () async => dir;
    await db.query('UPDATE cuentas SET activa = 0 RETURNING id');
    ahorro = await CuentasDao.crearCuenta('Ahorro', 0);
    diario = await CuentasDao.crearCuenta('Diario', 2000);
  });
  tearDown(() async {
    await db.cerrar();
    dir.deleteSync(recursive: true);
  });

  Future<void> asentar(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> abrir(WidgetTester t, Map<String, dynamic> aviso) async {
    t.view.physicalSize = const Size(1200, 3200);
    addTearDown(t.view.reset);
    final c = (await t.runAsync(() => TransactionClassifier.classify(aviso)))!;
    await t.pumpWidget(ProviderScope(
      child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => GastoDetectadoDialog(rawData: aviso, pendingIndex: -1, classification: c, onDone: () {}),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await asentar(t);
  }

  Future<(Map<int, double>, int, int)> estado(WidgetTester t) async => (await t.runAsync(() async => (
        {for (final c in await CuentasDao.cuentasConSaldo()) c['id'] as int: (c['saldo'] as num).toDouble()},
        (await db.query('SELECT id FROM ingresos')).length,
        (await db.query('SELECT id FROM gastos_fijos')).length,
      )))!;

  Future<void> elegir(WidgetTester t, String actual, String nuevo) async {
    await t.tap(find.text(actual));
    await asentar(t);
    await t.tap(find.text(nuevo).last);
    await asentar(t);
  }

  testWidgets('desde mi cuenta: mueve el saldo y no crea ingreso', (t) async {
    await abrir(t, entrada);
    await elegir(t, 'De otra persona o empresa', 'De mi cuenta Diario');
    await t.tap(find.text('Guardar transferencia'));
    await asentar(t);
    expect(t.takeException(), isNull);
    final (saldos, ingresos, gastos) = await estado(t);
    expect(saldos, {ahorro: 500.0, diario: 1500.0});
    expect((ingresos, gastos), (0, 0));
  });

  testWidgets('sin elegir nada sigue siendo un ingreso', (t) async {
    await abrir(t, entrada);
    await t.tap(find.text('Guardar ingreso'));
    await asentar(t);
    final (saldos, ingresos, _) = await estado(t);
    expect(saldos, {ahorro: 500.0, diario: 2000.0});
    expect(ingresos, 1);
  });

  testWidgets('cambiar la cuenta de destino a la de origen no rompe el formulario', (t) async {
    await abrir(t, entrada);
    await elegir(t, 'De otra persona o empresa', 'De mi cuenta Diario');
    await elegir(t, 'Ahorro', 'Diario');
    expect(t.takeException(), isNull);
    expect(find.text('Guardar ingreso'), findsOneWidget);
  });

  testWidgets('el aviso de salida que llega después se señala como repetido', (t) async {
    await t.runAsync(() => CuentasDao.transferir(diario, ahorro, 500));
    await abrir(t, salida);
    await elegir(t, 'Ahorro', 'Diario');
    expect(find.text('¿Ya lo registraste?'), findsOneWidget);
    await t.tap(find.text('Es el mismo, descartar'));
    await asentar(t);
    final (saldos, _, gastos) = await estado(t);
    expect(saldos, {ahorro: 500.0, diario: 1500.0});
    expect(gastos, 0);
  });
}
