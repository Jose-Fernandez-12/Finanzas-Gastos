import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/dao/ingresos_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/screens/ingresos_screen.dart';

/// Ingresos registrados a mano y asociados a una cuenta.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = DatabaseService.instance;
  final repo = LocalRepository.instance;
  late Directory dir;
  late int a, b;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('ingreso_cuenta');
    db.documentsDirectoryProvider = () async => dir;
    a = await CuentasDao.crearCuenta('A', 1000);
    b = await CuentasDao.crearCuenta('B', 0);
  });
  tearDown(() async {
    await db.cerrar();
    dir.deleteSync(recursive: true);
  });

  Map<String, dynamic> datos(double monto, {String fecha = '2026-03-10'}) =>
      {'categoria_id': 1, 'descripcion': 'Pago', 'monto': monto, 'es_fijo': 0, 'fecha': fecha};
  Future<double> saldo(int id) async =>
      ((await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == id)['saldo'] as num).toDouble();

  test('crear suma al saldo y deja una fecha con hora', () async {
    await repo.createIngreso({...datos(500), 'cuenta_id': a});
    expect(await saldo(a), 1500);
    final m = (await CuentasDao.movimientos(a)).single;
    // La pantalla de cuentas recorta los primeros 16 caracteres.
    expect((m['fecha'] as String).substring(0, 16), '2026-03-10T12:00');
  });

  test('sin cuenta no mueve saldos', () async {
    await repo.createIngreso(datos(500));
    await repo.createIngreso({...datos(500), 'cuenta_id': null});
    expect((await saldo(a), await saldo(b)), (1000, 0));
  });

  test('editar corrige monto, cambia de cuenta y desasocia sin duplicar', () async {
    final id = await repo.createIngreso({...datos(500), 'cuenta_id': a});
    await repo.updateIngreso(id, {...datos(700), 'cuenta_id': a});
    expect(await saldo(a), 1700);
    await repo.updateIngreso(id, {...datos(700), 'cuenta_id': b});
    expect((await saldo(a), await saldo(b)), (1000, 700));
    await repo.updateIngreso(id, datos(700)); // sin la clave: no se toca
    expect(await saldo(b), 700);
    await repo.updateIngreso(id, {...datos(700), 'cuenta_id': null});
    expect((await saldo(a), await saldo(b)), (1000, 0));
  });

  test('eliminar devuelve el saldo', () async {
    final id = await repo.createIngreso({...datos(500), 'cuenta_id': a});
    await repo.deleteIngreso(id);
    expect(await saldo(a), 1000);
  });

  test('si falla el movimiento no queda el ingreso guardado', () async {
    await expectLater(repo.createIngreso({...datos(500), 'cuenta_id': 9999}), throwsA(anything));
    expect(await IngresosDao.instance.getIngresos(mes: 'all'), isEmpty);
  });

  testWidgets('el formulario asocia, y al editar muestra la cuenta y el monto', (tester) async {
    tester.view.physicalSize = const Size(1080, 2800);
    addTearDown(tester.view.reset);

    // La base hace E/S real: se deja correr entre cuadros.
    Future<void> asentar() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> abrir(Widget form) async {
      await tester.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => showModalBottomSheet<void>(
                    context: context, isScrollControlled: true, builder: (_) => form),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await asentar();
    }

    await abrir(FormIngreso(onSave: (_) {}));
    await tester.enterText(find.byType(TextFormField).at(0), 'Efectivo');
    await tester.enterText(find.byType(TextFormField).at(1), '50000');
    await tester.tap(find.text('Sin asociar'));
    await asentar();
    await tester.tap(find.text('B').last);
    await asentar();
    await tester.tap(find.text('Guardar ingreso'));
    await asentar();
    expect(await tester.runAsync(() => saldo(b)), 50000);

    // Archivada: debe seguir apareciendo en el ingreso que la usa.
    final guardado = (await tester.runAsync(() async {
      await CuentasDao.archivarCuenta(b);
      return (await IngresosDao.instance.getIngresos(mes: 'all')).single;
    }))!;
    await abrir(FormIngreso(ingreso: guardado, onSave: (_) {}));
    expect(find.text('B'), findsOneWidget);
    expect(find.text('50000'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
