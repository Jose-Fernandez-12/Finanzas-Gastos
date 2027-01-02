import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/ahorros_dao.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_cobrar_dao.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/models/cuenta_cobrar.dart';
import 'package:gastos_e_ingresos/providers/patrimonio_provider.dart';
import 'package:gastos_e_ingresos/screens/ahorros_screen.dart';
import 'package:gastos_e_ingresos/screens/cuentas_cobrar_screen.dart';
import 'package:gastos_e_ingresos/screens/cuentas_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbService = DatabaseService.instance;
  final repo = LocalRepository.instance;
  late Directory dir;

  setUpAll(() async {
    await initializeDateFormatting('es');
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('cajitas_cobrar_');
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = () async => dir;
    await dbService.database;
  });

  tearDown(() async {
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = null;
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  Future<double> saldoCuenta(int cuentaId) async {
    final row = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId);
    return (row['saldo'] as num).toDouble();
  }

  Future<void> asentar(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await tester.pump(const Duration(milliseconds: 80));
    }
    await tester.pumpAndSettle();
  }

  group('patrimonioProvider — excluye cajitas virtuales (sin doble conteo)', () {
    test('actual.ahorros y serie mensual excluyen bolsillos con cuenta_id IS NOT NULL', () async {
      final db = await dbService.database;
      // Limpiar cuentas por defecto para aislar cifras exactas.
      await db.execute('DELETE FROM movimientos_cuenta');
      await db.execute('DELETE FROM cuentas');
      final nuId = await CuentasDao.crearCuenta('Nu Ahorros', 1000000);

      await repo.createAhorro({
        'nombre': 'Cajita Impuestos',
        'meta_monto': 800000.0,
        'cuenta_id': nuId,
      });
      await repo.createAhorro({
        'nombre': 'CDT Externo',
        'meta_monto': 500000.0,
      });

      final bolsillos = await AhorrosDao.instance.getAhorros();
      final cajita = bolsillos.firstWhere((b) => b.nombre == 'Cajita Impuestos');
      final externo = bolsillos.firstWhere((b) => b.nombre == 'CDT Externo');

      final ahora = DateTime.now();
      final fechaHoy = ahora.toIso8601String().split('T')[0];

      // Aporte a cajita en el mes actual: NO debe sumar a ahorros ni tocar saldo de cuenta.
      await repo.createAporte(cajita.id, {
        'monto': 300000.0,
        'descripcion': 'Apartado impuestos',
        'fecha': fechaHoy,
        'cuenta_id': nuId,
      });
      // Aporte a bolsillo externo en el mes actual (sin mover cuenta para aislar delta).
      await repo.createAporte(externo.id, {
        'monto': 200000.0,
        'descripcion': 'Aporte CDT',
        'fecha': fechaHoy,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final datos = await container.read(patrimonioProvider.future);
      expect(datos.actual.cuentas, closeTo(1000000, 0.01));
      expect(datos.actual.ahorros, closeTo(200000, 0.01));
      expect(datos.actual.liquidoNeto, closeTo(1200000, 0.01));
      expect(datos.ahorros.map((e) => e.nombre).toList(), ['CDT Externo']);

      // El cierre del mes anterior debe tener ahorros = 0 (no negativo ni alterado por la cajita).
      expect(datos.serie.length, greaterThanOrEqualTo(2));
      final mesAnterior = datos.serie[datos.serie.length - 2];
      expect(mesAnterior.valores.ahorros, closeTo(0, 0.01));
      expect(mesAnterior.valores.cuentas, closeTo(1000000, 0.01));
      // La variación del último mes debe ser únicamente los 200k del bolsillo externo.
      expect(datos.variacionUltimoMes, closeTo(200000, 0.01));
    });
  });

  group('CuentasScreen y CuentaDetalleScreen — apartado y switch GMF', () {
    testWidgets('CuentasScreen muestra Apartado vs Disponible libre y switch GMF persiste', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      late int nuId;
      await tester.runAsync(() async {
        final db = await dbService.database;
        await db.execute('DELETE FROM movimientos_cuenta');
        await db.execute('DELETE FROM cuentas');
        nuId = await CuentasDao.crearCuenta('Nu Cuenta', 1000000);
        await CuentasDao.crearCuenta('Efectivo', 200000, tipo: 'efectivo');

        await repo.createAhorro({
          'nombre': 'Cajita Viaje',
          'meta_monto': 1000000.0,
          'cuenta_id': nuId,
        });
        final cajita = (await AhorrosDao.instance.getAhorros()).single;
        await repo.createAporte(cajita.id, {
          'monto': 350000.0,
          'fecha': '2027-01-05',
          'descripcion': 'Apartado',
        });
      });

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: CuentasScreen()),
      ));
      await asentar(tester);

      // En lista y héroe aparece apartado y disponible libre.
      expect(find.textContaining('Apartado en metas:'), findsWidgets);
      expect(find.textContaining('Disponible libre:'), findsWidgets);
      expect(find.textContaining(formatCOP(350000)), findsWidgets);
      expect(find.textContaining(formatCOP(650000)), findsWidgets);

      // Entrar a detalle de Nu Cuenta.
      await tester.tap(find.text('Nu Cuenta'));
      await asentar(tester);

      expect(find.text('APARTADO EN METAS'), findsOneWidget);
      expect(find.text('DISPONIBLE LIBRE'), findsOneWidget);
      expect(find.text('Exenta de 4×1000 (GMF)'), findsOneWidget);

      final switchFinder = find.byType(SwitchListTile);
      expect(tester.widget<SwitchListTile>(switchFinder).value, isTrue);

      await tester.tap(switchFinder);
      await asentar(tester);

      expect(tester.widget<SwitchListTile>(switchFinder).value, isFalse);
      final row = await tester.runAsync(
        () async => (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == nuId),
      );
      expect(row!['exenta_gmf'], 0);
      expect(tester.takeException(), isNull);
    });
  });

  group('AhorrosScreen — cajitas vinculadas, retiros e historial', () {
    testWidgets('cajita vinculada aporta/retira sin doble débito, valida tope y borra desde historial',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      late int nuId;
      await tester.runAsync(() async {
        final db = await dbService.database;
        await db.execute('DELETE FROM movimientos_cuenta');
        await db.execute('DELETE FROM cuentas');
        nuId = await CuentasDao.crearCuenta('Nu Cajitas', 1000000);
      });

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: AhorrosScreen()),
      ));
      await asentar(tester);

      // Crear meta vinculada a Nu Cajitas desde _FormAhorro.
      await tester.tap(find.text('Nueva meta'));
      await asentar(tester);

      expect(
        find.text('El dinero sigue dentro de tu cuenta; se separa como apartado sin descontarlo dos veces.'),
        findsOneWidget,
      );

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Cajita Laptop');
      await tester.enterText(fields.at(1), '2000000');
      await tester.tap(find.text('Ninguna (ahorro aparte)'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Nu Cajitas').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear meta'));
      await asentar(tester);

      expect(find.text('Cajita · Nu Cajitas'), findsOneWidget);

      // Aportar 400.000: NO debe aparecer selector de cuenta.
      await tester.tap(find.text('Aportar'));
      await asentar(tester);
      expect(find.text('¿De qué cuenta sale?'), findsNothing);
      expect(find.textContaining('Cajita vinculada a Nu Cajitas'), findsOneWidget);

      await tester.enterText(find.byType(TextField), '400000');
      await tester.pump();
      await tester.tap(find.text('Abonar'));
      await asentar(tester);

      // Intentar retirar 500.000 (> 400.000) debe mostrar error y no guardar.
      await tester.tap(find.text('Retirar'));
      await asentar(tester);
      expect(find.text('¿A qué cuenta vuelve?'), findsNothing);
      await tester.enterText(find.byType(TextField), '500000');
      await tester.pump();
      expect(find.textContaining('Supera el saldo disponible'), findsOneWidget);
      final btnRetirar = find.widgetWithText(FilledButton, 'Retirar');
      expect(tester.widget<FilledButton>(btnRetirar).onPressed, isNull);

      // Retirar 150.000 válido.
      await tester.enterText(find.byType(TextField), '150000');
      await tester.pump();
      await tester.tap(btnRetirar);
      await asentar(tester);

      // Invariante: cero movimientos en cuenta bancaria y bolsillo en 250.000.
      final movs = await tester.runAsync(() => CuentasDao.movimientos(nuId));
      expect(movs, isEmpty);
      expect(await tester.runAsync(() => saldoCuenta(nuId)), closeTo(1000000, 0.01));
      var bolsillo = (await tester.runAsync(() => AhorrosDao.instance.getAhorros()))!.single;
      expect(bolsillo.cuentaId, nuId);
      expect(bolsillo.montoActual, closeTo(250000, 0.01));

      // Abrir historial y deshacer el retiro de 150.000 -> bolsillo vuelve a 400.000.
      await tester.tap(find.text('Historial'));
      await asentar(tester);
      expect(find.text('Retiro manual'), findsOneWidget);
      expect(find.text('Aporte manual'), findsOneWidget);

      await tester.tap(find.byTooltip('Eliminar movimiento').first);
      await asentar(tester);
      await tester.tap(find.text('Eliminar'));
      await asentar(tester);

      bolsillo = (await tester.runAsync(() => AhorrosDao.instance.getAhorros()))!.single;
      expect(bolsillo.montoActual, closeTo(400000, 0.01));
      expect(await tester.runAsync(() => CuentasDao.movimientos(nuId)), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('al llegar desde una meta de Inicio su tarjeta queda a la vista', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      final ultimo = (await tester.runAsync(() async {
        for (var i = 1; i <= 12; i++) {
          await dbService.insert('bolsillos_ahorro', {'nombre': 'Meta $i', 'meta_monto': 1000.0});
        }
        return (await AhorrosDao.instance.getAhorros()).last;
      }))!;
      await tester.pumpWidget(ProviderScope(child: MaterialApp(home: AhorrosScreen(resaltarId: ultimo.id))));
      await asentar(tester);
      await asentar(tester);
      expect(tester.getRect(find.text(ultimo.nombre)).top, inInclusiveRange(0, 2400 / 2.5 - 40));
      await tester.pumpWidget(const SizedBox());
      await asentar(tester);
    });

    testWidgets('bolsillo externo permite retirar hacia una cuenta y revertir desde historial', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      late int bancoId;
      late int bolsilloId;
      await tester.runAsync(() async {
        final db = await dbService.database;
        await db.execute('DELETE FROM movimientos_cuenta');
        await db.execute('DELETE FROM cuentas');
        bancoId = await CuentasDao.crearCuenta('Bancolombia', 1000000);
        await repo.createAhorro({'nombre': 'Fondo Externo', 'meta_monto': 1000000.0});
        bolsilloId = (await AhorrosDao.instance.getAhorros()).single.id;
        await repo.createAporte(bolsilloId, {
          'monto': 300000.0,
          'descripcion': 'Aporte inicial',
          'fecha': DateTime.now().subtract(const Duration(days: 1)).toIso8601String().split('T')[0],
          'cuenta_id': bancoId,
        });
      });
      expect(await tester.runAsync(() => saldoCuenta(bancoId)), closeTo(700000, 0.01));

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: AhorrosScreen()),
      ));
      await asentar(tester);

      await tester.tap(find.text('Retirar'));
      await asentar(tester);
      expect(find.text('¿A qué cuenta vuelve?'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '100000');
      await tester.pump();
      await tester.tap(find.text('Elige una cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bancolombia').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Retirar'));
      await asentar(tester);

      expect(await tester.runAsync(() => saldoCuenta(bancoId)), closeTo(800000, 0.01));
      var bolsillo = (await tester.runAsync(() => AhorrosDao.instance.getAhorros()))!.single;
      expect(bolsillo.montoActual, closeTo(200000, 0.01));

      // Borrar el retiro desde historial restaura bolsillo (300k) y banco (700k).
      await tester.tap(find.text('Historial'));
      await asentar(tester);
      await tester.tap(find.byTooltip('Eliminar movimiento').first);
      await asentar(tester);
      await tester.tap(find.text('Eliminar'));
      await asentar(tester);

      expect(await tester.runAsync(() => saldoCuenta(bancoId)), closeTo(700000, 0.01));
      bolsillo = (await tester.runAsync(() => AhorrosDao.instance.getAhorros()))!.single;
      expect(bolsillo.montoActual, closeTo(300000, 0.01));
      expect(tester.takeException(), isNull);
    });
  });

  group('CuentasCobrarScreen — cronograma, undo de pagos y WhatsApp', () {
    test('calcularCronograma divide 9M/12 = 750k, soporta periodicidades y estados', () {
      final cuenta = CuentaCobrar(
        id: 1,
        nombreDeudor: 'Carlos',
        montoTotal: 9000000,
        saldoPendiente: 7200000, // pagado 1.800.000 -> 2 pagadas + 300k parcial en cuota 3
        numCuotas: 12,
        valorCuota: null,
        fechaPrimerVencimiento: '2027-01-31',
        periodicidad: 'MENSUAL',
        estado: 'AL_DIA',
      );

      final cronograma = CuentasCobrarScreen.calcularCronograma(
        cuenta,
        hoy: DateTime(2027, 4, 15),
      );
      expect(cronograma, hasLength(12));
      expect(cronograma.every((c) => (c.valor - 750000).abs() < 0.01), isTrue);
      // Clamping de fin de mes: 31 ene -> 28 feb -> 31 mar -> 30 abr.
      expect(cronograma[0].fechaVencimiento, DateTime(2027, 1, 31));
      expect(cronograma[1].fechaVencimiento, DateTime(2027, 2, 28));
      expect(cronograma[2].fechaVencimiento, DateTime(2027, 3, 31));
      expect(cronograma[3].fechaVencimiento, DateTime(2027, 4, 30));

      expect(cronograma[0].estado, 'Pagada');
      expect(cronograma[1].estado, 'Pagada');
      expect(cronograma[2].estado, 'Vencida');
      expect(cronograma[2].abonadoParcial, closeTo(300000, 0.01));
      expect(cronograma[3].estado, 'Pendiente');

      // Periodicidad quincenal y semanal con valorCuota explícito.
      final quincenal = CuentaCobrar(
        id: 2,
        nombreDeudor: 'Ana',
        montoTotal: 500000,
        saldoPendiente: 500000,
        numCuotas: 2,
        valorCuota: 250000,
        fechaPrimerVencimiento: '2027-02-01',
        periodicidad: 'QUINCENAL',
        estado: 'AL_DIA',
      );
      final cq = CuentasCobrarScreen.calcularCronograma(quincenal, hoy: DateTime(2027, 1, 1));
      expect(cq[1].fechaVencimiento, DateTime(2027, 2, 16));
      expect(cq[0].valor, 250000);

      final semanal = CuentaCobrar(
        id: 3,
        nombreDeudor: 'Luis',
        montoTotal: 200000,
        saldoPendiente: 200000,
        numCuotas: 2,
        fechaPrimerVencimiento: '2027-02-01',
        periodicidad: 'SEMANAL',
        estado: 'AL_DIA',
      );
      final cs = CuentasCobrarScreen.calcularCronograma(semanal, hoy: DateTime(2027, 1, 1));
      expect(cs[1].fechaVencimiento, DateTime(2027, 2, 8));
      expect(cs[0].valor, 100000);
    });

    test('construirMensajeRecordatorio y enlaceWhatsApp arman texto y link wa.me', () {
      final cuenta = CuentaCobrar(
        id: 1,
        nombreDeudor: 'Marta',
        telefono: '310 555 1234',
        montoTotal: 9000000,
        saldoPendiente: 8250000, // cuota 1 pagada
        numCuotas: 12,
        fechaPrimerVencimiento: '2027-01-10',
        periodicidad: 'MENSUAL',
        estado: 'AL_DIA',
      );

      final msg = CuentasCobrarScreen.construirMensajeRecordatorio(
        cuenta,
        hoy: DateTime(2027, 2, 1),
      );
      expect(msg, contains('Hola Marta'));
      expect(msg, contains('cuota #2/12'));
      expect(msg, contains(formatCOP(750000)));
      expect(msg, contains('10/02/2027'));

      final url = CuentasCobrarScreen.enlaceWhatsApp(cuenta.telefono, msg);
      expect(url, isNotNull);
      expect(url, startsWith('https://wa.me/573105551234?text='));
      expect(CuentasCobrarScreen.enlaceWhatsApp(null, msg), isNull);
      expect(CuentasCobrarScreen.enlaceWhatsApp('   ', msg), isNull);

      final pagada = CuentaCobrar(
        id: 2,
        nombreDeudor: 'Pedro',
        montoTotal: 100000,
        saldoPendiente: 0,
        numCuotas: 1,
        estado: 'CANCELADO',
      );
      expect(
        CuentasCobrarScreen.construirMensajeRecordatorio(pagada),
        contains('ya quedó al día'),
      );
    });

    testWidgets('sheet de cronograma permite deshacer pago restaurando saldo y cuenta; WhatsApp copia mensaje',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      String? copiedText;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copiedText = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        );
      });

      late int bancoId;
      late int ccId;
      await tester.runAsync(() async {
        final db = await dbService.database;
        await db.execute('DELETE FROM movimientos_cuenta');
        await db.execute('DELETE FROM cuentas');
        bancoId = await CuentasDao.crearCuenta('Bancolombia', 1000000);
        ccId = await db.insert('cuentas_cobrar', {
          'nombre_deudor': 'Laura Gómez',
          'telefono': '3151234567',
          'monto_total': 1500000.0,
          'saldo_pendiente': 1500000.0,
          'num_cuotas': 2,
          'fecha_primer_vencimiento': '2099-05-10',
          'periodicidad': 'MENSUAL',
          'estado': 'AL_DIA',
        });
        await repo.registrarPago(ccId, {
          'monto_pagado': 750000.0,
          'fecha_pago': '2027-01-05',
          'notas': 'Primera cuota',
          'cuenta_id': bancoId,
        });
      });
      expect(await tester.runAsync(() => saldoCuenta(bancoId)), closeTo(1750000, 0.01));

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: CuentasCobrarScreen()),
      ));
      await asentar(tester);

      // Abrir cronograma e historial de pagos.
      await tester.tap(find.text('Cronograma'));
      await asentar(tester);

      expect(find.text('Cuota 1/2'), findsOneWidget);
      expect(find.text('Cuota 2/2'), findsOneWidget);
      expect(find.text('Pagada'), findsOneWidget);
      expect(find.text('Pendiente'), findsOneWidget);
      expect(find.text('Primera cuota'), findsOneWidget);

      // Deshacer el pago -> saldo de cuenta vuelve a 1.000.000 y saldo pendiente a 1.500.000.
      await tester.tap(find.byTooltip('Deshacer pago'));
      await asentar(tester);
      await tester.tap(find.text('Eliminar'));
      await asentar(tester);

      expect(await tester.runAsync(() => saldoCuenta(bancoId)), closeTo(1000000, 0.01));
      expect(await tester.runAsync(() => CuentasCobrarDao.instance.getPagos(ccId)), isEmpty);
      final cc = (await tester.runAsync(
        () async => (await dbService.database).query('cuentas_cobrar', where: 'id = ?', whereArgs: [ccId]),
      ))!
          .single;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(1500000, 0.01));
      expect(cc['estado'], 'AL_DIA');

      // Cerrar cronograma y abrir WhatsApp.
      await tester.tap(find.byTooltip('Cerrar'));
      await asentar(tester);

      await tester.tap(find.text('WhatsApp'));
      await asentar(tester);

      expect(find.text('Recordatorio por WhatsApp'), findsOneWidget);
      expect(find.textContaining('https://wa.me/573151234567'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Hola Laura, recordatorio amable');
      await tester.pump();
      await tester.tap(find.text('Copiar mensaje'));
      await asentar(tester);

      expect(copiedText, 'Hola Laura, recordatorio amable');
      expect(find.text('Mensaje copiado'), findsOneWidget);
      await tester.tap(find.byTooltip('Cerrar'));
      await asentar(tester);
      expect(tester.takeException(), isNull);
    });
  });
}
