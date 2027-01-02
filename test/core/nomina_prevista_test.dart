import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/balance_mes.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/health_score_calculator.dart';
import 'package:gastos_e_ingresos/core/nomina_prevista.dart';
import 'package:gastos_e_ingresos/core/resumen_mensual.dart';
import 'package:gastos_e_ingresos/models/capacidad_mes.dart';
import 'package:gastos_e_ingresos/providers/flujo_caja_provider.dart';
import 'package:gastos_e_ingresos/models/ingreso.dart';
import 'package:gastos_e_ingresos/providers/ingresos_provider.dart';
import 'package:gastos_e_ingresos/screens/dashboard/inicio_widgets_tablero.dart';
import 'package:gastos_e_ingresos/screens/ingresos_screen.dart';
import 'package:gastos_e_ingresos/widgets/diseno_g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('es');
  });

  group('con base de datos', () {
    late Directory dir;
    final db = DatabaseService.instance;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('nomina_prevista');
      await db.cerrar();
      db.documentsDirectoryProvider = () async => dir;
    });

    tearDown(() async {
      await db.cerrar();
      db.documentsDirectoryProvider = null;
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<void> ingreso(String fecha, double monto, {int fijo = 0}) => db.insert('ingresos', {
          'categoria_id': 1,
          'descripcion': 'Salario',
          'monto': monto,
          'es_fijo': fijo,
          'fecha': fecha,
          'mes_referencia': fecha.substring(0, 7),
        });

    test('una quincena recibida no se vuelve a sumar', () async {
      await IngresosEsperadosDao.guardarNomina(1000, [15, 30]);
      final inicioMes = DateTime(2027, 1, 2);
      expect((await nominaPorLlegar('2027-01', ahora: inicioMes)).map((x) => x.fecha.day), [30, 15, 30]);

      await ingreso('2026-12-30', 1400);
      expect((await nominaPorLlegar('2027-01', ahora: inicioMes)).map((x) => x.fecha.day), [15, 30]);

      await ingreso('2027-01-14', 1200);
      final quedan = await nominaPorLlegar('2027-01', ahora: DateTime(2027, 1, 16));
      expect(quedan.map((x) => (x.fecha.day, x.monto)), [(30, 1000.0)]);
    });

    test('solo el mes actual, y nunca encima de un salario fijo', () async {
      await IngresosEsperadosDao.guardarNomina(1000, [15, 30]);
      final hoy = DateTime(2027, 1, 2);
      expect(await nominaPorLlegar('2026-12', ahora: hoy), isEmpty);
      expect(await nominaPorLlegar('2027-02', ahora: hoy), isEmpty);
      await ingreso('2026-12-15', 4000, fijo: 1);
      expect(await nominaPorLlegar('2027-01', ahora: hoy), isEmpty);
    });

    test('capacidad: los porcentajes usan lo previsto y el dinero real no se infla', () async {
      final mes = mesActual();
      // Último día del mes: siempre está por llegar.
      await IngresosEsperadosDao.guardarNomina(1000, [31]);
      await db.insert('gastos_fijos', {
        'categoria_id': 1,
        'nombre': 'Arriendo',
        'monto': 250.0,
        'dia_pago': 31,
        'es_fijo': 1,
        'mes_referencia': mes,
        'activo': 1,
      });
      final cap = await ResumenMensual.instance.capacidad(mes);
      expect(cap['ingresos_mes'], 0.0);
      expect(cap['liquidez_disponible'], -250.0);
      expect(cap['nomina_pendiente'], 1000.0);
      expect(cap['ingresos_previstos'], 1000.0);
      expect(cap['porcentaje_comprometido'], 25.0);
      expect(CapacidadMes.fromMap(cap).ingresosPrevistos, 1000.0);

      final salud = calculateHealthScore({
        'capacidad_crediticia': cap,
        'totales': {'total_ahorros': 0.0, 'deuda_tarjetas': 0.0},
      });
      expect(salud.equilibrioScore, 75);
      expect(salud.deudaScore, 100);
    });

    testWidgets('registrar el pago real desde la fila esperada la reemplaza', (tester) async {
      tester.view.physicalSize = const Size(1080, 3600);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      // Espera a que la base responda: con un tiempo fijo fallaba a veces.
      Future<void> asentar([bool Function()? listo]) async {
        for (var i = 0; i < 10 || (listo != null && !listo() && i < 200); i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 80));
        }
      }

      final mes = mesActual();
      await tester.runAsync(() => IngresosEsperadosDao.guardarNomina(1000, [DateTime.now().day]));
      await tester.pumpWidget(const ProviderScope(child: MaterialApp(home: IngresosScreen())));
      await asentar(() => find.text('Nómina').evaluate().isNotEmpty);
      await tester.tap(find.text('Nómina'));
      await asentar(() => find.widgetWithText(TextFormField, '1000').evaluate().isNotEmpty);

      final monto = find.widgetWithText(TextFormField, '1000');
      expect(monto, findsOneWidget);
      await tester.enterText(monto, '1400');
      await tester.tap(find.text('Guardar ingreso'));
      await asentar(() => find.text('Por llegar').evaluate().isEmpty && find.byType(FormIngreso).evaluate().isEmpty);

      final guardado = await tester.runAsync(() => db.query('SELECT * FROM ingresos'));
      expect((guardado!.single['monto'], guardado.single['es_fijo']), (1400.0, 0));
      expect(await tester.runAsync(() => nominaPorLlegar(mes)), isEmpty);
      expect(find.text('Por llegar'), findsNothing);
      expect(find.text('+${formatCOP(1400)}'), findsNWidgets(2)); // total y fila
      await tester.pumpWidget(const SizedBox());
      await asentar();
    });
  });

  testWidgets('el héroe muestra lo real frente a lo esperado del mes', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: HeroDisponible(
          balance: BalanceMes(
            disponible: 500,
            inicioMes: 500,
            antes: 0,
            empezoEsteMes: false,
            ingresos: 0,
            gastos: 0,
            gastosSinIdentificar: 0,
            pagosTarjeta: 0,
            porClasificar: 0,
            porPagar: 1600,
            tarjetaPorPagar: 1400,
            nominaPendiente: 2400,
          ),
        ),
      ),
    ));
    expect(find.text('de ${formatCOP(2400)}'), findsOneWidget);
    expect(find.text('de ${formatCOP(200)}'), findsOneWidget);
    expect(find.text('de ${formatCOP(1400)}'), findsOneWidget);
    expect(find.byType(GBarra), findsNWidgets(3));
    expect(find.textContaining('Libre por día'), findsNothing);
    // Sin movimientos repetiría «Disponible hoy».
    expect(find.text('Al empezar'), findsNothing);
    expect(find.text(formatCOP(500)), findsOneWidget);
  });

  testWidgets('el héroe muestra «Al empezar» tras un movimiento y cada cifra abre su vista', (tester) async {
    final abiertos = <DestinoHero>[];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: HeroDisponible(
          onAbrir: abiertos.add,
          balance: const BalanceMes(
            disponible: 400,
            inicioMes: 500,
            antes: 0,
            empezoEsteMes: false,
            ingresos: 0,
            gastos: 100,
            gastosSinIdentificar: 0,
            pagosTarjeta: 0,
            porClasificar: 0,
            porPagar: 0,
          ),
        ),
      ),
    ));
    expect(find.text('Al empezar'), findsOneWidget);
    expect(find.text(formatCOP(500)), findsOneWidget);
    for (final texto in [formatCOP(400), 'Ingresos', 'Gastos', 'Tarjeta']) {
      await tester.tap(find.text(texto));
    }
    expect(abiertos, [DestinoHero.cuentas, DestinoHero.ingresos, DestinoHero.gastos, DestinoHero.tarjetas]);
  });

  group('pantalla de Ingresos', () {
    Future<void> abrir(WidgetTester tester, List<Ingreso> reales, List<PagoPrevisto> esperados) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
        overrides: [
          ingresosProvider.overrideWith((ref, mes) async => reales),
          nominaPorLlegarProvider.overrideWith((ref, mes) async => esperados),
        ],
        child: const MaterialApp(home: IngresosScreen()),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('suma la nómina esperada y la lista por llegar', (tester) async {
      await abrir(tester, const [], [
        (fecha: DateTime(2027, 1, 15), monto: 1000),
        (fecha: DateTime(2027, 1, 30), monto: 1000),
      ]);
      expect(find.text('+${formatCOP(2000)}'), findsOneWidget);
      expect(find.text('Nómina'), findsNWidgets(2));
      expect(find.textContaining('Sin ingresos registrados'), findsNothing);
    });

    testWidgets('el pago real reemplaza a la quincena esperada', (tester) async {
      await abrir(tester, [
        Ingreso.fromMap(const {
          'id': 1, 'categoria_id': 1, 'descripcion': 'Pago real', 'monto': 1400.0,
          'es_fijo': 0, 'fecha': '2027-01-14', 'mes_referencia': '2027-01',
        }),
      ], [
        (fecha: DateTime(2027, 1, 30), monto: 1000),
      ]);
      expect(find.text('+${formatCOP(2400)}'), findsOneWidget);
      expect(find.text('Pago real'), findsOneWidget);
      expect(find.text('Nómina'), findsOneWidget);
    });
  });
}
