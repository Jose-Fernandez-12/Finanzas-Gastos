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
import 'package:gastos_e_ingresos/core/resumen_mensual.dart';
import 'package:gastos_e_ingresos/screens/ahorros_screen.dart';
import 'package:gastos_e_ingresos/screens/cuentas_cobrar_screen.dart';
import 'package:gastos_e_ingresos/screens/dashboard/inicio_widgets_tablero.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  final db = DatabaseService.instance;
  final repo = LocalRepository.instance;
  final mes = mesActual();
  final hoy = DateTime.now().toIso8601String().substring(0, 10);

  late Directory dir;
  late int banco;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('sync_cuentas_');
    await db.cerrar();
    db.documentsDirectoryProvider = () async => dir;
    await db.query('UPDATE cuentas SET activa = 0 RETURNING id');
    banco = await CuentasDao.crearCuenta('Bancolombia', 2000000);
    // Abrir la cuenta el mes pasado para que los movimientos de hoy no cuenten como "antes de empezar".
    await db.query("UPDATE cuentas SET creado_en = datetime('now', '-40 days') RETURNING id");
  });

  tearDown(() async {
    await db.cerrar();
    db.documentsDirectoryProvider = null;
    if (dir.existsSync()) {
      dir.deleteSync(recursive: true);
    }
  });

  Future<double> saldo(int cuentaId) async =>
      ((await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId)['saldo'] as num).toDouble();

  Future<int> crearTarjeta(String bancoNombre, String nombre, {double cupo = 5000000, double dispo = 4000000}) {
    return db.insert('tarjetas_credito', {
      'banco': bancoNombre,
      'nombre_tarjeta': nombre,
      'cupo_total': cupo,
      'cupo_disponible': dispo,
      'fecha_corte': 20,
      'fecha_pago': 5,
      'activa': 1,
    });
  }

  Future<({int compraId, List<int> cuotaIds})> crearCompraConCuotas({
    required int tarjetaId,
    required String descripcion,
    required List<(double capital, double interes)> cuotas,
  }) async {
    final totalCap = cuotas.fold<double>(0, (s, c) => s + c.$1);
    final compraId = await db.insert('compras_tarjeta', {
      'tarjeta_id': tarjetaId,
      'descripcion': descripcion,
      'monto_total': totalCap,
      'num_cuotas': cuotas.length,
      'cuota_actual': 1,
      'saldo_capital': totalCap,
      'fecha_compra': hoy,
    });
    final cuotaIds = <int>[];
    final now = DateTime.now();
    var saldoRest = totalCap;
    for (var i = 0; i < cuotas.length; i++) {
      final (cap, interes) = cuotas[i];
      final saldoIni = saldoRest;
      saldoRest = (saldoRest - cap).clamp(0, double.infinity);
      final fechaVenc = DateTime.utc(now.year, now.month + i + 1, 1).toIso8601String().substring(0, 10);
      cuotaIds.add(await db.insert('cuotas_amortizacion', {
        'compra_id': compraId,
        'tarjeta_id': tarjetaId,
        'numero_cuota': i + 1,
        'fecha_vencimiento': fechaVenc,
        'saldo_inicial': saldoIni,
        'valor_capital': cap,
        'valor_interes': interes,
        'valor_cuota': cap + interes,
        'saldo_final': saldoRest,
        'estado': 'PENDIENTE',
      }));
    }
    return (compraId: compraId, cuotaIds: cuotaIds);
  }

  group('Pagos de tarjeta sincronizados con cuenta', () {
    test('pagarCuota con cuentaId debita una sola vez y con null mantiene compatibilidad', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final compra = await crearCompraConCuotas(
        tarjetaId: nu,
        descripcion: 'Audífonos',
        cuotas: [(100000, 10000), (100000, 10000)],
      );

      // Sin cuenta -> no mueve saldo ni crea movimiento
      await repo.pagarCuota(nu, compra.compraId, compra.cuotaIds[0]);
      expect(await saldo(banco), closeTo(2000000, 0.01));
      expect(await CuentasDao.movimientos(banco), isEmpty);

      // Con cuenta -> debita valor_cuota (110.000)
      await repo.pagarCuota(nu, compra.compraId, compra.cuotaIds[1], cuentaId: banco);
      expect(await saldo(banco), closeTo(1890000, 0.01));
      final movs = await CuentasDao.movimientos(banco);
      expect(movs.length, 1);
      expect(movs.single['tipo'], CuentasDao.gasto);
      expect(movs.single['origen'], 'pago_tarjeta');
      expect(movs.single['ref_tabla'], 'tarjetas_credito');
      expect(movs.single['ref_id'], nu);
      expect((movs.single['monto'] as num).toDouble(), closeTo(110000, 0.01));

      // Re-invocar sobre cuota ya pagada es idempotente: no vuelve a debitar
      await repo.pagarCuota(nu, compra.compraId, compra.cuotaIds[1], cuentaId: banco);
      expect(await saldo(banco), closeTo(1890000, 0.01));
      expect((await CuentasDao.movimientos(banco)).length, 1);
    });

    test('pagarCuotasBatch agrupa 1 débito por tarjeta y bloquea notificación duplicada', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final visa = await crearTarjeta('Bancolombia', 'Visa Clásica');
      final c1 = await crearCompraConCuotas(tarjetaId: nu, descripcion: 'C1', cuotas: [(120000, 5000)]);
      final c2 = await crearCompraConCuotas(tarjetaId: nu, descripcion: 'C2', cuotas: [(80000, 5000)]);
      final c3 = await crearCompraConCuotas(tarjetaId: visa, descripcion: 'C3', cuotas: [(150000, 0)]);

      final sobreId = await db.insert('presupuesto_sobres', {
        'nombre_sobre': 'Tarjetas',
        'monto_asignado': 500000,
        'mes_referencia': mes,
      });

      final res = await repo.pagarCuotasBatch(
        [
          (tarjetaId: nu, compraId: c1.compraId, cuotaId: c1.cuotaIds.first),
          (tarjetaId: nu, compraId: c2.compraId, cuotaId: c2.cuotaIds.first),
          (tarjetaId: visa, compraId: c3.compraId, cuotaId: c3.cuotaIds.first),
        ],
        cuentaId: banco,
        sobreId: sobreId,
      );

      expect(res['ok'], isTrue);
      expect(res['cuotasPagadas'], 3);
      expect(res['totalPagado'], closeTo(360000, 0.01)); // (125k + 85k) + 150k

      // Saldo bajó 360k y hay exactamente 2 movimientos (1 por tarjeta: Nu 210k, Visa 150k)
      expect(await saldo(banco), closeTo(1640000, 0.01));
      final movs = await db.query('SELECT * FROM movimientos_cuenta ORDER BY ref_id ASC');
      expect(movs.length, 2);
      final movNu = movs.firstWhere((m) => m['ref_id'] == nu);
      final movVisa = movs.firstWhere((m) => m['ref_id'] == visa);
      expect((movNu['monto'] as num).toDouble(), closeTo(210000, 0.01));
      expect((movVisa['monto'] as num).toDouble(), closeTo(150000, 0.01));

      // Sobre recibió los 3 gastos directos
      final gastosSobre = await db.query('SELECT * FROM presupuesto_sobre_gastos WHERE sobre_id = ?', [sobreId]);
      expect(gastosSobre.length, 3);

      // Si llega la notificación bancaria de pago a Nu por $210.000, se rechaza como duplicado
      final dup = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 210000, cuentaId: banco);
      expect(dup['ok'], isFalse);
      expect(await saldo(banco), closeTo(1640000, 0.01));
    });

    test('pagarCuotasBatch con cuentaId null paga cuotas sin mover saldo', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final c1 = await crearCompraConCuotas(tarjetaId: nu, descripcion: 'C1', cuotas: [(50000, 0)]);

      final res = await repo.pagarCuotasBatch([(tarjetaId: nu, compraId: c1.compraId, cuotaId: c1.cuotaIds.first)]);
      expect(res['cuotasPagadas'], 1);
      expect(await saldo(banco), closeTo(2000000, 0.01));
      expect(await CuentasDao.movimientos(banco), isEmpty);
    });

    test('anticiparCuotas debita solo el capital cuando se indica cuentaId y no mueve saldo con null', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final compra = await crearCompraConCuotas(
        tarjetaId: nu,
        descripcion: 'Portátil',
        cuotas: [(200000, 20000), (200000, 15000), (200000, 10000)],
      );

      // 1 cuota sin cuenta
      final r1 = await repo.anticiparCuotas(tarjetaId: nu, compraId: compra.compraId, cantidadCuotas: 1);
      expect(r1['ok'], isTrue);
      expect(await saldo(banco), closeTo(2000000, 0.01));

      // 2 cuotas con cuenta -> debita solo capital (400.000), no intereses ahorrados (25.000)
      final r2 = await repo.anticiparCuotas(
        tarjetaId: nu,
        compraId: compra.compraId,
        cantidadCuotas: 2,
        cuentaId: banco,
      );
      expect(r2['ok'], isTrue);
      expect(r2['capitalPagado'], closeTo(400000, 0.01));
      expect(await saldo(banco), closeTo(1600000, 0.01));
      expect((await CuentasDao.movimientos(banco)).length, 1);
    });

    test('abonarATarjeta debita solo en el wrapper público y registrarPagoTarjeta nunca debita doble', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      await crearCompraConCuotas(
        tarjetaId: nu,
        descripcion: 'Celular',
        cuotas: [(300000, 0), (300000, 0), (300000, 0)],
      );

      // abonarATarjeta sin cuenta
      final rSin = await repo.abonarATarjeta(tarjetaId: nu, monto: 100000);
      expect(rSin['ok'], isTrue);
      expect(await saldo(banco), closeTo(2000000, 0.01));

      // abonarATarjeta con cuenta -> 1 débito de 250.000
      final rCon = await repo.abonarATarjeta(tarjetaId: nu, monto: 250000, cuentaId: banco);
      expect(rCon['ok'], isTrue);
      expect(await saldo(banco), closeTo(1750000, 0.01));
      expect((await CuentasDao.movimientos(banco)).length, 1);

      // registrarPagoTarjeta (que llama _abonarATarjeta internamente) -> exactamente 1 débito más (NO 2)
      final rNotif = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 300000, cuentaId: banco);
      expect(rNotif['ok'], isTrue);
      expect(await saldo(banco), closeTo(1450000, 0.01));
      expect((await CuentasDao.movimientos(banco)).length, 2);
    });

    test('abonarACompra debita capitalAmortizado con cuentaId y conserva compatibilidad con null', () async {
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final compra = await crearCompraConCuotas(
        tarjetaId: nu,
        descripcion: 'Bicicleta',
        cuotas: [(150000, 12000), (150000, 12000)],
      );

      final r1 = await repo.abonarACompra(tarjetaId: nu, compraId: compra.compraId, monto: 100000);
      expect(r1['ok'], isTrue);
      expect(await saldo(banco), closeTo(2000000, 0.01));

      // Quedan 200.000 de capital; si se intenta abonar 250.000, solo se amortizan 200.000
      final r2 = await repo.abonarACompra(
        tarjetaId: nu,
        compraId: compra.compraId,
        monto: 250000,
        cuentaId: banco,
      );
      expect(r2['ok'], isTrue);
      expect(r2['capitalAmortizado'], closeTo(200000, 0.01));
      expect(await saldo(banco), closeTo(1800000, 0.01));
      final mov = (await CuentasDao.movimientos(banco)).single;
      expect((mov['monto'] as num).toDouble(), closeTo(200000, 0.01));
      expect(mov['ref_tabla'], 'tarjetas_credito');
    });
  });

  group('Ahorros y cuentas por cobrar sincronizados con cuenta', () {
    test('createAporte con cuenta_id crea TRANSFER_OUT y sin cuenta_id no mueve saldo', () async {
      final bolsilloId = await db.insert('bolsillos_ahorro', {
        'nombre': 'Fondo Emergencia',
        'meta_monto': 1000000.0,
        'monto_actual': 0.0,
      });

      await repo.createAporte(bolsilloId, {
        'monto': 50000.0,
        'descripcion': 'Sin cuenta',
        'fecha': hoy,
      });
      expect(await saldo(banco), closeTo(2000000, 0.01));

      await repo.createAporte(bolsilloId, {
        'monto': 200000.0,
        'descripcion': 'Aporte mensual',
        'fecha': hoy,
        'cuenta_id': banco,
      });
      expect(await saldo(banco), closeTo(1800000, 0.01));

      final bolsillo = (await db.getOne('SELECT * FROM bolsillos_ahorro WHERE id = ?', [bolsilloId]))!;
      expect((bolsillo['monto_actual'] as num).toDouble(), closeTo(250000, 0.01));

      final mov = (await CuentasDao.movimientos(banco)).single;
      expect(mov['tipo'], CuentasDao.transferOut);
      expect(mov['origen'], 'ahorro');
      expect(mov['ref_tabla'], 'aportes_ahorro');
      expect(mov['descripcion'], 'Aporte ahorro · Fondo Emergencia');
      expect((mov['fecha'] as String).length, greaterThanOrEqualTo(16));
    });

    test('registrarPago con cuenta_id crea TRANSFER_IN y sin cuenta_id no mueve saldo', () async {
      final ccId = await db.insert('cuentas_cobrar', {
        'nombre_deudor': 'Laura Gómez',
        'monto_total': 300000.0,
        'saldo_pendiente': 300000.0,
        'fecha_primer_vencimiento': '2099-12-31',
      });

      await repo.registrarPago(ccId, {
        'monto_pagado': 50000.0,
        'fecha_pago': hoy,
      });
      expect(await saldo(banco), closeTo(2000000, 0.01));

      await repo.registrarPago(ccId, {
        'monto_pagado': 150000.0,
        'fecha_pago': hoy,
        'cuenta_id': banco,
      });
      expect(await saldo(banco), closeTo(2150000, 0.01));

      final cc = (await db.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [ccId]))!;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(100000, 0.01));

      final mov = (await CuentasDao.movimientos(banco)).single;
      expect(mov['tipo'], CuentasDao.transferIn);
      expect(mov['origen'], 'cuenta_cobrar');
      expect(mov['ref_tabla'], 'pagos_cuenta_cobrar');
      expect(mov['descripcion'], 'Cobro · Laura Gómez');
      expect((mov['fecha'] as String).length, greaterThanOrEqualTo(16));
    });
  });

  group('Invariante contable de BalanceMes y ResumenMensual sin doble conteo', () {
    test('pagos TC + aportes ahorro + cobros mantienen porClasificar == 0 y no inflan capacidad', () async {
      // 1. Ingreso regular +$1.000.000
      await repo.createIngreso({
        'categoria_id': 1,
        'descripcion': 'Salario',
        'monto': 1000000.0,
        'es_fijo': 1,
        'fecha': hoy,
        'cuenta_id': banco,
      });
      // 2. Gasto regular -$250.000
      await repo.createGastoFijo({
        'categoria_id': 2,
        'nombre': 'Mercado',
        'monto': 250000.0,
        'es_fijo': 0,
        'cuenta_id': banco,
      });
      // 3. Pago tarjeta -$300.000
      final nu = await crearTarjeta('Nu', 'Nu Morada');
      final compra = await crearCompraConCuotas(tarjetaId: nu, descripcion: 'Ropa', cuotas: [(300000, 0)]);
      await repo.pagarCuotasBatch(
        [(tarjetaId: nu, compraId: compra.compraId, cuotaId: compra.cuotaIds.first)],
        cuentaId: banco,
      );
      // 4. Aporte a ahorro -$200.000
      final bolsilloId = await db.insert('bolsillos_ahorro', {
        'nombre': 'Viaje',
        'meta_monto': 1000000.0,
        'monto_actual': 0.0,
      });
      await repo.createAporte(bolsilloId, {
        'monto': 200000.0,
        'descripcion': 'Ahorro viaje',
        'fecha': hoy,
        'cuenta_id': banco,
      });
      // 5. Cobro de deudor +$150.000
      final ccId = await db.insert('cuentas_cobrar', {
        'nombre_deudor': 'Pedro',
        'monto_total': 150000.0,
        'saldo_pendiente': 150000.0,
        'fecha_primer_vencimiento': '2099-12-31',
      });
      await repo.registrarPago(ccId, {
        'monto_pagado': 150000.0,
        'fecha_pago': hoy,
        'cuenta_id': banco,
      });

      // Saldo esperado: 2.000.000 + 1.000.000 - 250.000 - 300.000 - 200.000 + 150.000 = 2.400.000
      expect(await saldo(banco), closeTo(2400000, 0.01));

      // Invariante de BalanceMes
      final b = (await BalanceMes.cargar(mes))!;
      expect(b.disponible, closeTo(2400000, 0.01));
      expect(b.inicioMes, closeTo(2000000, 0.01));
      expect(b.ingresos, closeTo(1000000, 0.01));
      expect(b.cobrosRecibidos, closeTo(150000, 0.01));
      expect(b.gastos, closeTo(250000, 0.01));
      expect(b.pagosTarjeta, closeTo(300000, 0.01));
      expect(b.aportesAhorro, closeTo(200000, 0.01));
      expect(b.porClasificar, closeTo(0, 0.001));
      expect(b.entradas, closeTo(1150000, 0.01));
      expect(b.salidas, closeTo(750000, 0.01));
      expect(b.apertura + b.entradas - b.salidas, closeTo(b.disponible, 0.001));

      // Detalle de salidas suma exactamente b.salidas, incluye 'Aportes a ahorros' y no tiene 'Sin identificar'
      final detalle = await ResumenMensual.instance.detalleSalidas(mes);
      expect(detalle.grupos.containsKey(sinIdentificar), isFalse);
      expect(detalle.grupos['Aportes a ahorros'], hasLength(1));
      final sumaDetalle = detalle.grupos.values
          .expand((g) => g)
          .fold<double>(0, (acc, item) => acc + (item['monto'] as num).toDouble());
      expect(sumaDetalle, closeTo(b.salidas, 0.001));

      // ResumenMensual.capacidad NO se infla con aportes ni cobros de deudores
      final cap = await ResumenMensual.instance.capacidad(mes);
      expect((cap['ingresos_mes'] as num).toDouble(), closeTo(1000000, 0.01));
      expect((cap['total_gastos_fijos'] as num).toDouble(), closeTo(250000, 0.01));
    });

    testWidgets('HeroDisponible muestra la celda de Aportes solo cuando >= 1', (tester) async {
      const conAporte = BalanceMes(
        disponible: 1800000,
        inicioMes: 2000000,
        antes: 0,
        empezoEsteMes: false,
        ingresos: 0,
        gastos: 0,
        gastosSinIdentificar: 0,
        pagosTarjeta: 0,
        aportesAhorro: 200000,
        cobrosRecibidos: 0,
        porClasificar: 0,
        porPagar: 0,
      );
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: HeroDisponible(balance: conAporte)),
      ));
      expect(find.text('Aportes'), findsOneWidget);

      const sinAporte = BalanceMes(
        disponible: 2000000,
        inicioMes: 2000000,
        antes: 0,
        empezoEsteMes: false,
        ingresos: 0,
        gastos: 0,
        gastosSinIdentificar: 0,
        pagosTarjeta: 0,
        porClasificar: 0,
        porPagar: 0,
      );
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: HeroDisponible(balance: sinAporte)),
      ));
      expect(find.text('Aportes'), findsNothing);
    });
  });

  group('Widgets de aporte y cobro con selector de cuenta (ciclo de vida limpio)', () {
    Future<void> asentar(WidgetTester tester) async {
      for (var i = 0; i < 8; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 80));
      }
      await tester.pumpAndSettle();
    }

    testWidgets('AhorrosScreen aporta eligiendo cuenta y cierra el sheet sin errores de dispose', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);

      final bolsilloId = (await tester.runAsync(() => db.insert('bolsillos_ahorro', {
            'nombre': 'Viaje UI',
            'meta_monto': 1000000.0,
            'monto_actual': 0.0,
          })))!;

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: AhorrosScreen()),
      ));
      await asentar(tester);

      await tester.tap(find.text('Aportar'));
      await asentar(tester);

      await tester.enterText(find.byType(TextField), '250000');
      await tester.pump();

      // Sin elegir cuenta no se puede guardar: el saldo quedaría sin mover.
      await tester.tap(find.text('Abonar'));
      await asentar(tester);
      expect(await tester.runAsync(() => db.query('SELECT * FROM aportes_ahorro')), isEmpty);

      await tester.tap(find.text('Elige una cuenta'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bancolombia').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Abonar'));
      await asentar(tester);

      expect(tester.takeException(), isNull);
      expect(await tester.runAsync(() => saldo(banco)), closeTo(1750000, 0.01));
      final bolsillo = (await tester.runAsync(() => db.getOne('SELECT * FROM bolsillos_ahorro WHERE id = ?', [bolsilloId])))!;
      expect((bolsillo['monto_actual'] as num).toDouble(), closeTo(250000, 0.01));
    });

    testWidgets('CuentasCobrarScreen registra pago eligiendo cuenta y cierra el diálogo sin errores de dispose',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);

      final ccId = (await tester.runAsync(() => db.insert('cuentas_cobrar', {
            'nombre_deudor': 'Crisstian',
            'monto_total': 9000000.0,
            'saldo_pendiente': 9000000.0,
            'fecha_primer_vencimiento': '2099-12-31',
          })))!;

      await tester.pumpWidget(const ProviderScope(
        child: MaterialApp(home: CuentasCobrarScreen()),
      ));
      await asentar(tester);

      await tester.tap(find.text('Registrar pago'));
      await asentar(tester);

      await tester.enterText(find.byType(TextField), '750000');
      await tester.pump();

      await tester.tap(find.text('Sin cuenta (no mover saldo)'));
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Bancolombia').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Registrar'));
      await asentar(tester);

      expect(tester.takeException(), isNull);
      expect(await tester.runAsync(() => saldo(banco)), closeTo(2750000, 0.01));
      final cc = (await tester.runAsync(() => db.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [ccId])))!;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(8250000, 0.01));
    });
  });
}
