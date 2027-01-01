import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/csv_exporter.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/insights_accionables.dart';
import 'package:gastos_e_ingresos/core/patrimonio_neto.dart';
import 'package:gastos_e_ingresos/core/pdf_report_generator.dart';
import 'package:gastos_e_ingresos/providers/insights_provider.dart';
import 'package:gastos_e_ingresos/providers/patrimonio_provider.dart';
import 'package:gastos_e_ingresos/screens/analytics/analytics_tablero.dart';
import 'package:gastos_e_ingresos/screens/patrimonio_screen.dart';
import 'package:gastos_e_ingresos/screens/settings_screen.dart';
import 'package:gastos_e_ingresos/widgets/g_donut.dart';
import 'package:gastos_e_ingresos/widgets/insights_cards.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await initializeDateFormatting('es');
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('calcularInsightsAccionables', () {
    final tarjetasFixture = <Map<String, dynamic>>[
      {
        'id': 1,
        'banco': 'RappiCard',
        'nombre_tarjeta': 'RappiCard Visa 9207',
        'cupo_total': 6100000.0,
        'cupo_disponible': 3747554.94,
        'cuota_manejo': 0.0,
        'activa': 1,
      },
      {
        'id': 2,
        'banco': 'Nu',
        'nombre_tarjeta': 'Nu Tarjeta de Credito',
        'cupo_total': 1000000.0,
        'cupo_disponible': 1000000.0,
        'cuota_manejo': 20000.0,
        'activa': 1,
      },
    ];

    final suscripcionesFixture = <Map<String, dynamic>>[
      {
        'id': 1,
        'nombre': 'Google One',
        'monto': 31000.0,
        'dia_cobro': 26,
        'frecuencia': 'Mensual',
        'fecha_ultimo_cobro': null,
        'activa': 1,
      },
      {
        'id': 2,
        'nombre': 'Claude (Anthropic)',
        'monto': 63490.0,
        'dia_cobro': 21,
        'frecuencia': 'Mensual',
        'fecha_ultimo_cobro': '2026-12-22',
        'activa': 1,
      },
    ];

    final ahorrosFixture = <Map<String, dynamic>>[
      {
        'id': 1,
        'nombre': 'Semestre u',
        'meta_monto': 2400000.0,
        'monto_actual': 0.0,
        'cuota_monto': 400000.0,
        'frecuencia_cuota': 'Quincenal',
        'fecha_meta': '2027-06-01',
        'activo': 1,
      },
    ];

    test('detecta los 5 hallazgos reales en orden de prioridad', () {
      final hallazgos = calcularInsightsAccionables(
        tarjetas: tarjetasFixture,
        cantidadPorAclarar: 6,
        totalPorAclarar: 177668.92,
        suscripciones: suscripcionesFixture,
        ahorros: ahorrosFixture,
        proximasFacturas: const [
          (
            tarjetaId: 1,
            nombreTarjeta: 'RappiCard Visa 9207',
            mes: '2027-02',
            total: 1377737.86,
          ),
        ],
        nominaMensual: 2400000.0,
        hoy: DateTime(2026, 12, 27),
      );

      expect(hallazgos.map((h) => h.tipo).toList(), [
        TipoInsight.facturaAlta,
        TipoInsight.tcSinUsoManejo,
        TipoInsight.porAclarar,
        TipoInsight.suscripcionPendiente,
        TipoInsight.metaSobrecuota,
      ]);

      // 1. Factura alta > 40% nómina
      expect(hallazgos[0].id, 'factura_alta_1_2027-02');
      expect(hallazgos[0].titulo, contains('57%'));

      // 2. Nu TC deuda $0 + manejo anual $240.000
      expect(hallazgos[1].id, 'tc_manejo_2');
      expect(hallazgos[1].titulo, contains('Nu Tarjeta de Credito'));
      expect(hallazgos[1].titulo, contains(r'$0'));
      expect(hallazgos[1].titulo, contains('${formatCOP(240000)}/año'));

      // 3. 6 movimientos por aclarar
      expect(hallazgos[2].id, 'por_aclarar');
      expect(hallazgos[2].titulo, contains('6 movimientos por aclarar'));

      // 4. Google One sin cobro después del día 26 (Claude sí se cobró)
      expect(hallazgos[3].id, 'sub_pendiente_1_2026-12');
      expect(hallazgos[3].titulo, contains('Google One'));
      expect(hallazgos[3].titulo, contains(formatCOP(31000)));

      // 5. Semestre u con sobrecuota > 1.25x
      expect(hallazgos[4].id, 'meta_sobrecuota_1');
      expect(hallazgos[4].titulo, contains('Semestre u'));
      expect(hallazgos[4].montoSugerido, greaterThan(0));
      expect(hallazgos[4].montoSugerido!, lessThan(400000));
    });

    test('no dispara suscripción antes de dia_cobro ni factura <= 40%', () {
      final hallazgos = calcularInsightsAccionables(
        tarjetas: tarjetasFixture,
        cantidadPorAclarar: 0,
        totalPorAclarar: 0,
        suscripciones: suscripcionesFixture,
        ahorros: const [],
        proximasFacturas: const [
          (
            tarjetaId: 1,
            nombreTarjeta: 'RappiCard Visa 9207',
            mes: '2027-02',
            total: 960000.0, // exactamente 40%
          ),
        ],
        nominaMensual: 2400000.0,
        hoy: DateTime(2027, 1, 1),
      );

      expect(hallazgos.map((h) => h.tipo).toList(), [TipoInsight.tcSinUsoManejo]);
    });

    test('persiste IDs descartados en SharedPreferences', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(await container.read(insightsDescartadosProvider.future), isEmpty);
      await container.read(insightsDescartadosProvider.notifier).descartar('tc_manejo_2');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getStringList(insightsDescartadosPrefsKey), ['tc_manejo_2']);

      // Simular recarga con un nuevo container.
      final container2 = ProviderContainer();
      addTearDown(container2.dispose);
      expect(
        await container2.read(insightsDescartadosProvider.future),
        {'tc_manejo_2'},
      );
    });
  });

  group('InsightsCards widget', () {
    testWidgets('muestra máximo 3 tarjetas y promueve la 4a al descartar', (tester) async {
      final lista = [
        for (var i = 1; i <= 4; i++)
          InsightAccionable(
            id: 'ins_$i',
            tipo: TipoInsight.porAclarar,
            prioridad: i,
            titulo: 'Insight #$i',
            detalle: 'Detalle #$i',
            accionLabel: 'Abrir',
          ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            insightsProvider.overrideWith((ref) async {
              final desc = await ref.watch(insightsDescartadosProvider.future);
              return lista.where((e) => !desc.contains(e.id)).toList();
            }),
          ],
          child: const MaterialApp(
            home: Scaffold(body: SingleChildScrollView(child: InsightsCards())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Insight #1'), findsOneWidget);
      expect(find.text('Insight #2'), findsOneWidget);
      expect(find.text('Insight #3'), findsOneWidget);
      expect(find.text('Insight #4'), findsNothing);
      expect(find.text('+1 más'), findsOneWidget);

      await tester.tap(find.byTooltip('Descartar').first);
      await tester.pumpAndSettle();

      expect(find.text('Insight #1'), findsNothing);
      expect(find.text('Insight #4'), findsOneWidget);
      expect(find.text('+1 más'), findsNothing);
    });
  });

  group('CsvExporter', () {
    test('escapa RFC-4180 (comas, comillas, saltos y null)', () {
      expect(CsvExporter.escaparCelda(null), '');
      expect(CsvExporter.escaparCelda('simple'), 'simple');
      expect(CsvExporter.escaparCelda('uno, dos'), '"uno, dos"');
      expect(CsvExporter.escaparCelda('dice "hola"'), '"dice ""hola"""');
      expect(CsvExporter.escaparCelda('linea1\nlinea2'), '"linea1\nlinea2"');
    });

    test('exportarMovimientosCsv incluye BOM UTF-8 y las 4 fuentes', () {
      final csv = CsvExporter.exportarMovimientosCsv(
        movimientos: [
          {
            'tipo': 'GASTO',
            'fecha': '2027-01-01',
            'descripcion': 'Café, pan',
            'cuenta_nombre': 'Nequi',
            'monto': 12500.0,
            'origen': 'manual',
            'ref_tabla': null,
          },
        ],
        gastos: [
          {
            'nombre': 'Arriendo "Apto"',
            'monto': 900000.0,
            'dia_pago': 5,
            'es_fijo': 1,
            'mes_referencia': '2027-01',
            'categoria_nombre': 'Vivienda',
            'notas': null,
          },
        ],
        ingresos: [
          {
            'descripcion': 'Nómina',
            'monto': 2400000.0,
            'es_fijo': 1,
            'fecha': '2027-01-15',
            'mes_referencia': '2027-01',
            'categoria_nombre': 'Salario',
            'notas': '',
          },
        ],
        comprasTarjeta: [
          {
            'descripcion': 'Monitor',
            'monto_total': 600000.0,
            'num_cuotas': 3,
            'fecha_compra': '2027-01-02',
            'es_avance': 0,
            'nombre_tarjeta': 'RappiCard',
            'categoria_nombre': 'Tecnología',
          },
        ],
      );

      expect(csv.startsWith(CsvExporter.utf8Bom), isTrue);
      expect(csv, contains('Tipo,Fecha,Concepto,Categoria/Cuenta,Monto,Detalle,Notas\r\n'));
      expect(csv, contains('Movimiento (GASTO),2027-01-01,"Café, pan",Nequi,12500,manual,'));
      expect(csv, contains('Gasto,2027-01-05,"Arriendo ""Apto""",Vivienda,900000,Fijo,'));
      expect(csv, contains('Ingreso,2027-01-15,Nómina,Salario,2400000,Fijo,'));
      expect(csv, contains('Compra TC,2027-01-02,Monitor,RappiCard · Tecnología,600000,3 cuotas,'));
    });
  });

  group('PdfReportGenerator enriquecido', () {
    test('construye PDF con cuentas, patrimonio, categorías y metas', () async {
      final data = <String, dynamic>{
        'capacidad_crediticia': {
          'ingresos_mes': 2400000.0,
          'total_gastos_fijos': 800000.0,
          'cuotas_tarjetas_mes': 500000.0,
          'total_suscripciones': 100000.0,
          'liquidez_disponible': 1000000.0,
          'porcentaje_endeudamiento': 20.8,
        },
        'totales': {
          'total_ahorros': 300000.0,
          'cuentas_cobrar': 750000.0,
          'deuda_tarjetas': 1200000.0,
        },
        'cuentas': [
          {'nombre': 'Nu', 'tipo': 'debito', 'saldo': 2000000.0},
          {'nombre': 'Nequi', 'tipo': 'billetera', 'saldo': 150000.0},
        ],
        'patrimonio_neto': {
          'liquido_neto': 1250000.0,
          'total_con_cartera': 2000000.0,
        },
        'categorias': [
          {'nombre': 'Alimentación', 'valor': 500000.0},
          {'nombre': 'Transporte', 'valor': 300000.0},
        ],
        'ahorros': [
          {'nombre': 'Semestre u', 'monto_actual': 300000.0, 'meta_monto': 2400000.0},
        ],
        'proximas_cuotas': [
          {
            'compra_descripcion': 'Laptop',
            'nombre_tarjeta': 'RappiCard',
            'fecha_vencimiento': '2027-02-01',
            'numero_cuota': 2,
            'valor_cuota': 500000.0,
          },
        ],
      };

      final doc = PdfReportGenerator.buildDocument(data);
      final bytes = await doc.save();
      expect(bytes.length, greaterThan(1000));
    });
  });

  group('calcularDeltaMoM', () {
    test('calcula polaridad favorable/desfavorable y sin datos previos', () {
      final sinPrev = calcularDeltaMoM(100000, null, subirEsBueno: false);
      expect(sinPrev.sinDatosPrevios, isTrue);
      expect(sinPrev.etiqueta('dic'), 'Sin datos previos');

      final ceroPrev = calcularDeltaMoM(100000, 0, subirEsBueno: true);
      expect(ceroPrev.sinDatosPrevios, isTrue);

      final gastoSube = calcularDeltaMoM(120, 100, subirEsBueno: false);
      expect(gastoSube.porcentaje, closeTo(20, 0.001));
      expect(gastoSube.favorable, isFalse);
      expect(gastoSube.etiqueta('dic'), '+20% vs dic');

      final liquidezSube = calcularDeltaMoM(150, 100, subirEsBueno: true);
      expect(liquidezSube.favorable, isTrue);
      expect(liquidezSube.etiqueta('dic'), '+50% vs dic');
    });
  });

  group('GDonut onSliceTap', () {
    testWidgets('dispara onSliceTap al tocar fila de leyenda', (tester) async {
      String? seleccionada;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: GDonut(
              items: const [
                ('Alimentación', 200000, Colors.orange),
                ('Transporte', 100000, Colors.blue),
              ],
              centro: r'$300.000',
              etiquetaCentro: 'gastado',
              onSliceTap: (label) => seleccionada = label,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Alimentación'));
      await tester.pumpAndSettle();
      expect(seleccionada, 'Alimentación');
    });
  });

  group('PatrimonioScreen ene 27', () {
    testWidgets('renderiza gráfica con último mes ene 27 sin overflow', (tester) async {
      // Tamaño lógico amplio para compensar la métrica cuadrada de la fuente Ahem en tests.
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final datos = DatosPatrimonio(
        actual: const ComponentesPatrimonio(
          cuentas: 2200000,
          ahorros: 300000,
          deudaTarjetas: 1000000,
          porCobrar: 750000,
        ),
        serie: [
          for (var i = 0; i < 6; i++)
            PuntoPatrimonio(
              DateTime(2026, 8 + i, 1),
              ComponentesPatrimonio(
                cuentas: 1500000.0 + i * 140000,
                ahorros: 100000.0 + i * 40000,
                deudaTarjetas: 900000.0,
                porCobrar: 750000.0,
              ),
            ),
        ],
        cuentas: const [(nombre: 'Nu', monto: 2200000)],
        ahorros: const [(nombre: 'Semestre u', monto: 300000)],
        tarjetas: const [(nombre: 'RappiCard', monto: 1000000)],
        porCobrar: const [(nombre: 'Crisstian', monto: 750000)],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            patrimonioProvider.overrideWith((ref) async => datos),
          ],
          child: const MaterialApp(home: PatrimonioScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Patrimonio neto'), findsOneWidget);
      expect(find.text('Evolución mensual'), findsOneWidget);
      expect(find.text('ene 27'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('SettingsScreen reglas y respaldos locales', () {
    testWidgets('muestra Reglas aprendidas y respaldos locales con confirmación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      const channel = MethodChannel('gastos_app/notification_control');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        if (call.method == 'isPermissionGranted' || call.method == 'isLoggingEnabled') {
          return false;
        }
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final tmpDir = Directory.systemTemp.createTempSync('settings_respaldos_');
      addTearDown(() {
        if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
      });
      final respaldosDir = Directory(p.join(tmpDir.path, 'respaldos'))..createSync(recursive: true);
      final respaldoFile = File(p.join(respaldosDir.path, 'finanzas_20270101_091500.db'))
        ..writeAsBytesSync(List<int>.filled(2048, 1));
      expect(respaldoFile.existsSync(), isTrue);

      final prevProvider = DatabaseService.instance.documentsDirectoryProvider;
      DatabaseService.instance.documentsDirectoryProvider = () async => tmpDir;
      addTearDown(() => DatabaseService.instance.documentsDirectoryProvider = prevProvider);

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: SettingsScreen()),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        if (find.text('01/01/2027 · 09:15').evaluate().isNotEmpty) break;
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      }
      await tester.pump(const Duration(milliseconds: 50));

      expect(find.text('Reglas aprendidas'), findsOneWidget);
      expect(find.text('Respaldos locales'), findsOneWidget);
      expect(find.text('01/01/2027 · 09:15'), findsOneWidget);
      expect(find.text('2 KB'), findsOneWidget);

      await tester.tap(find.text('01/01/2027 · 09:15'));
      await tester.pumpAndSettle();
      expect(find.text('¿Restaurar respaldo?'), findsOneWidget);
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Restaurar respaldo?'), findsNothing);
    });
  });
}
