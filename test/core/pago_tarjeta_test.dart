import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/pago_tarjeta.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/gasto_detectado_dialog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  const avisoNu = {
    'app_label': 'Nu',
    'package_name': 'com.nu.production',
    'titulo': '¡Bravo! Pagaste tu tarjeta de crédito Nu',
    'cuerpo': r'Recibimos tu pago por $1.050,40. En un momento verás tu próximo cupo.',
    'tipo_tarjeta': 'credito',
    'monto': 105040.0, // guardado por la versión que leía mal los decimales
  };
  const sms = {
    'app_label': 'Bancolombia',
    'titulo': '85784',
    'cuerpo': r'Bancolombia: Pagaste $1,050.40 a NU COLOMBIA COMPANIA DE FINANCIAMIENTO desde tu producto 0000.',
    'tipo_tarjeta': 'debito',
    'monto': 1050.4,
  };

  group('detección', () {
    final tarjetas = [
      {'id': 1, 'banco': 'RappiCard'},
      {'id': 2, 'banco': 'Nu'},
    ];
    test('el monto no se come el punto final', () {
      expect(PagoTarjeta.leerMonto(avisoNu['cuerpo']! as String), 1050.4);
      expect(PagoTarjeta.leerMonto(r'Pagaste $1,050.40 a X'), 1050.4);
      expect(PagoTarjeta.leerMonto(r'por $150.000.'), 150000);
    });
    test('por el texto y por el banco al que se pagó', () {
      for (final a in [avisoNu, sms]) {
        final r = PagoTarjeta.detectar(a, tarjetas);
        expect((r.esPago, r.tarjeta?['id']), (true, 2), reason: '${a['cuerpo']}');
      }
    });
    test('no toca compras, recordatorios ni comercios parecidos', () {
      for (final t in [
        r'Compra por $50.000 en EXITO con tu tarjeta de crédito',
        r'Pagaste $50.000 a RAPPI desde tu producto 0000',
        r'Pagaste $50.000 con tu tarjeta en NU STORE',
        r'Tu pago de tarjeta de crédito vence mañana: $50.000',
      ]) {
        expect(PagoTarjeta.detectar({'cuerpo': t}, tarjetas).esPago, isFalse, reason: t);
      }
    });
  });

  group('registro', () {
    final db = DatabaseService.instance;
    final repo = LocalRepository.instance;
    late Directory dir;
    late int cuenta, nu;

    // El extracto (1000 + 50,40 de interés) vence el mes que viene; otra cuota, después.
    setUp(() async {
      dir = Directory.systemTemp.createTempSync('pago_tarjeta');
      db.documentsDirectoryProvider = () async => dir;
      cuenta = await CuentasDao.crearCuenta('Principal', 5000);
      nu = await db.insert('tarjetas_credito',
          {'banco': 'Nu', 'nombre_tarjeta': 'Nu Crédito', 'cupo_total': 2000, 'cupo_disponible': 0});
      final hoy = DateTime.now();
      for (final (i, (cap, interes)) in [(1000.0, 50.4), (300.0, 9.0)].indexed) {
        final compra = await db.insert('compras_tarjeta', {
          'tarjeta_id': nu, 'descripcion': 'c$i', 'monto_total': cap, 'num_cuotas': 1, 'saldo_capital': cap,
          'cuota_actual': 1, 'fecha_compra': '2026-01-01',
        });
        await db.insert('cuotas_amortizacion', {
          'compra_id': compra, 'tarjeta_id': nu, 'numero_cuota': 1, 'valor_cuota': cap + interes,
          'valor_capital': cap, 'valor_interes': interes, 'saldo_inicial': cap, 'saldo_final': 0, 'estado': 'PENDIENTE',
          'fecha_vencimiento': DateTime(hoy.year, hoy.month + 1 + i, 4).toIso8601String().substring(0, 10),
        });
      }
    });
    tearDown(() async {
      await db.cerrar();
      dir.deleteSync(recursive: true);
    });

    Future<double> saldo() async =>
        ((await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuenta)['saldo'] as num).toDouble();
    Future<List<(String, double)>> cuotas() async => [
          for (final q in await db.query('SELECT * FROM cuotas_amortizacion ORDER BY id'))
            ('${q['estado']}', (q['valor_cuota'] as num).toDouble()),
        ];
    Future<int> gastos() async =>
        (await db.query('SELECT COUNT(*) AS n FROM gastos_fijos WHERE activo = 1')).first['n'] as int;
    Future<int> gastoDetectado(double monto) async {
      final id = await repo.createGastoFijo(
          {'categoria_id': 7, 'nombre': 'NU', 'monto': monto, 'es_fijo': 0, 'notas': 'Auto-detectado · Bancolombia'});
      await CuentasDao.registrarMovimiento(
          cuentaId: cuenta, tipo: CuentasDao.gasto, monto: monto, refTabla: 'gastos_fijos', refId: id);
      return id;
    }

    test('paga el extracto con su interés, sin tocar la cuota siguiente ni crear gasto', () async {
      final r = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta);
      expect((r['ok'], r['cuotasLiquidadas']), (true, 1));
      expect(await saldo(), closeTo(3949.6, 0.01));
      expect(await cuotas(), [('PAGADA', 1050.4), ('PENDIENTE', 309.0)]);
      expect(await gastos(), 0);
      final p = (await repo.getPagosTarjeta(mesActual())).single;
      expect((p['nombre_tarjeta'], p['monto'], p['cuotas']), ('Nu Crédito', 1050.4, 1));
    });

    test('reemplaza el gasto ya guardado: el saldo no baja dos veces', () async {
      final id = await gastoDetectado(1050); // sin centavos
      expect(await saldo(), 3950);
      final r = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050, reemplazaGastoId: id);
      expect(r['ok'], true);
      expect((await saldo(), await gastos()), (3950, 0));
      expect(await cuotas(), [('PAGADA', 1050.4), ('PENDIENTE', 309.0)]);
    });

    test('cuota ya marcada a mano: solo descuenta la cuenta', () async {
      final q = (await db.query('SELECT * FROM cuotas_amortizacion ORDER BY id')).first;
      await repo.pagarCuota(nu, q['compra_id'] as int, q['id'] as int);
      final r = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta);
      expect(r['yaMarcadas'], true);
      expect(await saldo(), closeTo(3949.6, 0.01));
      expect((await cuotas()).last, ('PENDIENTE', 309.0));
    });

    test('marcó a mano esta cuota y otra: el gasto se convierte sin pagar más cuotas', () async {
      final compra = await db.insert('compras_tarjeta',
          {'tarjeta_id': nu, 'descripcion': 'c2', 'monto_total': 70.0, 'fecha_compra': '2026-01-01', 'saldo_capital': 70});
      await db.insert('cuotas_amortizacion', {
        'compra_id': compra, 'tarjeta_id': nu, 'numero_cuota': 1, 'valor_cuota': 70.0, 'valor_capital': 70.0,
        'valor_interes': 0, 'saldo_inicial': 70, 'saldo_final': 0, 'estado': 'PENDIENTE', 'fecha_vencimiento': '2099-01-04',
      });
      for (final q in await db.query('SELECT * FROM cuotas_amortizacion WHERE valor_cuota <> 309')) {
        await repo.pagarCuota(nu, q['compra_id'] as int, q['id'] as int);
      }
      final id = await gastoDetectado(1050);
      final r = await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050, reemplazaGastoId: id);
      expect(r['yaMarcadas'], true);
      expect((await saldo(), await gastos()), (3950, 0));
      expect(await cuotas(), [('PAGADA', 1050.4), ('PENDIENTE', 309.0), ('PAGADA', 70.0)]);
    });

    group('cupo', () {
      Future<double> disponible() async =>
          ((await db.query('SELECT cupo_disponible AS d FROM tarjetas_credito')).single['d'] as num).toDouble();
      setUp(() => db.update('tarjetas_credito', {'cupo_disponible': 700.0})); // 2000 - (1000 + 300)

      test('pagar libera el capital, no el interés', () async {
        await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta);
        expect(await disponible(), closeTo(1700, 0.01));
      });

      test('lo que se paga de más queda a favor', () async {
        await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1400.4, cuentaId: cuenta);
        expect(await disponible(), closeTo(2050, 0.01)); // 1050,40 + 300 y sobran 50
      });

      test('editar el cupo total no cambia la deuda', () async {
        for (final total in [1500, 3000]) {
          await repo.updateTarjeta(nu, {'banco': 'Nu', 'nombre_tarjeta': 'Nu Crédito', 'cupo_total': total,
            'fecha_corte': 15, 'fecha_pago': 4, 'tasa_interes_mensual': 0, 'cupo_avances_total': 0, 'cuota_manejo': 0, 'color': '#fff'});
          expect(await disponible(), total - 1300);
        }
      });

      test('marcar dos veces la misma cuota libera el cupo una sola vez', () async {
        final q = (await db.query('SELECT * FROM cuotas_amortizacion ORDER BY id')).first;
        for (var i = 0; i < 2; i++) {
          await repo.pagarCuota(nu, q['compra_id'] as int, q['id'] as int);
        }
        expect(await disponible(), 1700);
      });

      Future<List<String>> manejo() async => [
            for (final c in await db.query("SELECT * FROM compras_tarjeta WHERE descripcion LIKE 'Cuota Manejo%' ORDER BY id"))
              '${c['descripcion']} ${c['fecha_compra']}',
          ];

      test('la cuota de manejo se cobra el día antes del corte, una vez por mes', () async {
        await db.update('tarjetas_credito', {'cuota_manejo': 20.0, 'fecha_corte': 15, 'fecha_pago': 4});
        await repo.facturarCuotasManejo(hoy: DateTime(2026, 1, 13, 23));
        expect(await manejo(), isEmpty);
        for (final d in [14, 20]) {
          await repo.facturarCuotasManejo(hoy: DateTime(2026, 1, d));
        }
        expect(await manejo(), ['Cuota Manejo 2026-01 2026-01-14']);
        expect((await db.query('SELECT MAX(id), fecha_vencimiento AS f FROM cuotas_amortizacion')).single['f'], '2026-02-04');
        expect(await disponible(), 680);

        // Eliminarla devuelve el cupo y no reaparece hasta el mes siguiente.
        final id = (await db.query('SELECT MAX(id) AS id FROM compras_tarjeta')).single['id'] as int;
        expect((await repo.eliminarCompra(id))['ok'], true);
        expect(await disponible(), 700);
        await repo.facturarCuotasManejo(hoy: DateTime(2026, 2, 1));
        expect(await manejo(), isEmpty);
        await repo.facturarCuotasManejo(hoy: DateTime(2026, 2, 14));
        expect(await manejo(), ['Cuota Manejo 2026-02 2026-02-14']);
      });

      test('activar la cuota de manejo después del cobro empieza el mes siguiente', () async {
        // Corte 1: el cobro de este mes ya pasó, sea hoy el día que sea.
        await repo.updateTarjeta(nu, {'banco': 'Nu', 'nombre_tarjeta': 'Nu Crédito', 'cupo_total': 2000,
          'fecha_corte': 1, 'fecha_pago': 20, 'tasa_interes_mensual': 0, 'cupo_avances_total': 0, 'cuota_manejo': 20.0,
          'color': '#fff'});
        await repo.facturarCuotasManejo();
        expect(await manejo(), isEmpty);
        final hoy = DateTime.now();
        await repo.facturarCuotasManejo(hoy: DateTime(hoy.year, hoy.month + 1, 1));
        expect(await manejo(), hasLength(1));
      });

      test('no se elimina una compra con cuotas pagadas', () async {
        await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta);
        final id = (await db.query('SELECT MIN(id) AS id FROM compras_tarjeta')).single['id'] as int;
        expect((await repo.eliminarCompra(id))['ok'], false);
        expect(await disponible(), closeTo(1700, 0.01));
      });

      test('el cargo de manejo que ya existía cuenta como cobrado al actualizar', () async {
        final mes = mesActual();
        await db.insert('compras_tarjeta', {'tarjeta_id': nu, 'descripcion': 'Cuota Manejo $mes', 'monto_total': 20,
          'fecha_compra': '$mes-01', 'saldo_capital': 20});
        await db.execute('PRAGMA user_version = 8');
        await db.cerrar();
        expect((await db.query('SELECT manejo_cobrado AS m FROM tarjetas_credito')).single['m'], mes);
      });

      test('al actualizar la app se corrige el cupo descuadrado', () async {
        await db.update('tarjetas_credito', {'cupo_disponible': 2001.995});
        await db.execute('PRAGMA user_version = 7');
        await db.cerrar();
        expect(await disponible(), 700);
      });
    });

    test('el mismo pago avisado dos veces se rechaza', () async {
      await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta);
      expect((await repo.registrarPagoTarjeta(tarjetaId: nu, monto: 1050.4, cuentaId: cuenta))['ok'], false);
      expect(await saldo(), closeTo(3949.6, 0.01));
    });

    testWidgets('el aviso de Nu abre como pago, con el monto bien y su tarjeta', (tester) async {
      tester.view.physicalSize = const Size(1200, 3200);
      addTearDown(tester.view.reset);
      Future<void> asentar() async {
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 100));
        }
      }

      final c = (await tester.runAsync(() async {
        await gastoDetectado(1050); // el SMS del banco ya se guardó como gasto
        return TransactionClassifier.classify(avisoNu);
      }))!;
      expect(c.route, TransactionRoute.cardPayment);
      await tester.pumpWidget(ProviderScope(child: MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) =>
                    GastoDetectadoDialog(rawData: avisoNu, pendingIndex: -1, classification: c, onDone: () {}),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      )));
      await tester.tap(find.text('abrir'));
      await asentar();
      expect(find.text('Pago de tarjeta detectado'), findsOneWidget);
      expect(find.text('Nu · Nu Crédito'), findsOneWidget);
      await tester.tap(find.text('Registrar pago'));
      await asentar();
      expect(tester.takeException(), isNull);
      final (s, g, q) = (await tester.runAsync(() async => (await saldo(), await gastos(), await cuotas())))!;
      expect(s, closeTo(3949.6, 0.01));
      expect(g, 0);
      expect(q, [('PAGADA', 1050.4), ('PENDIENTE', 309.0)]);
    });
  });
}
