import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/flujo_caja.dart';
import 'package:gastos_e_ingresos/core/formatters.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/resumen_mensual.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/models/capacidad_mes.dart';
import 'package:gastos_e_ingresos/providers/ahorros_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_cobrar_provider.dart';
import 'package:gastos_e_ingresos/providers/cuentas_provider.dart';
import 'package:gastos_e_ingresos/providers/dashboard_provider.dart';
import 'package:gastos_e_ingresos/providers/flujo_caja_provider.dart';
import 'package:gastos_e_ingresos/providers/gastos_provider.dart';
import 'package:gastos_e_ingresos/providers/ingresos_provider.dart';
import 'package:gastos_e_ingresos/providers/logros_provider.dart';
import 'package:gastos_e_ingresos/providers/suscripciones_provider.dart';
import 'package:gastos_e_ingresos/screens/flujo_caja_screen.dart';
import 'package:gastos_e_ingresos/screens/mas_screen.dart';
import 'package:gastos_e_ingresos/screens/simulador_financiero_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  setUpAll(() async {
    AppTheme.usarFuentes = false;
    await initializeDateFormatting('es', null);
  });

  group('Flujo de caja helpers puros', () {
    test('calcularGastoDiarioMovil promedia solo variables habituales en ventana de 30 días', () {
      final hoy = DateTime(2027, 1, 20);
      final res = calcularGastoDiarioMovil(
        [
          (fecha: DateTime(2027, 1, 11), monto: 100_000, esFijo: false, esCuotaTC: false, esExtraordinario: false),
          (fecha: DateTime(2027, 1, 20), monto: 200_000, esFijo: false, esCuotaTC: false, esExtraordinario: false),
          // Excluidos:
          (fecha: DateTime(2027, 1, 15), monto: 900_000, esFijo: true, esCuotaTC: false, esExtraordinario: false),
          (fecha: DateTime(2027, 1, 16), monto: 500_000, esFijo: false, esCuotaTC: true, esExtraordinario: false),
          (fecha: DateTime(2027, 1, 17), monto: 800_000, esFijo: false, esCuotaTC: false, esExtraordinario: true),
          // Fuera de la ventana de 30 días (antes del 2026-12-22):
          (fecha: DateTime(2026, 12, 1), monto: 400_000, esFijo: false, esCuotaTC: false, esExtraordinario: false),
        ],
        hoy: hoy,
      );
      // Span: 2027-01-11 .. 2027-01-20 = 10 días; total = 300.000 -> 30.000/día.
      expect(res, closeTo(30_000, 1e-6));
    });

    test('calcularGastoDiarioMovil limita divisor a 30 y devuelve 0 sin datos', () {
      final hoy = DateTime(2027, 1, 31);
      expect(calcularGastoDiarioMovil(const [], hoy: hoy), 0);

      final res = calcularGastoDiarioMovil(
        [
          (fecha: DateTime(2027, 1, 2), monto: 600_000, esFijo: false, esCuotaTC: false, esExtraordinario: false),
        ],
        hoy: hoy,
      );
      // Span exacto: 30 días (enero 2..enero 31).
      expect(res, closeTo(20_000, 1e-6));
    });

    test('EscenarioWhatIf genera evento negativo en día offset', () {
      final hoy = DateTime(2027, 1, 10);
      final e = const EscenarioWhatIf(monto: 250_000, diaOffset: 5, esAbonoTarjeta: true).aEvento(hoy);
      expect(e.fecha, DateTime(2027, 1, 15));
      expect(e.monto, -250_000);
      expect(e.tipo, TipoFlujo.cuota);
    });

    test('fechasPeriodicas soporta SEMANAL, QUINCENAL y MENSUAL', () {
      final base = DateTime(2027, 1, 5);
      final fin = DateTime(2027, 2, 10);
      expect(
        fechasPeriodicas(base, 'SEMANAL', base, DateTime(2027, 1, 20)),
        [DateTime(2027, 1, 5), DateTime(2027, 1, 12), DateTime(2027, 1, 19)],
      );
      expect(
        fechasPeriodicas(base, 'MENSUAL', base, fin),
        [DateTime(2027, 1, 5), DateTime(2027, 2, 5)],
      );
    });

    test('fechasAhorroMeta respeta frecuencia Quincenal y Mensual', () {
      final hoy = DateTime(2027, 1, 1);
      final hasta = DateTime(2027, 2, 28);
      expect(
        fechasAhorroMeta('Mensual', hoy, hasta),
        [DateTime(2027, 1, 31), DateTime(2027, 2, 28)],
      );
      expect(
        fechasAhorroMeta('Quincenal', hoy, hasta),
        [DateTime(2027, 1, 15), DateTime(2027, 1, 31), DateTime(2027, 2, 15), DateTime(2027, 2, 28)],
      );
    });
  });

  group('ResumenMensual y FlujoCajaProvider con SQLite', () {
    late Directory dir;
    final db = DatabaseService.instance;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('proyecciones_fase2_');
      await db.cerrar();
      db.documentsDirectoryProvider = () async => dir;
    });

    tearDown(() async {
      await db.cerrar();
      db.documentsDirectoryProvider = null;
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    test('capacidad usa ingresos_esperados solo en meses futuros sin ingresos reales', () async {
      await IngresosEsperadosDao.guardarNomina(1_500_000, [15, 30]);
      final mesHoy = mesActual();
      final mesFuturo = sumMonths(mesHoy, 2);

      // Mes actual sin ingresos reales: NO debe usar nómina base.
      final capHoy = await ResumenMensual.instance.capacidad(mesHoy);
      expect(capHoy['usando_nomina_base'], isFalse);
      expect(capHoy['ingresos_mes'], 0.0);
      expect(capHoy['sin_ingresos'], isTrue);
      expect(capHoy['nomina_base'], 3_000_000.0);

      // Mes futuro sin ingresos reales ni fijos: usa suma de ingresos_esperados.
      final capFuturo = await ResumenMensual.instance.capacidad(mesFuturo);
      expect(capFuturo['usando_nomina_base'], isTrue);
      expect(capFuturo['ingresos_mes'], 3_000_000.0);
      expect(capFuturo['sin_ingresos'], isFalse);
      final modelo = CapacidadMes.fromMap(capFuturo);
      expect(modelo.usandoNominaBase, isTrue);
      expect(modelo.nominaBase, 3_000_000.0);

      // Si el mes futuro ya tiene un salario fijo cubriéndolo, usa ingresos reales.
      await LocalRepository.instance.createIngreso({
        'categoria_id': 1,
        'descripcion': 'Salario fijo',
        'monto': 4_000_000.0,
        'es_fijo': 1,
        'fecha': '$mesHoy-15',
        'mes_referencia': mesHoy,
      });
      final capConFijo = await ResumenMensual.instance.capacidad(mesFuturo);
      expect(capConFijo['usando_nomina_base'], isFalse);
      expect(capConFijo['ingresos_mes'], 4_000_000.0);
    });

    test('flujoCajaProvider aplica promo futura, excluye ingreso extraordinario y expone cobros/ahorros', () async {
      final hoy = soloDia(DateTime.now());
      final hoyIso = hoy.toIso8601String().substring(0, 10);
      final finPromo = DateTime(hoy.year, hoy.month, hoy.day + 5).toIso8601String().substring(0, 10);
      final cobroFecha = DateTime(hoy.year, hoy.month, hoy.day + 10).toIso8601String().substring(0, 10);

      // Ingreso habitual vs ingreso extraordinario (este último NO debe influir en nominaSugerida).
      await db.insert('ingresos', {
        'categoria_id': 1,
        'descripcion': 'Quincena',
        'monto': 1_200_000.0,
        'es_fijo': 0,
        'extraordinario': 0,
        'fecha': hoyIso,
        'mes_referencia': mesActual(),
      });
      await db.insert('ingresos', {
        'categoria_id': 1,
        'descripcion': 'Prima extra',
        'monto': 900_000.0,
        'es_fijo': 0,
        'extraordinario': 1,
        'fecha': hoyIso,
        'mes_referencia': mesActual(),
      });

      // Suscripción semanal con fin de promo en 5 días (el siguiente cobro en +7 días ya debe usar monto_futuro).
      await db.insert('suscripciones', {
        'nombre': 'Spotify',
        'monto': 10_000.0,
        'dia_cobro': hoy.day,
        'frecuencia': 'Semanal',
        'color': '#1DB954',
        'activa': 1,
        'fecha_ultimo_cobro': hoyIso,
        'fecha_fin_promo': finPromo,
        'monto_futuro': 25_000.0,
      });

      // Cuenta por cobrar con valor_cuota == null (debe usar monto_total / num_cuotas = 200.000).
      await db.insert('cuentas_cobrar', {
        'nombre_deudor': 'Ana',
        'monto_total': 600_000.0,
        'saldo_pendiente': 600_000.0,
        'num_cuotas': 3,
        'valor_cuota': null,
        'fecha_primer_vencimiento': cobroFecha,
        'periodicidad': 'MENSUAL',
        'estado': 'AL_DIA',
      });

      // Meta de ahorro activa con cuota mensual.
      await db.insert('bolsillos_ahorro', {
        'nombre': 'Fondo',
        'meta_monto': 2_000_000.0,
        'monto_actual': 200_000.0,
        'cuota_monto': 300_000.0,
        'frecuencia_cuota': 'Mensual',
        'activo': 1,
      });

      final container = ProviderContainer();
      addTearDown(container.dispose);
      final datos = await container.read(flujoCajaProvider.future);

      expect(datos.nominaSugerida, 1_200_000.0);
      expect(datos.eventos.any((e) => e.nombre.contains('Spotify') && e.monto == -25_000.0), isTrue);
      expect(datos.eventosCobros, isNotEmpty);
      expect(datos.eventosCobros.first.monto, 200_000.0);
      expect(datos.eventosAhorros, isNotEmpty);
      expect(datos.eventosAhorros.first.monto, -300_000.0);
    });
  });

  group('Widgets Fase 2: MasScreen, Simulador y FlujoCajaScreen', () {
    testWidgets('MasScreen muestra Flujo de caja dentro de Planificación', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            cuentasProvider.overrideWith((_) async => const []),
            ingresosProvider.overrideWith((ref, mes) async => const []),
            gastosProvider.overrideWith((ref, mes) async => const []),
            cuentasCobrarProvider.overrideWith((_) async => const []),
            suscripcionesProvider.overrideWith((_) async => const []),
            ahorrosProvider.overrideWith((_) async => const []),
            logrosProvider.overrideWith((_) async => const []),
          ],
          child: const MaterialApp(home: MasScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Flujo de caja'), findsOneWidget);
      expect(find.text('Proyección de saldo a 60 días'), findsOneWidget);
    });

    testWidgets('SimuladorFinancieroScreen acepta monto exacto, toggle nómina base, interés total, liquidez y cupo',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final data = {
        'capacidad_crediticia': {
          'ingresos_mes': 0.0,
          'nomina_base': 3_000_000.0,
          'ingresos_extraordinarios': 0.0,
          'total_gastos_fijos': 1_000_000.0,
          'cuotas_tarjetas_mes': 0.0,
          'total_suscripciones': 0.0,
          'liquidez_disponible': -1_000_000.0,
          'porcentaje_endeudamiento': 0.0,
        },
        'balance': null,
        'totales': {
          'deuda_tarjetas': 0.0,
          'cuentas_cobrar': 0.0,
          'total_ahorros': 1_000_000.0,
        },
        'tarjetas': [
          {'nombre_tarjeta': 'Nu', 'banco': 'Nu', 'cupo_disponible': 2_000_000.0, 'activa': 1},
        ],
        'proximas_cuotas': const <Map<String, dynamic>>[],
        'cuentas_en_mora': const <Map<String, dynamic>>[],
        'ahorros': const <Map<String, dynamic>>[],
      };

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            dashboardProvider.overrideWith((_) async => {'ok': true, 'data': data}),
          ],
          child: const MaterialApp(home: SimuladorFinancieroScreen()),
        ),
      );
      await tester.pumpAndSettle();

      // Ingresar un monto exacto que no es múltiplo de $500k.
      await tester.enterText(find.byType(TextField).first, '1234567');
      await tester.pumpAndSettle();
      expect(find.text(formatCOP(1234567)), findsOneWidget);

      // Activar toggle de nómina base.
      await tester.tap(find.text('Simular con nómina base'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Simular impacto'));
      await tester.pumpAndSettle();

      expect(find.text('Sin datos de ingresos'), findsNothing);
      expect(find.textContaining('Calculado usando tu nómina base'), findsOneWidget);
      expect(find.text('Interés total'), findsOneWidget);
      expect(find.text('Liquidez restante'), findsOneWidget);
      expect(find.text('Cabe en tu cupo disponible'), findsOneWidget);
    });

    testWidgets('FlujoCajaScreen muestra toggles de cobros/metas y controles ¿Qué pasa si...?', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.reset);

      final hoy = soloDia(DateTime.now());
      final datos = DatosFlujo(
        saldo: 1_000_000,
        hayCuentas: true,
        eventos: const [],
        nomina: const [],
        nominaSugerida: 0,
        gastoDiario: 20_000,
        eventosCobros: [
          EventoFlujo(fecha: DateTime(hoy.year, hoy.month, hoy.day + 10), nombre: 'Cobro Ana', monto: 200_000, tipo: TipoFlujo.cobro),
        ],
        eventosAhorros: [
          EventoFlujo(fecha: DateTime(hoy.year, hoy.month, hoy.day + 15), nombre: 'Ahorro Fondo', monto: -150_000, tipo: TipoFlujo.ahorro),
        ],
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            flujoCajaProvider.overrideWith((_) async => datos),
          ],
          child: const MaterialApp(home: FlujoCajaScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Incluir cobros esperados'), findsOneWidget);
      expect(find.text('Incluir metas de ahorro'), findsOneWidget);
      expect(find.text('¿QUÉ PASA SI...?'), findsOneWidget);

      await tester.tap(find.text('Incluir cobros esperados'));
      await tester.pumpAndSettle();
      expect(find.text('Cobro Ana'), findsOneWidget);

      await tester.enterText(find.byType(TextField).first, '150000');
      await tester.pumpAndSettle();
      expect(find.textContaining('Línea punteada: escenario con gasto puntual'), findsOneWidget);
      expect(find.textContaining('Saldo más bajo:'), findsOneWidget);
    });
  });
}
