import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/balance_mes.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/reglas_extracto.dart';
import 'package:gastos_e_ingresos/core/resumen_mensual.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/screens/cuentas/hoja_diferencia.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/gasto_detectado_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;
  final db = DatabaseService.instance;
  final repo = LocalRepository.instance;
  final mes = mesActual();
  final hoy = DateTime.now().toIso8601String().substring(0, 10);
  late Directory dir;
  late int banco, ahorro;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('balance');
    db.documentsDirectoryProvider = () async => dir;
    await db.query('UPDATE cuentas SET activa = 0 RETURNING id');
    banco = await CuentasDao.crearCuenta('Banco', 1000);
    ahorro = await CuentasDao.crearCuenta('Ahorro', 0);
  });
  tearDown(() async {
    await db.cerrar();
    dir.deleteSync(recursive: true);
  });

  Future<BalanceMes> balance() async {
    final b = (await BalanceMes.cargar(mes))!;
    final cuentas = await CuentasDao.cuentasConSaldo();
    final real = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
    // Lo que se promete en pantalla: siempre termina en el saldo de las cuentas.
    expect(b.disponible, closeTo(real, 0.001));
    expect(b.apertura + b.entradas - b.salidas, closeTo(b.disponible, 0.001));
    // Y el detalle suma lo mismo que Inicio.
    final detalle = (await ResumenMensual.instance.detalleSalidas(mes)).grupos.values.expand((g) => g);
    expect(detalle.fold<double>(0, (a, g) => a + (g['monto'] as num)), closeTo(b.salidas, 0.001));
    return b;
  }

  Future<double> saldo(int id) async =>
      ((await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == id)['saldo'] as num).toDouble();
  Future<int> gasto(String nombre, double monto, {int? cuenta, int fijo = 0, String? notas}) => repo.createGastoFijo(
      {'categoria_id': 1, 'nombre': nombre, 'monto': monto, 'es_fijo': fijo, 'cuenta_id': cuenta, 'notas': notas});
  Future<int> ingreso(double monto, {int? cuenta}) => repo.createIngreso(
      {'categoria_id': 1, 'descripcion': 'Pago', 'monto': monto, 'es_fijo': 0, 'fecha': hoy, 'cuenta_id': cuenta});
  // Deja atrás el día de apertura, para que lo registrado hoy no sea «antes de empezar».
  Future<void> abiertaElMesPasado() async {
    await db.query("UPDATE cuentas SET creado_en = datetime('now', '-40 days') RETURNING id");
  }

  group('extracto', () {
    test('una cuota es del mes de su corte, no del de la fecha límite', () {
      expect(mesDeExtracto('2027-01-01', 20), '2026-12');
      expect(mesDeExtracto('2027-01-04', 15), '2026-12');
      expect(mesDeExtracto('2027-01-25', 5), '2027-01');
    });

    CuotaExtracto cuota(String vence, double valor, [String? pagada]) =>
        (tarjetaId: 1, diaCorte: 20, vencimiento: vence, pagada: pagada, valor: valor);

    test('usa el valor real del pago y no cuenta dos veces lo adelantado', () {
      final r = cuotasPorExtracto([
        cuota('2027-01-01', 100, '2026-12-30'),
        cuota('2027-02-01', 40, '2026-12-30'), // adelantada
        cuota('2027-02-01', 60),
      ], [(tarjetaId: 1, fecha: '2026-12-30T10:00:00', monto: 155)]);
      expect(r, {'2026-12': 155, '2027-01': 60});
    });

    test('un pago ya en el mes siguiente sigue siendo de su extracto', () {
      final r = cuotasPorExtracto(
          [cuota('2027-01-01', 100, '2027-01-01')], [(tarjetaId: 1, fecha: '2027-01-01T10:00:00', monto: 110)]);
      expect(r, {'2026-12': 110});
    });
  });

  group('balance', () {
    test('ingresos y gastos con cuenta explican todo el saldo', () async {
      await abiertaElMesPasado();
      await ingreso(500, cuenta: banco);
      await gasto('Mercado', 200, cuenta: banco);
      final b = await balance();
      expect((b.inicioMes, b.ingresos, b.gastos, b.porClasificar, b.disponible), (1000, 500, 200, 0, 1300));
    });

    test('un gasto sin cuenta queda por aclarar; con tarjeta no resta', () async {
      await abiertaElMesPasado();
      await gasto('Cine', 50);
      await gasto('Tienda', 70, notas: 'Auto-detectado · TC Banco');
      final b = await balance();
      expect((b.gastos, b.porClasificar, b.disponible), (50, 50, 1000));
      final d = await ResumenMensual.instance.detalleSalidas(mes);
      expect(d.aparte['Comprado con tarjeta']!.single['nombre'], 'Tienda');
      expect(b.salidas, 0); // anotado, pero el dinero sigue en las cuentas
    });

    test('lo registrado antes de abrir las cuentas no queda por aclarar', () async {
      await ingreso(3000);
      await gasto('Arriendo', 1800);
      final b = await balance();
      // Debían quedar 1200 y se abrió con 1000.
      expect((b.antes, b.porClasificar, b.disponible), (-200, 0, 1000));
      expect((b.entradas, b.salidas), (3000, 2000)); // la diferencia cuenta como salida
    });

    test('un gasto fijo sin pagar no resta, pero se espera en el mes', () async {
      await abiertaElMesPasado();
      final id = await gasto('Internet', 100, fijo: 1);
      await db.update('gastos_fijos', {'fecha_ultimo_pago': null}, where: 'id = ?', whereArgs: [id]);
      var b = await balance();
      expect((b.gastos, b.porPagar, b.disponible), (0, 100, 1000));
      expect((b.gastosPrevistos, b.pagosTarjetaPrevistos, b.salidasPrevistas), (100, 0, 100));
      await repo.pagarGastoFijo(id, cuentaId: banco);
      b = await balance();
      expect((b.gastos, b.porPagar, b.porClasificar, b.disponible), (100, 0, 0, 900));
    });

    test('sin usar cuentas no hay balance que mostrar', () async {
      await db.query('DELETE FROM cuentas RETURNING id');
      expect(await BalanceMes.cargar(mes), isNull);
    });
  });

  group('corregir saldo', () {
    setUp(abiertaElMesPasado);

    test('lo que falta queda como gasto sin identificar', () async {
      await CuentasDao.corregirSaldo(banco, 800);
      final b = await balance();
      expect((await saldo(banco), b.gastosSinIdentificar, b.porClasificar), (800, 200, 0));
    });

    test('lo que sobra queda como ingreso sin identificar', () async {
      await CuentasDao.corregirSaldo(banco, 1300);
      final b = await balance();
      expect((b.ingresos, b.porClasificar, b.disponible), (300, 0, 1300));
    });

    test('un gasto que ya estaba no se registra dos veces', () async {
      final id = await gasto('Internet', 110);
      expect([for (final c in await CuentasDao.sinCuenta(entrada: false, fecha: hoy)) c['id']], [id]);
      await CuentasDao.corregirSaldo(banco, 825, incluidos: [id]);
      final b = await balance();
      expect((b.gastos, b.gastosSinIdentificar, b.porClasificar, b.disponible), (110, 65, 0, 825));
      expect(await CuentasDao.sinCuenta(entrada: false, fecha: hoy), isEmpty);
    });

    test('lo que se pasó a otra cuenta es transferencia', () async {
      await CuentasDao.corregirSaldo(banco, 700, otraCuentaId: ahorro);
      final b = await balance();
      expect((await saldo(banco), await saldo(ahorro), b.salidas, b.disponible), (700, 300, 0, 1000));
    });

    test('la primera vez es el saldo inicial, no un ingreso', () async {
      await CuentasDao.corregirSaldo(ahorro, 400);
      final b = await balance();
      expect((b.ingresos, b.antes, b.porClasificar, b.disponible), (0, 400, 0, 1400));
    });

    test('aclarar una corrección antigua no mueve el saldo', () async {
      final id = await gasto('Internet', 110);
      final ajuste = await CuentasDao.registrarMovimiento(
          cuentaId: banco, tipo: CuentasDao.ajuste, monto: -175.06, descripcion: 'Corrección de saldo');
      final antes = await balance();
      expect(antes.porClasificar, closeTo(-65.06, 0.001));
      expect(antes.salidas, closeTo(175.06, 0.001));
      await CuentasDao.registrarDiferencia(cuentaId: banco, diferencia: -175.06, incluidos: [id], ajusteId: ajuste);
      final b = await balance();
      expect(b.disponible, closeTo(antes.disponible, 0.001));
      expect(b.gastosSinIdentificar, closeTo(65.06, 0.001));
      expect(b.porClasificar, closeTo(0, 0.001));
    });
  });

  test('editar el monto de un gasto también corrige la cuenta', () async {
    final id = await gasto('Mercado', 200, cuenta: banco);
    await repo.updateGastoFijo(id, {'categoria_id': 1, 'nombre': 'Mercado', 'monto': 250.0, 'es_fijo': 0});
    expect(await saldo(banco), 750);
    await repo.updateGastoFijo(
        id, {'categoria_id': 1, 'nombre': 'Mercado', 'monto': 250.0, 'es_fijo': 0, 'cuenta_id': ahorro});
    expect((await saldo(banco), await saldo(ahorro)), (1000, -250));
    await repo.deleteGastoFijo(id);
    expect(await saldo(ahorro), 0);
  });

  test('borrar un gasto fijo conserva los pagos de meses anteriores', () async {
    final id = await gasto('Internet', 100, cuenta: banco, fijo: 1);
    await db.insert('movimientos_cuenta', {
      'cuenta_id': banco, 'tipo': 'GASTO', 'monto': 100.0, 'fecha': '2020-01-05T12:00:00',
      'ref_tabla': 'gastos_fijos', 'ref_id': id,
    });
    await repo.deleteGastoFijo(id);
    expect(await saldo(banco), 900);
  });

  group('tarjeta', () {
    late int tarjeta;
    final quotas = <int>[];
    setUp(() async {
      await abiertaElMesPasado();
      tarjeta = await db.insert('tarjetas_credito', {
        'banco': 'Banco', 'nombre_tarjeta': 'Visa', 'cupo_total': 2000, 'cupo_disponible': 1000, 'fecha_corte': 20,
      });
      final compra = await db.insert('compras_tarjeta', {
        'tarjeta_id': tarjeta, 'descripcion': 'TV', 'monto_total': 600.0, 'num_cuotas': 2, 'saldo_capital': 600,
        'cuota_actual': 1, 'fecha_compra': '2026-01-01',
      });
      quotas.clear();
      final ahora = DateTime.now();
      for (var i = 1; i <= 2; i++) {
        quotas.add(await db.insert('cuotas_amortizacion', {
          'compra_id': compra, 'tarjeta_id': tarjeta, 'numero_cuota': i, 'valor_cuota': 300.0, 'valor_capital': 300.0,
          'valor_interes': 0, 'saldo_inicial': 300, 'saldo_final': 0, 'estado': 'PENDIENTE',
          'fecha_vencimiento': DateTime.utc(ahora.year, ahora.month + i, 1).toIso8601String().substring(0, 10),
        }));
      }
    });

    test('se resta el pago real, también lo que pasa de la cuota', () async {
      expect((await balance()).porPagar, 300);
      await repo.registrarPagoTarjeta(tarjetaId: tarjeta, monto: 350, cuentaId: banco);
      final b = await balance();
      expect((b.pagosTarjeta, b.porPagar, b.disponible), (350, 0, 650));
      final p = (await repo.getPagosTarjeta(mes)).single;
      expect((p['monto'], p['cuotas'], p['sin_cuenta']), (350, 1, 0));
      expect((await ResumenMensual.instance.capacidad(mes))['cuotas_tarjetas_mes'], 350);
    });

    test('deshacer una cuota marcada por error', () async {
      final compra = (await db.query('SELECT id FROM compras_tarjeta')).first['id'] as int;
      for (final q in quotas) {
        await repo.pagarCuota(tarjeta, compra, q);
      }
      expect((await repo.getPagosTarjeta(mes)).single['sin_cuenta'], 1);
      expect((await repo.deshacerPagoCuota(quotas.first))['ok'], false); // antes la última
      expect([for (final q in await repo.getCuotasPagadas(tarjeta)) q['id']], [quotas.last]);
      expect((await repo.deshacerPagoCuota(quotas.last))['ok'], true);
      final c = (await db.query('SELECT saldo_capital, cuota_actual FROM compras_tarjeta')).single;
      expect((c['saldo_capital'], c['cuota_actual']), (300, 2));
      expect((await db.query('SELECT cupo_disponible AS d FROM tarjetas_credito')).single['d'], 1300);
      expect((await repo.deshacerPagoCuota(quotas.last))['ok'], false);
    });
  });

  group('pantallas', () {
    Future<void> asentar(WidgetTester t) async {
      for (var i = 0; i < 10; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<void> abrir(WidgetTester t, Widget hoja) async {
      t.view.physicalSize = const Size(1200, 3400);
      addTearDown(t.view.reset);
      await t.pumpWidget(ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (c) => TextButton(
                onPressed: () => showModalBottomSheet<void>(context: c, isScrollControlled: true, builder: (_) => hoja),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('abrir'));
      await asentar(t);
    }

    testWidgets('corregir ofrece el gasto sin cuenta y guarda solo el resto', (t) async {
      final cuenta = (await t.runAsync(() async {
        await abiertaElMesPasado();
        await gasto('Internet', 110);
        return (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == banco);
      }))!;
      await abrir(t, HojaDiferencia(cuenta: cuenta));
      await t.enterText(find.byType(TextField), '825');
      await asentar(t);
      await t.tap(find.text('Internet'));
      await asentar(t);
      expect(find.textContaining('«Sin identificar»'), findsOneWidget);
      await t.tap(find.text('Guardar'));
      await asentar(t);
      expect(t.takeException(), isNull);
      final b = (await t.runAsync(balance))!;
      expect((b.gastos, b.gastosSinIdentificar, b.disponible), (110, 65, 825));
    });

    testWidgets('el aviso que llega después pone nombre a lo sin identificar', (t) async {
      const aviso = {
        'app_label': 'Banco', 'titulo': 'Banco', 'cuerpo': r'Compraste $200 en TIENDA EJEMPLO',
        'comercio': 'TIENDA EJEMPLO', 'monto': 200.0, 'tipo_tarjeta': 'debito',
      };
      final c = (await t.runAsync(() async {
        await abiertaElMesPasado();
        await CuentasDao.corregirSaldo(banco, 800);
        return TransactionClassifier.classify(aviso);
      }))!;
      await abrir(t, GastoDetectadoDialog(rawData: aviso, pendingIndex: -1, classification: c, onDone: () {}));
      expect(find.textContaining('Es la corrección de saldo'), findsOneWidget);
      await t.tap(find.text('Guardar gasto'));
      await asentar(t);
      expect(t.takeException(), isNull);
      final b = (await t.runAsync(balance))!;
      expect((b.gastos, b.gastosSinIdentificar, b.disponible), (200, 0, 800));
    });
  });
}
