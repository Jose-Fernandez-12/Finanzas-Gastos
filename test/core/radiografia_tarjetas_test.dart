import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/amortization_calculator.dart';
import 'package:gastos_e_ingresos/core/analitica_tablero.dart';
import 'package:gastos_e_ingresos/core/dao/tarjetas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/health_score_calculator.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/radiografia_tarjetas.dart';
import 'package:gastos_e_ingresos/models/compra_tarjeta.dart';
import 'package:gastos_e_ingresos/providers/analytics_profile_provider.dart';
import 'package:gastos_e_ingresos/providers/analytics_tablero_provider.dart';
import 'package:gastos_e_ingresos/providers/radiografia_tarjetas_provider.dart';
import 'package:gastos_e_ingresos/screens/analytics/analytics_tablero.dart';
import 'package:gastos_e_ingresos/screens/tarjetas/forms.dart';
import 'package:gastos_e_ingresos/screens/tarjetas/tarjeta_detalle_screen.dart';
import 'package:gastos_e_ingresos/widgets/modal_g.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  setUpAll(() async {
    await initializeDateFormatting('es');
  });

  group('radiografia_tarjetas (puro)', () {
    test('deuda 0 con cuota de manejo emite advertencia anual exacta', () {
      final r = calcularRadiografiaTarjeta(
        tarjeta: {
          'id': 1,
          'banco': 'Bancolombia',
          'nombre_tarjeta': 'Visa Oro',
          'cupo_total': 5000000.0,
          'cupo_disponible': 5000000.0,
          'cuota_manejo': 20000.0,
        },
        compras: const [],
        cuotas: const [],
      );

      expect(r.cuotaManejoAnual, 240000.0);
      expect(r.interesPagado, 0.0);
      expect(r.interesPendiente, 0.0);
      expect(r.numAvances, 0);
      expect(r.montoAvances, 0.0);
      expect(r.costoAnualEstimado, 240000.0);
      expect(r.advertencias, contains('Deuda \$0 pero cobra \$240.000/año de manejo'));
    });

    test('suma intereses pagados, pendientes y avances solo de su tarjeta', () {
      final r = calcularRadiografiaTarjeta(
        tarjeta: {
          'id': 10,
          'banco': 'Nu',
          'nombre_tarjeta': 'Nu Credito',
          'cupo_total': 3000000.0,
          'cupo_disponible': 2000000.0,
          'cuota_manejo': 10000.0,
        },
        compras: [
          {'tarjeta_id': 10, 'es_avance': 1, 'monto_total': 300000.0},
          {'tarjeta_id': 10, 'es_avance': 1, 'monto_total': 200000.0},
          {'tarjeta_id': 10, 'es_avance': 0, 'monto_total': 500000.0},
          {'tarjeta_id': 99, 'es_avance': 1, 'monto_total': 999999.0},
        ],
        cuotas: [
          {'tarjeta_id': 10, 'estado': 'PAGADA', 'valor_interes': 15000.0},
          {'tarjeta_id': 10, 'estado': 'pagada', 'valor_interes': 5000.0},
          {'tarjeta_id': 10, 'estado': 'PENDIENTE', 'valor_interes': 25000.0},
          {'tarjeta_id': 99, 'estado': 'PENDIENTE', 'valor_interes': 88888.0},
        ],
      );

      expect(r.nombreVisible, 'Nu Credito');
      expect(r.cuotaManejoAnual, 120000.0);
      expect(r.interesPagado, 20000.0);
      expect(r.interesPendiente, 25000.0);
      expect(r.interesTotal, 45000.0);
      expect(r.costoAnualEstimado, 165000.0);
      expect(r.numAvances, 2);
      expect(r.montoAvances, 500000.0);
      expect(r.deudaActual, 1000000.0);
      expect(r.advertencias.any((a) => a.contains('2 avances por \$500.000')), isTrue);
      expect(r.advertencias.any((a) => a.contains('\$25.000')), isTrue);
      expect(r.advertencias.any((a) => a.startsWith('Deuda \$0')), isFalse);
    });

    test('rankearTarjetasParaHoy coincide con calcularPrimerPago y desempata por cupo disponible', () {
      final hoy = DateTime(2027, 1, 1);
      final tarjetas = [
        {
          'id': 1,
          'banco': 'Rappi',
          'nombre_tarjeta': 'RappiCard',
          'fecha_corte': 20,
          'fecha_pago': 1,
          'cupo_total': 5000000.0,
          'cupo_disponible': 4000000.0,
          'activa': 1,
        },
        {
          'id': 2,
          'banco': 'Nu',
          'nombre_tarjeta': 'Nu Credito',
          'fecha_corte': 15,
          'fecha_pago': 4,
          'cupo_total': 3000000.0,
          'cupo_disponible': 1500000.0,
          'activa': 1,
        },
        {
          'id': 3,
          'banco': 'Banco X',
          'nombre_tarjeta': 'Visa X',
          'fecha_corte': 15,
          'fecha_pago': 4,
          'cupo_total': 4000000.0,
          'cupo_disponible': 3500000.0,
          'activa': 1,
        },
        {
          'id': 4,
          'banco': 'Inactiva',
          'nombre_tarjeta': 'Vieja',
          'fecha_corte': 2,
          'fecha_pago': 28,
          'cupo_total': 9000000.0,
          'cupo_disponible': 9000000.0,
          'activa': 0,
        },
        {
          'id': 5,
          'banco': 'Tope',
          'nombre_tarjeta': 'Sin Cupo',
          'fecha_corte': 2,
          'fecha_pago': 28,
          'cupo_total': 2000000.0,
          'cupo_disponible': 0.0,
          'activa': 1,
        },
      ];

      final ranking = rankearTarjetasParaHoy(tarjetas, hoy: hoy);
      expect(ranking.map((o) => o.tarjetaId), [3, 2, 1, 5]);

      final pagoRappi = AmortizationCalculator.calcularPrimerPago('2027-01-01', 20, 1);
      final pagoNu = AmortizationCalculator.calcularPrimerPago('2027-01-01', 15, 4);
      final rappi = ranking.firstWhere((o) => o.tarjetaId == 1);
      final nu = ranking.firstWhere((o) => o.tarjetaId == 2);

      expect(rappi.fechaPrimerPago, pagoRappi);
      expect(rappi.diasSinInteres, 31);
      expect(nu.fechaPrimerPago, pagoNu);
      expect(nu.diasSinInteres, 34);
      expect(ranking.last.tieneCupo, isFalse);
    });

    test('CompraTarjeta.fromMap es retrocompatible con mapas sin categoria_id/categoria_nombre', () {
      final vieja = CompraTarjeta.fromMap({
        'id': 1,
        'tarjeta_id': 2,
        'descripcion': 'Cafe',
        'monto_total': 15000.0,
        'num_cuotas': 1,
        'cuota_actual': 1,
        'tasa_interes_mensual': 0.0,
        'saldo_capital': 15000.0,
        'fecha_compra': '2027-01-01',
        'es_avance': 0,
      });
      expect(vieja.categoriaId, isNull);
      expect(vieja.categoriaNombre, isNull);

      final nueva = CompraTarjeta.fromMap({
        'id': 2,
        'tarjeta_id': 2,
        'descripcion': 'Mercado',
        'monto_total': 80000.0,
        'num_cuotas': 1,
        'cuota_actual': 1,
        'tasa_interes_mensual': 0.0,
        'saldo_capital': 80000.0,
        'fecha_compra': '2027-01-01',
        'es_avance': 0,
        'categoria_id': 2,
        'categoria_nombre': 'Alimentación',
      });
      expect(nueva.categoriaId, 2);
      expect(nueva.categoriaNombre, 'Alimentación');
      expect(nueva.toMap()['categoria_id'], 2);
    });
  });

  group('Integración SQLite: DAO, radiografía y analíticas con tarjeta', () {
    final db = DatabaseService.instance;
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('radiografia_tc_db');
      db.documentsDirectoryProvider = () async => dir;
    });

    tearDown(() async {
      await db.cerrar();
      await dir.delete(recursive: true);
    });

    test('TarjetasDao.getComprasTarjeta expone categoria_id y categoria_nombre por LEFT JOIN', () async {
      await LocalRepository.instance.createTarjeta({
        'banco': 'Nu',
        'nombre_tarjeta': 'Nu Credito',
        'color': '#820AD1',
        'cupo_total': 3000000.0,
        'fecha_corte': 15,
        'fecha_pago': 4,
        'tasa_interes_mensual': 2.0,
        'cupo_avances_total': 0.0,
        'cuota_manejo': 0.0,
      });
      final tId = (await db.query('SELECT id FROM tarjetas_credito LIMIT 1')).first['id'] as int;
      final cats = await db.query("SELECT id FROM categorias_gasto WHERE nombre = 'Alimentación'");
      final alimId = cats.first['id'] as int;

      await LocalRepository.instance.createCompra(tId, {
        'descripcion': 'Mercado',
        'comercio': 'Exito',
        'monto_total': 120000.0,
        'num_cuotas': 1,
        'tasa_ingresada': 0.0,
        'tipo_tasa': 'MENSUAL',
        'fecha_compra': '${mesActual()}-05',
        'es_avance': false,
        'categoria_id': alimId,
      });
      await LocalRepository.instance.createCompra(tId, {
        'descripcion': 'Sin categoria',
        'comercio': '',
        'monto_total': 50000.0,
        'num_cuotas': 1,
        'tasa_ingresada': 0.0,
        'tipo_tasa': 'MENSUAL',
        'fecha_compra': '${mesActual()}-06',
        'es_avance': false,
      });

      final compras = await TarjetasDao.instance.getComprasTarjeta(tId);
      expect(compras, hasLength(2));
      final conCat = compras.firstWhere((c) => c.descripcion == 'Mercado');
      final sinCat = compras.firstWhere((c) => c.descripcion == 'Sin categoria');
      expect(conCat.categoriaId, alimId);
      expect(conCat.categoriaNombre, 'Alimentación');
      expect(sinCat.categoriaId, isNull);
      expect(sinCat.categoriaNombre, isNull);
    });

    test('radiografiasTarjetasProvider y analiticaTableroProvider agregan correctamente', () async {
      final mes = mesActual();
      await LocalRepository.instance.createTarjeta({
        'banco': 'Bancolombia',
        'nombre_tarjeta': 'Visa Oro',
        'color': '#1E3A8A',
        'cupo_total': 4000000.0,
        'fecha_corte': 20,
        'fecha_pago': 5,
        'tasa_interes_mensual': 2.0,
        'cupo_avances_total': 1000000.0,
        'cuota_manejo': 20000.0,
      });
      final tId = (await db.query('SELECT id FROM tarjetas_credito LIMIT 1')).first['id'] as int;
      final alimId = (await db.query("SELECT id FROM categorias_gasto WHERE nombre = 'Alimentación'")).first['id'] as int;
      final transId = (await db.query("SELECT id FROM categorias_gasto WHERE nombre = 'Transporte'")).first['id'] as int;

      await LocalRepository.instance.createGastoFijo({
        'nombre': 'Almuerzo',
        'monto': 30000.0,
        'categoria_id': alimId,
        'es_fijo': 0,
        'dia_pago': 2,
        'mes_referencia': mes,
      });
      // Gasto auto-detectado TC: no debe duplicarse al activar "Incluir compras con tarjeta".
      await LocalRepository.instance.createGastoFijo({
        'nombre': 'Uber auto TC',
        'monto': 15000.0,
        'categoria_id': transId,
        'es_fijo': 0,
        'dia_pago': 3,
        'mes_referencia': mes,
        'notas': 'Auto-detectado · TC Visa Oro',
      });
      await LocalRepository.instance.createCompra(tId, {
        'descripcion': 'Mercado TC',
        'comercio': 'Carulla',
        'monto_total': 100000.0,
        'num_cuotas': 3,
        'tasa_ingresada': 2.0,
        'tipo_tasa': 'MENSUAL',
        'fecha_compra': '$mes-03',
        'es_avance': false,
        'categoria_id': alimId,
      });
      await LocalRepository.instance.createCompra(tId, {
        'descripcion': '(Avance) Efectivo',
        'comercio': 'Avance en efectivo',
        'monto_total': 50000.0,
        'num_cuotas': 2,
        'tasa_ingresada': 2.0,
        'tipo_tasa': 'MENSUAL',
        'fecha_compra': '$mes-04',
        'es_avance': true,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);

      final radios = await container.read(radiografiasTarjetasProvider.future);
      expect(radios, hasLength(1));
      expect(radios.first.cuotaManejoAnual, 240000.0);
      expect(radios.first.numAvances, 1);
      expect(radios.first.montoAvances, 50000.0);
      expect(radios.first.interesPendiente, greaterThan(0));

      final ranking = await container.read(mejorTarjetaHoyProvider.future);
      expect(ranking, hasLength(1));

      final analitica = await container.read(analiticaTableroProvider(mes).future);
      expect(analitica.totalComprasTarjetaMes, 150000.0);
      // Sin tarjeta: solo gastos_fijos (Alimentación 30k, Transporte 15k)
      expect(analitica.categorias.firstWhere((c) => c.nombre == 'Alimentación').valor, 30000.0);
      expect(analitica.categorias.firstWhere((c) => c.nombre == 'Transporte').valor, 15000.0);
      // Con tarjeta: excluye auto-detectado TC de gastos_fijos y suma compras_tarjeta (null -> Otros)
      expect(analitica.categoriasConTarjeta.firstWhere((c) => c.nombre == 'Alimentación').valor, 130000.0);
      expect(analitica.categoriasConTarjeta.firstWhere((c) => c.nombre == 'Otros').valor, 50000.0);
      expect(analitica.categoriasConTarjeta.any((c) => c.nombre == 'Transporte'), isFalse);
    });
  });

  group('Widgets: FormCompra categoría, donut con toggle y radiografía en detalle', () {
    testWidgets('FormCompra precarga categoría al editar y persiste nueva categoría', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final db = DatabaseService.instance;
      final dir = Directory.systemTemp.createTempSync('form_compra_cat');
      db.documentsDirectoryProvider = () async => dir;

      try {
        late int tarjetaId;
        late int compraId;
        late int alimId;
        late int transId;
        await tester.runAsync(() async {
          await LocalRepository.instance.createTarjeta({
            'banco': 'Nu',
            'nombre_tarjeta': 'Nu Credito',
            'color': '#820AD1',
            'cupo_total': 3000000.0,
            'fecha_corte': 15,
            'fecha_pago': 1,
            'tasa_interes_mensual': 2.0,
            'cupo_avances_total': 0.0,
            'cuota_manejo': 0.0,
          });
          tarjetaId = (await db.query('SELECT id FROM tarjetas_credito LIMIT 1')).first['id'] as int;
          alimId = (await db.query("SELECT id FROM categorias_gasto WHERE nombre = 'Alimentación'")).first['id'] as int;
          transId = (await db.query("SELECT id FROM categorias_gasto WHERE nombre = 'Transporte'")).first['id'] as int;
          final res = await LocalRepository.instance.createCompra(tarjetaId, {
            'descripcion': 'Super',
            'comercio': 'Exito',
            'monto_total': 100000.0,
            'num_cuotas': 1,
            'tasa_ingresada': 0.0,
            'tipo_tasa': 'MENSUAL',
            'fecha_compra': '2027-01-01',
            'es_avance': false,
            'categoria_id': alimId,
          });
          compraId = res['data']['compra_id'] as int;
        });

        late Map<String, dynamic> compraMap;
        await tester.runAsync(() async {
          compraMap = (await db.query('SELECT * FROM compras_tarjeta WHERE id = ?', [compraId])).first;
        });

        var guardado = false;
        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: TextButton(
                  onPressed: () => showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => FormCompra(
                      tarjetaId: tarjetaId,
                      tasaDefecto: 2.0,
                      compra: compraMap,
                      onSave: () => guardado = true,
                    ),
                  ),
                  child: const Text('Editar'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Editar'));
        for (var i = 0; i < 6; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 80));
        }

        final campoCat = find.byWidgetPredicate((w) => w is GCampo && w.etiqueta == 'Categoría');
        expect(campoCat, findsOneWidget);
        expect(find.text('Alimentación'), findsOneWidget);

        await tester.tap(find.descendant(of: campoCat, matching: find.byType(DropdownButtonFormField<int?>)));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Transporte').last);
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Guardar compra'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar compra'));
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(guardado, isTrue);
        late Map<String, dynamic> actualizada;
        await tester.runAsync(() async {
          actualizada = (await db.query('SELECT categoria_id FROM compras_tarjeta WHERE id = ?', [compraId])).first;
        });
        expect(actualizada['categoria_id'], transId);
      } finally {
        await tester.runAsync(() => db.cerrar());
        dir.deleteSync(recursive: true);
      }
    });

    testWidgets('ModulosAnaliticaTablero activa toggle de tarjeta sin alterar Habituales/Todos', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);

      const datos = AnaliticaTableroDatos(
        mes: ResumenMes(mes: '2027-01', ingresos: 1000000, gastos: 300000, cuotas: 0, extraordinarios: 100000),
        historia: [],
        categorias: [CategoriaGasto('Alimentación', 200000), CategoriaGasto('Otros', 100000)],
        categoriasHabituales: [CategoriaGasto('Alimentación', 200000)],
        categoriasConTarjeta: [CategoriaGasto('Alimentación', 250000), CategoriaGasto('Otros', 150000)],
        categoriasHabitualesConTarjeta: [CategoriaGasto('Alimentación', 250000), CategoriaGasto('Otros', 50000)],
        totalComprasTarjetaMes: 100000,
        extraordinarios: [{'nombre': 'Viaje', 'monto': 100000.0}],
        salud: HealthScore(
          score: 80,
          equilibrioScore: 80,
          deudaScore: 100,
          liquidezScore: 80,
          ahorroScore: 70,
        ),
        endeudamiento: 0,
        comprometido: 30,
        capitalPorMes: {},
        mesCuotas: null,
        bancos: [],
        interesMesCuotas: 0,
        interesPendiente: 0,
        diasRestantes: 10,
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: ModulosAnaliticaTablero(
                datos: datos,
                modulos: {AnalyticsModuleIds.categorias},
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Inicialmente: Habituales sin tarjeta (formatCOP(200000))
      expect(find.text('Habituales'), findsOneWidget);
      expect(find.text('Todos'), findsOneWidget);
      expect(find.text('Incluir compras con tarjeta'), findsOneWidget);
      expect(find.text(formatCOP(200000)), findsWidgets);

      // Activar compras con tarjeta: Habituales + tarjeta (formatCOP(300000))
      await tester.tap(find.text('Incluir compras con tarjeta'));
      await tester.pumpAndSettle();
      expect(find.text(formatCOP(300000)), findsWidgets);

      // Cambiar a Todos manteniendo toggle de tarjeta: Todos + tarjeta (formatCOP(400000))
      await tester.tap(find.text('Todos'));
      await tester.pumpAndSettle();
      expect(find.text(formatCOP(400000)), findsWidgets);
    });

    testWidgets('TarjetaDetalleScreen muestra radiografía de costo anual con advertencia', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final db = DatabaseService.instance;
      final dir = Directory.systemTemp.createTempSync('detalle_radiografia');
      db.documentsDirectoryProvider = () async => dir;

      try {
        late dynamic tarjeta;
        await tester.runAsync(() async {
          await LocalRepository.instance.createTarjeta({
            'banco': 'Bancolombia',
            'nombre_tarjeta': 'Visa Oro',
            'color': '#1E3A8A',
            'cupo_total': 5000000.0,
            'fecha_corte': 20,
            'fecha_pago': 5,
            'tasa_interes_mensual': 2.0,
            'cupo_avances_total': 0.0,
            'cuota_manejo': 20000.0,
          });
          tarjeta = (await TarjetasDao.instance.getTarjetas()).first;
        });

        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              home: TarjetaDetalleScreen(tarjeta: tarjeta),
            ),
          ),
        );
        for (var i = 0; i < 40; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
          await tester.pump(const Duration(milliseconds: 50));
          if (find.text('RADIOGRAFÍA DE COSTO ANUAL').evaluate().isNotEmpty &&
              find.text('Deuda \$0 pero cobra \$240.000/año de manejo').evaluate().isNotEmpty) {
            break;
          }
        }

        expect(find.text('RADIOGRAFÍA DE COSTO ANUAL'), findsOneWidget);
        expect(find.text('Deuda \$0 pero cobra \$240.000/año de manejo'), findsOneWidget);
      } finally {
        await tester.runAsync(() => db.cerrar());
        dir.deleteSync(recursive: true);
      }
    });
  });
}
