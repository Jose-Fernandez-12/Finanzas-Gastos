import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/providers/datos_version_provider.dart';
import 'package:gastos_e_ingresos/providers/inicio_alertas_provider.dart';
import 'package:gastos_e_ingresos/screens/dashboard/inicio_widgets_tablero.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/gasto_detectado_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  group('TransactionClassifier — retiros ATM y categorías de ingreso', () {
    test('esRetiroAtm detecta tipo_tarjeta retiro_atm y patrones de cajero/ATM/corresponsal', () {
      expect(
        TransactionClassifier.esRetiroAtm({'tipo_tarjeta': 'retiro_atm', 'cuerpo': 'Movimiento \$60.000'}),
        isTrue,
      );
      expect(
        TransactionClassifier.esRetiroAtm({'tipo_tarjeta': 'debito', 'cuerpo': r'Sacaste $60000 en cajero'}),
        isTrue,
      );
      expect(
        TransactionClassifier.esRetiroAtm({'tipo_tarjeta': 'debito', 'cuerpo': r'Retiraste $200.000'}),
        isTrue,
      );
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'debito',
          'cuerpo': r'Bancolombia te informa Retiro por $150,000 en cajero automatico',
        }),
        isTrue,
      );
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'debito',
          'cuerpo': r'Retiro por $80.000 en corresponsal bancario',
        }),
        isTrue,
      );
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'debito',
          'cuerpo': 'Retiro de \$100.000\nen ATM Bancolombia',
        }),
        isTrue,
      );
    });

    test('esRetiroAtm excluye explícitamente avances de tarjeta y compras normales', () {
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'credito_avance',
          'cuerpo': r'Avance de efectivo por $300.000 en cajero ATM',
        }),
        isFalse,
      );
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'retiro_atm',
          'cuerpo': r'Avance por $500.000 en cajero',
        }),
        isFalse,
      );
      expect(
        TransactionClassifier.esRetiroAtm({
          'tipo_tarjeta': 'debito',
          'cuerpo': r'Pagaste $50.000 a EXITO desde tu cuenta',
        }),
        isFalse,
      );
    });

    test('suggestIncomeCategoryId clasifica Salario, Negocio, Inversiones y Otros', () {
      expect(TransactionClassifier.suggestIncomeCategoryId('Pago de nómina EMPRESA SAS'), 1);
      expect(TransactionClassifier.suggestIncomeCategoryId('Quincena abril'), 1);
      expect(TransactionClassifier.suggestIncomeCategoryId('Salario mensual'), 1);
      expect(TransactionClassifier.suggestIncomeCategoryId('Sueldo'), 1);
      expect(TransactionClassifier.suggestIncomeCategoryId('Prima de servicios'), 1);

      expect(TransactionClassifier.suggestIncomeCategoryId('Venta mostrador'), 2);
      expect(TransactionClassifier.suggestIncomeCategoryId('Pago cliente Laura'), 2);
      expect(TransactionClassifier.suggestIncomeCategoryId('Mi negocio'), 2);
      expect(TransactionClassifier.suggestIncomeCategoryId('Factura #1042'), 2);

      expect(TransactionClassifier.suggestIncomeCategoryId('Rendimientos Cajita Nu'), 3);
      expect(TransactionClassifier.suggestIncomeCategoryId('Dividendos Ecopetrol'), 3);
      expect(TransactionClassifier.suggestIncomeCategoryId('Interés mensual cuenta'), 3);
      expect(TransactionClassifier.suggestIncomeCategoryId('Vencimiento CDT Bancolombia'), 3);

      // Transferencias de personas NO deben caer en Salario (1)
      expect(TransactionClassifier.suggestIncomeCategoryId('NHORELYS'), 4);
      expect(TransactionClassifier.suggestIncomeCategoryId('ANGIE PAOLA'), 4);
      expect(TransactionClassifier.suggestIncomeCategoryId('Transferencia recibida'), 4);
      expect(TransactionClassifier.suggestIncomeCategoryId('ACDTX'), 4);
      expect(TransactionClassifier.suggestIncomeCategoryId(''), 4);
    });
  });

  group('gastoDetectadoPendienteProvider', () {
    test('devuelve null si no hay pendientes válidas y filtra pagos rechazados o monto <= 0', () async {
      final container = ProviderContainer(
        overrides: [
          pendingTransactionsFetcherProvider.overrideWithValue(() async => [
                {
                  'app_label': 'Rappi Pay',
                  'titulo': 'Pago rechazado',
                  'cuerpo': r'Faltan fondos para pagar $45.000 en Rappi',
                  'comercio': 'Rappi',
                  'monto': 45000.0,
                  'timestamp': '2026-04-10 10:00:00',
                },
                {
                  'app_label': 'Nequi',
                  'titulo': 'Movimiento',
                  'cuerpo': 'Sin monto',
                  'comercio': 'Nequi',
                  'monto': 0,
                  'timestamp': '2026-04-10 10:01:00',
                },
              ]),
        ],
      );
      addTearDown(container.dispose);

      final res = await container.read(gastoDetectadoPendienteProvider.future);
      expect(res, isNull);
    });

    test('mapea la última pendiente válida a claves de AvisoGastoDetectado y reacciona a datosVersionProvider', () async {
      var lista = <Map<String, dynamic>>[
        {
          'app_label': 'Nequi',
          'titulo': 'Compra',
          'cuerpo': r'Pagaste $20.000 en D1',
          'comercio': 'D1',
          'monto': 20000.0,
          'timestamp': '2026-04-10 09:00:00',
        },
        {
          'app_label': 'Nu',
          'titulo': 'Compra aprobada',
          'cuerpo': r'Compra de $85.000 en EXITO',
          'comercio': 'EXITO',
          'monto': 85000.0,
          'tipo_tarjeta': 'credito',
          'timestamp': '2026-04-10 12:30:00',
        },
        {
          'app_label': 'Bancolombia',
          'titulo': 'Transacción rechazada',
          'cuerpo': r'Saldo insuficiente para pagar $99.000',
          'comercio': 'Tienda',
          'monto': 99000.0,
          'timestamp': '2026-04-10 13:00:00',
        },
      ];

      final container = ProviderContainer(
        overrides: [
          pendingTransactionsFetcherProvider.overrideWithValue(() async => lista),
        ],
      );
      addTearDown(container.dispose);

      final primero = await container.read(gastoDetectadoPendienteProvider.future);
      expect(primero, isNotNull);
      expect(primero!['comercio_detectado'], 'EXITO');
      expect(primero['monto_detectado'], 85000.0);
      expect(primero['creado_en'], '2026-04-10 12:30:00');
      expect(primero['app_label'], 'Nu');
      expect(primero['pending_count'], 2);

      // Al limpiar la cola y subir datosVersionProvider, el provider se actualiza a null.
      lista = [];
      container.read(datosVersionProvider.notifier).subir();
      final despues = await container.read(gastoDetectadoPendienteProvider.future);
      expect(despues, isNull);
    });

    testWidgets('AvisoGastoDetectado renderiza sin cambios el mapa de gastoDetectadoPendienteProvider', (t) async {
      final container = ProviderContainer(
        overrides: [
          pendingTransactionsFetcherProvider.overrideWithValue(() async => [
                {
                  'app_label': 'Nu',
                  'titulo': 'Compra',
                  'cuerpo': r'Compra de $55.000 en CREPES',
                  'comercio': 'CREPES',
                  'monto': 55000.0,
                  'timestamp': '2026-04-12 18:45:00',
                },
              ]),
        ],
      );
      addTearDown(container.dispose);

      final gasto = (await container.read(gastoDetectadoPendienteProvider.future))!;
      await t.pumpWidget(MaterialApp(home: Scaffold(body: AvisoGastoDetectado(gasto: gasto))));
      expect(find.text('Detectamos un gasto'), findsOneWidget);
      expect(find.textContaining('CREPES'), findsOneWidget);
      expect(find.textContaining('2026-04-12 18:45:00'), findsOneWidget);
    });
  });

  group('GastoDetectadoDialog — integración real con SQLite', () {
    final db = DatabaseService.instance;
    late Directory dir;
    late int bancolombiaId, nequiId, efectivoId, nuTarjetaId;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('notif_captura');
      db.documentsDirectoryProvider = () async => dir;
      // Las cuentas por defecto se siembran en _onCreate: Bancolombia, Nequi, Efectivo
      final cuentas = await CuentasDao.cuentasConSaldo();
      bancolombiaId = cuentas.firstWhere((c) => c['banco_clave'] == 'bancolombia')['id'] as int;
      nequiId = cuentas.firstWhere((c) => c['banco_clave'] == 'nequi')['id'] as int;
      efectivoId = cuentas.firstWhere((c) => c['banco_clave'] == 'efectivo')['id'] as int;
      await db.update('cuentas', {'saldo_inicial': 1000000.0}, where: 'id = ?', whereArgs: [bancolombiaId]);
      await db.update('cuentas', {'saldo_inicial': 500000.0}, where: 'id = ?', whereArgs: [nequiId]);
      await db.update('cuentas', {'saldo_inicial': 20000.0}, where: 'id = ?', whereArgs: [efectivoId]);

      nuTarjetaId = await db.insert('tarjetas_credito', {
        'banco': 'Nu',
        'nombre_tarjeta': 'Nu Crédito',
        'cupo_total': 1000000.0,
        'cupo_disponible': 1000000.0,
        'fecha_corte': 15,
        'fecha_pago': 4,
        'tasa_interes_mensual': 2.07,
        'cupo_avances_total': 500000.0,
      });
    });

    tearDown(() async {
      await db.cerrar();
      dir.deleteSync(recursive: true);
    });

    Future<void> asentar(WidgetTester t) async {
      for (var i = 0; i < 12; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    Future<ClassifiedTransaction> abrirDialogo(
      WidgetTester t,
      Map<String, dynamic> aviso, {
      int pendingIndex = -1,
      VoidCallback? onDone,
    }) async {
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
                  builder: (_) => GastoDetectadoDialog(
                    rawData: aviso,
                    pendingIndex: pendingIndex,
                    classification: c,
                    onDone: onDone ?? () {},
                  ),
                ),
                child: const Text('abrir'),
              ),
            ),
          ),
        ),
      ));
      await t.tap(find.text('abrir'));
      await asentar(t);
      return c;
    }

    Future<void> tapVisible(WidgetTester t, Finder finder) async {
      await t.ensureVisible(finder);
      await t.pump();
      await t.tap(finder);
      await asentar(t);
    }

    Future<double> saldoCuenta(int id) async =>
        ((await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == id)['saldo'] as num).toDouble();

    testWidgets('compra con tarjeta crea compras_tarjeta + N cuotas_amortizacion, reduce cupo y 0 gastos_fijos', (t) async {
      const avisoCompraTc = {
        'app_label': 'Nu',
        'package_name': 'com.nu.production',
        'titulo': 'Compra aprobada',
        'cuerpo': r'Compra de $300.000 en EXITO CALLE 80 aprobada',
        'comercio': 'EXITO CALLE 80',
        'monto': 300000.0,
        'tipo_tarjeta': 'credito',
        'timestamp': '2026-04-10 14:22:00',
      };

      final c = await abrirDialogo(t, avisoCompraTc);
      expect(c.route, TransactionRoute.creditCard);
      expect(find.text('Nu · Nu Crédito'), findsOneWidget);
      expect(find.text('Alimentación'), findsOneWidget);
      expect(find.text('3 cuotas'), findsOneWidget);

      await tapVisible(t, find.text('3 cuotas'));
      await tapVisible(t, find.text('Guardar compra'));
      expect(t.takeException(), isNull);

      final resultado = (await t.runAsync(() async {
        final compras = await db.query('SELECT * FROM compras_tarjeta');
        final cuotas = await db.query('SELECT * FROM cuotas_amortizacion');
        final gastos = await db.query('SELECT * FROM gastos_fijos');
        final tarjeta = (await db.query('SELECT * FROM tarjetas_credito WHERE id = ?', [nuTarjetaId])).single;
        return (compras, cuotas, gastos, tarjeta);
      }))!;

      final (compras, cuotas, gastos, tarjeta) = resultado;
      expect(compras, hasLength(1));
      expect(compras.first['tarjeta_id'], nuTarjetaId);
      expect(compras.first['monto_total'], 300000.0);
      expect(compras.first['num_cuotas'], 3);
      expect(compras.first['categoria_id'], TransactionClassifier.catAlimentacion);
      expect(compras.first['fecha_compra'], '2026-04-10');
      expect(compras.first['es_avance'], 0);
      expect((compras.first['tasa_interes_mensual'] as num).toDouble(), closeTo(0.0207, 1e-6));

      expect(cuotas, hasLength(3));
      expect((tarjeta['cupo_disponible'] as num).toDouble(), closeTo(700000.0, 0.01));
      expect(gastos, isEmpty);
    });

    testWidgets('avance de efectivo auto-activa toggle y no se clasifica como retiro ATM', (t) async {
      const avisoAvance = {
        'app_label': 'Nu',
        'package_name': 'com.nu.production',
        'titulo': 'Avance de efectivo',
        'cuerpo': r'Avance de efectivo por $200.000 en cajero ATM',
        'comercio': 'Avance cajero',
        'monto': 200000.0,
        'tipo_tarjeta': 'credito_avance',
        'timestamp': '2026-04-11 09:00:00',
      };

      final c = await abrirDialogo(t, avisoAvance);
      expect(c.route, TransactionRoute.creditCard);
      final switchWidget = t.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Es avance de efectivo'));
      expect(switchWidget.value, isTrue);

      await tapVisible(t, find.text('Guardar compra'));
      expect(t.takeException(), isNull);

      final compras = (await t.runAsync(() => db.query('SELECT * FROM compras_tarjeta')))!;
      expect(compras, hasLength(1));
      expect(compras.first['es_avance'], 1);
      expect(compras.first['descripcion'], '(Avance) Avance cajero');
      expect(compras.first['comercio'], 'Avance en efectivo');
    });

    testWidgets('compra con tarjeta con cupo insuficiente muestra snackbar y NO descarta la pendiente', (t) async {
      const channel = MethodChannel('gastos_app/notification_control');
      final dismissCalls = <MethodCall>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'dismissPendingTransaction') dismissCalls.add(call);
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      const avisoExcedeCupo = {
        'app_label': 'Nu',
        'package_name': 'com.nu.production',
        'titulo': 'Compra aprobada',
        'cuerpo': r'Compra de $1.500.000 en APPLE',
        'comercio': 'APPLE',
        'monto': 1500000.0,
        'tipo_tarjeta': 'credito',
        'timestamp': '2026-04-12 10:00:00',
      };

      var doneCalled = false;
      await abrirDialogo(t, avisoExcedeCupo, pendingIndex: 0, onDone: () => doneCalled = true);
      await tapVisible(t, find.text('Guardar compra'));

      expect(find.textContaining('Cupo insuficiente'), findsOneWidget);
      expect(dismissCalls, isEmpty);
      expect(doneCalled, isFalse);
      // El diálogo sigue abierto (el botón Guardar compra sigue visible)
      expect(find.text('Guardar compra'), findsOneWidget);
      final compras = (await t.runAsync(() => db.query('SELECT * FROM compras_tarjeta')))!;
      expect(compras, isEmpty);
    });

    testWidgets('detecta duplicado reciente en compras_tarjeta y exige confirmación', (t) async {
      await t.runAsync(() => db.insert('compras_tarjeta', {
            'tarjeta_id': nuTarjetaId,
            'descripcion': 'EXITO',
            'monto_total': 120000.0,
            'num_cuotas': 1,
            'fecha_compra': '2026-04-10',
            'saldo_capital': 120000.0,
            'notas': 'Auto-detectado · Google Pay',
          }));

      const avisoDup = {
        'app_label': 'Nu',
        'package_name': 'com.nu.production',
        'titulo': 'Compra aprobada',
        'cuerpo': r'Compra de $120.000 en EXITO',
        'comercio': 'EXITO',
        'monto': 120000.0,
        'tipo_tarjeta': 'credito',
        'timestamp': '2026-04-10 14:25:00',
      };

      await abrirDialogo(t, avisoDup);
      expect(find.text('¿Ya lo registraste?'), findsOneWidget);
      await tapVisible(t, find.text('Guardar compra'));
      expect(find.text('Guardar igualmente'), findsOneWidget);

      final compras = (await t.runAsync(() => db.query('SELECT * FROM compras_tarjeta')))!;
      expect(compras, hasLength(1));
    });

    testWidgets('ingreso de persona preselecciona Otros (4) y permite elegir otra categoría', (t) async {
      const avisoPersona = {
        'app_label': 'Nequi',
        'package_name': 'com.nequi.MobileApp',
        'titulo': 'Nequi',
        'cuerpo': r'NHORELYS te envió $75.000',
        'comercio': 'NHORELYS',
        'monto': 75000.0,
        'tipo_tarjeta': 'ingreso',
      };

      await abrirDialogo(t, avisoPersona);
      // Pre-seleccionado como Otros (NO Salario)
      expect(find.text('Otros'), findsOneWidget);

      // Cambiar categoría a Inversiones (id 3)
      await t.tap(find.text('Otros'));
      await asentar(t);
      await t.tap(find.text('Inversiones').last);
      await asentar(t);

      await tapVisible(t, find.text('Guardar ingreso'));
      expect(t.takeException(), isNull);

      final ingresos = (await t.runAsync(() => db.query('SELECT * FROM ingresos')))!;
      expect(ingresos, hasLength(1));
      expect(ingresos.first['categoria_id'], TransactionClassifier.catIngInversiones);
    });

    testWidgets('gasto simple permite cambiar la categoría preseleccionada y persiste categoria_id != 1', (t) async {
      const avisoGasto = {
        'app_label': 'Nequi',
        'package_name': 'com.nequi.MobileApp',
        'titulo': 'Pago',
        'cuerpo': r'Pagaste $25.000 en UBER *TRIP',
        'comercio': 'UBER *TRIP',
        'monto': 25000.0,
        'tipo_tarjeta': 'debito',
      };

      await abrirDialogo(t, avisoGasto);
      expect(find.text('Transporte'), findsOneWidget);

      await t.tap(find.text('Transporte'));
      await asentar(t);
      await t.tap(find.text('Entretenimiento').last);
      await asentar(t);

      await tapVisible(t, find.text('Guardar gasto'));
      expect(t.takeException(), isNull);

      final gastos = (await t.runAsync(() => db.query('SELECT * FROM gastos_fijos')))!;
      expect(gastos, hasLength(1));
      expect(gastos.first['categoria_id'], TransactionClassifier.catEntretenimiento);
    });

    testWidgets('retiro ATM transfiere Nequi -> Efectivo con 0 gastos_fijos', (t) async {
      const avisoRetiroNequi = {
        'app_label': 'Nequi',
        'package_name': 'com.nequi.MobileApp',
        'titulo': 'Nequi',
        'cuerpo': r'Sacaste $60000 en cajero',
        'comercio': 'Retiro en cajero',
        'monto': 60000.0,
        'tipo_tarjeta': 'retiro_atm',
      };

      final c = await abrirDialogo(t, avisoRetiroNequi);
      expect(c.route, TransactionRoute.atmWithdrawal);
      expect(find.text('Retiro en cajero detectado'), findsOneWidget);
      expect(find.text('Cuenta origen'), findsOneWidget);
      expect(find.text('Cuenta destino'), findsOneWidget);
      expect(find.text('Nequi'), findsOneWidget);
      expect(find.text('Efectivo'), findsOneWidget);

      await tapVisible(t, find.text('Guardar transferencia'));
      expect(t.takeException(), isNull);

      final res = (await t.runAsync(() async => (
            await saldoCuenta(nequiId),
            await saldoCuenta(efectivoId),
            (await db.query('SELECT * FROM gastos_fijos')).length,
            (await db.query('SELECT * FROM ingresos')).length,
          )))!;

      expect(res.$1, closeTo(440000.0, 0.01));
      expect(res.$2, closeTo(80000.0, 0.01));
      expect(res.$3, 0);
      expect(res.$4, 0);
    });

    testWidgets('retiro ATM con menos de 2 cuentas hace fallback a gasto simple sin fallar', (t) async {
      await t.runAsync(() async {
        await CuentasDao.archivarCuenta(bancolombiaId);
        await CuentasDao.archivarCuenta(efectivoId);
      });

      const avisoRetiroLegacy = {
        'app_label': 'Nequi',
        'package_name': 'com.nequi.MobileApp',
        'titulo': 'Nequi',
        'cuerpo': r'Sacaste $40000',
        'comercio': 'Retiro en cajero',
        'monto': 40000.0,
        'tipo_tarjeta': 'debito',
      };

      final c = await abrirDialogo(t, avisoRetiroLegacy);
      expect(c.route, TransactionRoute.atmWithdrawal);
      // Con 1 sola cuenta activa, cae a gasto simple
      expect(find.text('Guardar gasto'), findsOneWidget);

      await tapVisible(t, find.text('Guardar gasto'));
      expect(t.takeException(), isNull);

      final res = (await t.runAsync(() async => (
            await saldoCuenta(nequiId),
            (await db.query('SELECT * FROM gastos_fijos')).length,
          )))!;
      expect(res.$1, closeTo(460000.0, 0.01));
      expect(res.$2, 1);
    });
  });
}
