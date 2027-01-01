import 'dart:async';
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
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/pdf_report_generator.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/models/suscripcion.dart';
import 'package:gastos_e_ingresos/providers/ahorros_provider.dart';
import 'package:gastos_e_ingresos/providers/analytics_profile_provider.dart';
import 'package:gastos_e_ingresos/providers/analytics_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_cobrar_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_provider.dart';
import 'package:gastos_e_ingresos/providers/dashboard_provider.dart';
import 'package:gastos_e_ingresos/providers/datos_version_provider.dart';
import 'package:gastos_e_ingresos/providers/gastos_provider.dart';
import 'package:gastos_e_ingresos/providers/ingresos_provider.dart';
import 'package:gastos_e_ingresos/providers/logros_provider.dart';
import 'package:gastos_e_ingresos/providers/suscripciones_provider.dart';
import 'package:gastos_e_ingresos/screens/analytics_screen.dart';
import 'package:gastos_e_ingresos/screens/mas_screen.dart';
import 'package:gastos_e_ingresos/screens/reporte_detallado_screen.dart';
import 'package:gastos_e_ingresos/screens/simulador_financiero_screen.dart';
import 'package:gastos_e_ingresos/screens/suscripciones_screen.dart';
import 'package:gastos_e_ingresos/screens/tarjetas/forms.dart';
import 'package:gastos_e_ingresos/widgets/diseno_g.dart';
import 'package:gastos_e_ingresos/widgets/modal_g.dart';

BalanceMes _balancePrueba({required double disponible}) => BalanceMes(
      disponible: disponible,
      inicioMes: disponible,
      antes: 0,
      empezoEsteMes: false,
      ingresos: 0,
      gastos: 0,
      gastosSinIdentificar: 0,
      pagosTarjeta: 0,
      porClasificar: 0,
      porPagar: 0,
    );

Map<String, dynamic> _dashData({
  double ingresos = 0,
  double gastos = 0,
  double cuotas = 0,
  double subs = 0,
  double ahorros = 0,
  double deudaTarjetas = 0,
  double? pctEndeudamiento,
  BalanceMes? balance,
  List<Map<String, dynamic>> tarjetas = const [],
  List<Map<String, dynamic>> bolsillos = const [],
}) {
  final egresos = gastos + cuotas + subs;
  final pct = pctEndeudamiento ?? (ingresos > 0 ? cuotas / ingresos * 100 : (cuotas > 0 ? 100.0 : 0.0));
  return {
    'capacidad_crediticia': {
      'ingresos_mes': ingresos,
      'total_gastos_fijos': gastos,
      'cuotas_tarjetas_mes': cuotas,
      'total_suscripciones': subs,
      'liquidez_disponible': ingresos - egresos,
      'porcentaje_endeudamiento': pct,
    },
    'balance': balance,
    'totales': {
      'deuda_tarjetas': deudaTarjetas,
      'cuentas_cobrar': 0.0,
      'total_ahorros': ahorros,
    },
    'tarjetas': tarjetas,
    'proximas_cuotas': const <Map<String, dynamic>>[],
    'cuentas_en_mora': const <Map<String, dynamic>>[],
    'ahorros': bolsillos,
  };
}

LogroDefinicion _logro(String clave) =>
    catalogoLogros.firstWhere((l) => l.clave == clave);

class _PerfilReporteNotifier extends AnalyticsProfileNotifier {
  @override
  AnalyticsProfileState build() => const AnalyticsProfileState(
        perfiles: [
          AnalyticsProfile(
            id: 'perfil_reporte',
            nombre: 'Reporte Detallado',
            modulos: [AnalyticsModuleIds.reporteDetallado],
          ),
        ],
        perfilActivoId: 'perfil_reporte',
      );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  setUpAll(() async {
    AppTheme.usarFuentes = false;
    await initializeDateFormatting('es', null);
  });

  group('Suscripcion.costoMensual y normalizacion en UI', () {
    test('calcula costoMensual equivalente para Mensual, Anual y Semanal', () {
      final mensual = Suscripcion(
        id: 1,
        nombre: 'Netflix',
        monto: 30000,
        diaCobro: 5,
        frecuencia: 'Mensual',
        color: '#E50914',
      );
      final anual = Suscripcion(
        id: 2,
        nombre: 'Prime',
        monto: 120000,
        diaCobro: 10,
        frecuencia: 'Anual',
        color: '#FF9900',
      );
      final semanal = Suscripcion(
        id: 3,
        nombre: 'Prensa',
        monto: 12000,
        diaCobro: 1,
        frecuencia: 'Semanal',
        color: '#4F46E5',
      );

      expect(mensual.costoMensual, closeTo(30000.0, 1e-6));
      expect(anual.costoMensual, closeTo(10000.0, 1e-6));
      expect(semanal.costoMensual, closeTo(52000.0, 1e-6));
    });

    testWidgets('SuscripcionesScreen usa costoMensual y no suma el monto anual crudo', (tester) async {
      final subs = [
        Suscripcion(
          id: 1,
          nombre: 'Spotify',
          monto: 20000,
          diaCobro: 5,
          frecuencia: 'Mensual',
          color: '#1DB954',
          activa: 1,
        ),
        Suscripcion(
          id: 2,
          nombre: 'Dominio',
          monto: 120000,
          diaCobro: 10,
          frecuencia: 'Anual',
          color: '#4F46E5',
          activa: 1,
        ),
        Suscripcion(
          id: 3,
          nombre: 'Inactiva',
          monto: 50000,
          diaCobro: 15,
          frecuencia: 'Mensual',
          color: '#4F46E5',
          activa: 0,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            suscripcionesProvider.overrideWith((_) async => subs),
          ],
          child: const MaterialApp(home: SuscripcionesScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // 20.000 (mensual) + 120.000/12 (anual = 10.000) = 30.000/mes (no 140.000).
      expect(find.text(formatCOP(30000)), findsOneWidget);
      expect(find.text(formatCOP(140000)), findsNothing);
    });

    testWidgets('MasScreen muestra el gasto mensual normalizado en la fila de Suscripciones', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final subs = [
        Suscripcion(
          id: 1,
          nombre: 'Spotify',
          monto: 20000,
          diaCobro: 5,
          frecuencia: 'Mensual',
          color: '#1DB954',
          activa: 1,
        ),
        Suscripcion(
          id: 2,
          nombre: 'Dominio',
          monto: 120000,
          diaCobro: 10,
          frecuencia: 'Anual',
          color: '#4F46E5',
          activa: 1,
        ),
      ];

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cuentasProvider.overrideWith((_) async => const []),
            ingresosProvider.overrideWith((ref, mes) async => const []),
            gastosProvider.overrideWith((ref, mes) async => const []),
            cuentasCobrarProvider.overrideWith((_) async => const []),
            suscripcionesProvider.overrideWith((_) async => subs),
            ahorrosProvider.overrideWith((_) async => const []),
            logrosProvider.overrideWith((_) async => const []),
          ],
          child: const MaterialApp(home: MasScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('${formatCOP(30000)}/mes · 2 activas'), findsOneWidget);
      expect(find.text('${formatCOP(140000)}/mes · 2 activas'), findsNothing);
    });
  });

  group('HealthScore sin doble conteo de liquidez', () {
    test('sin BalanceMes usa pesos 40/35/25 y no duplica Liquidez en factores ni weakestFactor', () {
      // deuda=100, equilibrio=50, ahorro=0.
      // Fórmula vieja con doble conteo (50% equilibrio): 100*0.35 + 50*0.50 = 60.
      // Fórmula nueva 3 factores (40/35/25): 100*0.40 + 50*0.35 + 0*0.25 = 57.5 -> 58.
      final s = calculateHealthScore(_dashData(
        ingresos: 4000000,
        gastos: 2000000,
        cuotas: 0,
        ahorros: 0,
        deudaTarjetas: 0,
      ));

      expect(s.deudaScore, 100);
      expect(s.equilibrioScore, 50);
      expect(s.liquidezScore, 50); // compat API
      expect(s.ahorroScore, 0);
      expect(s.conLiquidezCuentas, isFalse);
      expect(s.score, 58);
      expect(s.factores.length, 3);
      expect(s.factores.any((f) => f.$1 == 'Liquidez en cuentas'), isFalse);

      // Si equilibrio es el menor (ahorro=100, deuda=100, equilibrio=20),
      // weakestFactor debe ser 'Equilibrio' y nunca 'Liquidez'.
      final eqMenor = calculateHealthScore(_dashData(
        ingresos: 4000000,
        gastos: 3200000,
        cuotas: 0,
        ahorros: 5000000,
        deudaTarjetas: 0,
      ));
      expect(eqMenor.equilibrioScore, 20);
      expect(eqMenor.weakestFactor, 'Equilibrio');
    });

    test('con BalanceMes calcula liquidezScore distinto y expone 4 factores (35/25/20/20)', () {
      // ingresos=4M, egresos=2M -> equilibrio=50, deuda=100, ahorro=0.
      // disponible=500k -> liquidezScore = (500k / 2M) * 100 = 25 (distinto de equilibrio=50).
      // global = 100*0.35 + 50*0.25 + 25*0.20 + 0*0.20 = 35 + 12.5 + 5 = 52.5 -> 53.
      final s = calculateHealthScore(_dashData(
        ingresos: 4000000,
        gastos: 2000000,
        cuotas: 0,
        ahorros: 0,
        deudaTarjetas: 0,
        balance: _balancePrueba(disponible: 500000),
      ));

      expect(s.conLiquidezCuentas, isTrue);
      expect(s.equilibrioScore, 50);
      expect(s.liquidezScore, 25);
      expect(s.liquidezScore, isNot(s.equilibrioScore));
      expect(s.score, 53);
      expect(s.factores.length, 4);
      expect(s.factores, contains(('Liquidez en cuentas', 25)));

      // Con ahorro alto y deuda baja, Liquidez pasa a ser el factor más débil.
      final liqDebil = calculateHealthScore(_dashData(
        ingresos: 4000000,
        gastos: 2000000,
        cuotas: 0,
        ahorros: 5000000,
        deudaTarjetas: 0,
        balance: _balancePrueba(disponible: 200000),
      ));
      expect(liqDebil.liquidezScore, 10);
      expect(liqDebil.weakestFactor, 'Liquidez');
    });

    test('con BalanceMes y cero egresos devuelve liquidezScore 100 si disponible >= 0 y 0 si < 0', () {
      final pos = calculateHealthScore(_dashData(
        ingresos: 3000000,
        balance: _balancePrueba(disponible: 0),
      ));
      expect(pos.liquidezScore, 100);

      final neg = calculateHealthScore(_dashData(
        ingresos: 3000000,
        balance: _balancePrueba(disponible: -10000),
      ));
      expect(neg.liquidezScore, 0);
    });
  });

  group('catalogoLogros y logrosProvider', () {
    test('primer_ingreso retorna 0 sin ingresos historicos ni del mes', () {
      final eval = _logro('primer_ingreso').evaluador;
      expect(eval({'total_ingresos_historico': 0, 'capacidad_crediticia': {'ingresos_mes': 0}}), 0.0);
      expect(eval({'capacidad_crediticia': {'ingresos_mes': 0}}), 0.0);
      expect(eval({}), 0.0);
      expect(eval({'total_ingresos_historico': 2, 'capacidad_crediticia': {'ingresos_mes': 0}}), 1.0);
      expect(eval({'capacidad_crediticia': {'ingresos_mes': 1500000}}), 1.0);
    });

    test('sin_tarjetas_full falla cuando cupo_disponible <= 50% de cupo_total sin deuda_actual', () {
      final eval = _logro('sin_tarjetas_full').evaluador;

      // Exactamente 50% usado -> debe fallar (0.0)
      expect(
        eval({
          'tarjetas': [
            {'cupo_total': 2000000, 'cupo_disponible': 1000000},
          ],
        }),
        0.0,
      );

      // 70% usado -> debe fallar (0.0)
      expect(
        eval({
          'tarjetas': [
            {'cupo_total': 2000000, 'cupo_disponible': 600000},
          ],
        }),
        0.0,
      );

      // Una bien (20% usado) y otra mal (60% usado) -> debe fallar (0.0)
      expect(
        eval({
          'tarjetas': [
            {'cupo_total': 1000000, 'cupo_disponible': 800000},
            {'cupo_total': 1000000, 'cupo_disponible': 400000},
          ],
        }),
        0.0,
      );

      // Todas por debajo del 50% -> debe pasar (1.0)
      expect(
        eval({
          'tarjetas': [
            {'cupo_total': 2000000, 'cupo_disponible': 1500000},
            {'cupo_total': 1000000, 'cupo_disponible': 700000},
          ],
        }),
        1.0,
      );
    });

    test('logrosProvider espera dashboardProvider.future e inyecta total_ingresos_historico', () async {
      final db = DatabaseService.instance;
      final dir = Directory.systemTemp.createTempSync('logros_fase1');
      db.documentsDirectoryProvider = () async => dir;

      try {
        final completer = Completer<Map<String, dynamic>>();
        final container = ProviderContainer(
          overrides: [
            dashboardProvider.overrideWith((_) => completer.future),
          ],
        );
        addTearDown(container.dispose);

        // Iniciar lectura antes de que dashboardProvider resuelva (carrera en frío).
        final logrosFuture = container.read(logrosProvider.future);

        await Future<void>.delayed(const Duration(milliseconds: 30));
        final data = _dashData(
          ingresos: 0,
          tarjetas: [
            {'cupo_total': 1000000, 'cupo_disponible': 300000}, // 70% usada
          ],
        );
        data['health_score'] = calculateHealthScore(data);
        completer.complete({'ok': true, 'data': data});

        final logros = await logrosFuture;
        final primerIngreso = logros.firstWhere((l) => l.clave == 'primer_ingreso');
        final sinTope = logros.firstWhere((l) => l.clave == 'sin_tarjetas_full');

        expect(primerIngreso.completado, isFalse);
        expect(primerIngreso.progreso, 0.0);
        expect(sinTope.completado, isFalse);
        expect(sinTope.progreso, 0.0);

        // Al insertar un ingreso histórico y refrescar, primer_ingreso se completa.
        await LocalRepository.instance.createIngreso({
          'categoria_id': 1,
          'descripcion': 'Salario',
          'monto': 2000000,
          'es_fijo': 1,
          'fecha': '2026-12-15',
        });
        container.read(datosVersionProvider.notifier).subir();
        final logrosActualizados = await container.read(logrosProvider.future);
        expect(logrosActualizados.firstWhere((l) => l.clave == 'primer_ingreso').completado, isTrue);
      } finally {
        await db.cerrar();
        dir.deleteSync(recursive: true);
      }
    });
  });

  group('PdfReportGenerator egresos con suscripciones', () {
    test('calcularTotalEgresos incluye suscripciones y cuadra con liquidez_disponible', () {
      final data = _dashData(
        ingresos: 3000000,
        gastos: 1000000,
        cuotas: 400000,
        subs: 150000,
      );
      final cap = data['capacidad_crediticia'] as Map<String, dynamic>;
      final egresos = PdfReportGenerator.calcularTotalEgresos(cap);
      expect(egresos, 1550000.0);
      expect((cap['ingresos_mes'] as num).toDouble() - egresos, cap['liquidez_disponible']);
    });

    test('buildDocument genera PDF valido con suscripciones', () async {
      final data = _dashData(
        ingresos: 3000000,
        gastos: 1000000,
        cuotas: 400000,
        subs: 150000,
      );
      final doc = PdfReportGenerator.buildDocument(data);
      final bytes = await doc.save();
      expect(bytes, isNotEmpty);
    });
  });

  group('FormTarjeta y FormCompra', () {
    test('FormCompra.formatearDescripcion preserva el motivo del avance y evita prefijo duplicado', () {
      expect(FormCompra.formatearDescripcion('PruebaAvance', esAvance: true), '(Avance) PruebaAvance');
      expect(FormCompra.formatearDescripcion('  Efectivo viaje  ', esAvance: true), '(Avance) Efectivo viaje');
      expect(FormCompra.formatearDescripcion('   ', esAvance: true), '(Avance)');
      expect(FormCompra.formatearDescripcion('(Avance) Viaje', esAvance: true), '(Avance) Viaje');
      expect(FormCompra.formatearDescripcion('Televisor', esAvance: false), 'Televisor');
    });

    testWidgets('FormTarjeta inicia Cupo Avances en 0 y dispone controladores sin error', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: FormTarjeta(onSave: () {}),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final campoAvances = find.ancestor(
        of: find.text('Cupo Avances (\$)'),
        matching: find.byType(GCampo),
      );
      final textField = tester.widget<TextFormField>(
        find.descendant(of: campoAvances, matching: find.byType(TextFormField)),
      );
      expect(textField.controller?.text, '0');
      expect(textField.controller?.text, isNot('100'));

      // Desmontar el widget valida que dispose() libere todo limpiamente.
      await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
      await tester.pumpAndSettle();
    });

    testWidgets('FormCompra en modo avance guarda "(Avance) <motivo>" en SQLite', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final db = DatabaseService.instance;
      final dir = Directory.systemTemp.createTempSync('form_compra_avance');
      db.documentsDirectoryProvider = () async => dir;

      try {
        late int tarjetaId;
        await tester.runAsync(() async {
          await LocalRepository.instance.createTarjeta({
            'banco': 'Nu',
            'nombre_tarjeta': 'Nu Credito',
            'color': '#7C3AED',
            'cupo_total': 3000000.0,
            'fecha_corte': 15,
            'fecha_pago': 1,
            'tasa_interes_mensual': 2.11,
            'cupo_avances_total': 0.0,
            'cuota_manejo': 0.0,
          });
          final filas = await db.query('SELECT id FROM tarjetas_credito LIMIT 1');
          tarjetaId = filas.first['id'] as int;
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
                      tasaDefecto: 2.11,
                      onSave: () => guardado = true,
                    ),
                  ),
                  child: const Text('Abrir'),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Abrir'));
        await tester.pumpAndSettle();

        // Activar "Es un avance de efectivo"
        await tester.tap(find.text('Es un avance de efectivo'));
        await tester.pumpAndSettle();

        final campoMotivo = find.byWidgetPredicate(
          (w) => w is GCampo && w.etiqueta == 'Motivo del avance',
        );
        expect(campoMotivo, findsOneWidget);
        expect(
          find.byWidgetPredicate((w) => w is GCampo && w.etiqueta == 'Comercio'),
          findsNothing,
        );

        await tester.enterText(
          find.descendant(of: campoMotivo, matching: find.byType(TextFormField)),
          'PruebaAvance',
        );

        final campoMonto = find.byWidgetPredicate(
          (w) => w is GCampo && w.etiqueta == 'Monto total',
        );
        await tester.enterText(
          find.descendant(of: campoMonto, matching: find.byType(TextFormField)),
          '100000',
        );

        await tester.ensureVisible(find.text('Guardar compra'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Guardar compra'));
        for (var i = 0; i < 10; i++) {
          await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
          await tester.pump(const Duration(milliseconds: 100));
        }

        expect(guardado, isTrue);
        late List<Map<String, dynamic>> compras;
        await tester.runAsync(() async {
          compras = await db.query('SELECT descripcion, comercio, es_avance FROM compras_tarjeta');
        });
        expect(compras, hasLength(1));
        expect(compras.first['descripcion'], '(Avance) PruebaAvance');
        expect(compras.first['comercio'], 'Avance en efectivo');
        expect(compras.first['es_avance'], 1);
      } finally {
        await tester.runAsync(() => db.cerrar());
        dir.deleteSync(recursive: true);
      }
    });
  });

  group('ReporteDetalladoView', () {
    testWidgets('embebido: true omite cabecera secundaria y renderiza meta_monto, nombre y suscripciones',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(
        ingresos: 2000000,
        gastos: 500000,
        cuotas: 200000,
        subs: 100000,
        bolsillos: [
          {
            'id': 1,
            'nombre': 'Semestre u',
            'meta_monto': 2400000.0,
            'monto_actual': 720000.0,
          },
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(
            home: ReporteDetalladoView(embebido: true),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Sin doble cabecera cuando está embebido en AnalyticsScreen.
      expect(find.byType(GCabeceraSecundaria), findsNothing);
      expect(find.text('Reporte detallado'), findsNothing);

      // Egresos totales = 500k + 200k + 100k = 800k, cuadra con Liquidez = 1.2M.
      expect(find.text(formatCOP(800000)), findsOneWidget);
      expect(find.text(formatCOP(1200000)), findsOneWidget);
      expect(find.text('Suscripciones'), findsOneWidget);

      // Meta de ahorro lee `nombre` y `meta_monto` reales de SQLite.
      expect(find.text('Semestre u'), findsOneWidget);
      expect(find.text('${formatCOP(720000)} de ${formatCOP(2400000)}'), findsOneWidget);
      expect(find.text('30%'), findsOneWidget);
      expect(find.text('Sin meta'), findsNothing);
    });

    testWidgets('embebido: false (por defecto) muestra GCabeceraSecundaria', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(ingresos: 1000000, gastos: 300000);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(
            home: ReporteDetalladoView(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GCabeceraSecundaria), findsOneWidget);
      expect(find.text('Reporte detallado'), findsOneWidget);
    });

    testWidgets('AnalyticsScreen con perfil_reporte renderiza solo una cabecera secundaria', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(ingresos: 1500000, gastos: 500000);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            analyticsProfileProvider.overrideWith(_PerfilReporteNotifier.new),
            advancedAnalyticsProvider.overrideWith((ref, abono) async => const <String, dynamic>{}),
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(home: AnalyticsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(GCabeceraSecundaria), findsOneWidget);
      expect(find.text('Analíticas Pro'), findsOneWidget);
      expect(find.text('Reporte detallado'), findsNothing);
    });
  });

  group('SimuladorFinancieroScreen', () {
    testWidgets('con cero ingresos muestra "Sin datos de ingresos" (alerta) y Cuota nueva en rojo',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(ingresos: 0, gastos: 500000, cuotas: 200000);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(
            home: SimuladorFinancieroScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Mover el primer slider (monto) para habilitar "Simular impacto"
      await tester.drag(find.byType(Slider).first, const Offset(120, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simular impacto'));
      await tester.pumpAndSettle();

      expect(find.text('Sin datos de ingresos'), findsOneWidget);
      expect(find.text('Viable'), findsNothing);

      final pildora = tester.widget<GPildora>(
        find.ancestor(of: find.text('Sin datos de ingresos'), matching: find.byType(GPildora)),
      );
      expect(pildora.tono, GTono.alerta);

      // En "Cuota nueva", el valor simulado (> 0) debe estar en rojo (negColor), nunca verde.
      final filaCuota = find.ancestor(
        of: find.text('Cuota nueva'),
        matching: find.byType(Row),
      );
      final textosCuota = tester.widgetList<Text>(
        find.descendant(of: filaCuota, matching: find.byType(Text)),
      ).toList();
      final textoSimuladoCuota = textosCuota.last;
      expect(textoSimuladoCuota.style?.color, AppTheme.negColor);
      expect(textoSimuladoCuota.style?.color, isNot(AppTheme.posColor));

      // En "Health score" 0/100 -> 0/100 (sin cambio), el valor simulado debe ser neutro, nunca verde.
      final filaScore = find.ancestor(
        of: find.text('Health score'),
        matching: find.byType(Row),
      );
      final textosScore = tester.widgetList<Text>(
        find.descendant(of: filaScore, matching: find.byType(Text)),
      ).toList();
      expect(textosScore.last.style?.color, AppTheme.textSecondary);
      expect(textosScore.last.style?.color, isNot(AppTheme.posColor));
    });

    testWidgets('con ingresos > 0 pero score 0 y liquidez negativa muestra Riesgoso (no Viable)',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(
        ingresos: 1000000,
        gastos: 1200000,
        cuotas: 1000000,
        deudaTarjetas: 5000000,
        pctEndeudamiento: 100.0,
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(
            home: SimuladorFinancieroScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(Slider).first, const Offset(100, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simular impacto'));
      await tester.pumpAndSettle();

      expect(find.text('Riesgoso'), findsOneWidget);
      expect(find.text('Viable'), findsNothing);
    });

    testWidgets('con BalanceMes e ingresos altos muestra Endeudamiento y Cuota nueva en rojo',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final data = _dashData(
        ingresos: 5000000,
        gastos: 1000000,
        cuotas: 0,
        ahorros: 1000000,
        balance: _balancePrueba(disponible: 2000000),
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(
            home: SimuladorFinancieroScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.drag(find.byType(Slider).first, const Offset(100, 0));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simular impacto'));
      await tester.pumpAndSettle();

      final filaEndeudamiento = find.ancestor(
        of: find.text('Endeudamiento'),
        matching: find.byType(Row),
      );
      final textosEndeudamiento = tester.widgetList<Text>(
        find.descendant(of: filaEndeudamiento, matching: find.byType(Text)),
      ).toList();
      expect(textosEndeudamiento.last.style?.color, AppTheme.negColor);

      final filaCuota = find.ancestor(
        of: find.text('Cuota nueva'),
        matching: find.byType(Row),
      );
      final textosCuota = tester.widgetList<Text>(
        find.descendant(of: filaCuota, matching: find.byType(Text)),
      ).toList();
      expect(textosCuota.last.style?.color, AppTheme.negColor);
    });
  });
}
