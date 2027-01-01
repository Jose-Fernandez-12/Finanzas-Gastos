import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/balance_mes.dart';
import 'package:gastos_e_ingresos/core/conciliacion_service.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/dao/reglas_comercio_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/theme.dart';
import 'package:gastos_e_ingresos/core/transaction_classifier.dart';
import 'package:gastos_e_ingresos/models/gasto_fijo.dart';
import 'package:gastos_e_ingresos/models/ingreso.dart';
import 'package:gastos_e_ingresos/screens/cuentas/bandeja_aclarar_screen.dart';
import 'package:gastos_e_ingresos/screens/gastos_screen.dart';
import 'package:gastos_e_ingresos/screens/ingresos_screen.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/gasto_detectado_dialog.dart';
import 'package:gastos_e_ingresos/screens/notificaciones/reglas_comercio_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfiNoIsolate;

  final dbService = DatabaseService.instance;
  final conciliacion = ConciliacionService.instance;
  late Directory dir;

  setUpAll(() async {
    AppTheme.usarFuentes = false;
    await initializeDateFormatting('es', null);
  });

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('conciliacion_reglas_');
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

  Future<int> crearSinIdentificarGasto({
    required int cuentaId,
    required double monto,
    String fecha = '2027-01-10',
  }) async {
    final id = await dbService.insert('gastos_fijos', {
      'categoria_id': 7,
      'nombre': sinIdentificar,
      'monto': monto,
      'dia_pago': 10,
      'es_fijo': 0,
      'mes_referencia': fecha.substring(0, 7),
      'fecha_ultimo_pago': fecha,
      'notas': 'Corrección de saldo',
    });
    await dbService.insert('movimientos_cuenta', {
      'cuenta_id': cuentaId,
      'tipo': CuentasDao.gasto,
      'monto': monto,
      'descripcion': sinIdentificar,
      'fecha': '${fecha}T12:00:00',
      'origen': 'correccion',
      'ref_tabla': 'gastos_fijos',
      'ref_id': id,
    });
    return id;
  }

  Future<int> crearSinIdentificarIngreso({
    required int cuentaId,
    required double monto,
    String fecha = '2027-01-11',
  }) async {
    final id = await dbService.insert('ingresos', {
      'categoria_id': 4,
      'descripcion': sinIdentificar,
      'monto': monto,
      'es_fijo': 0,
      'fecha': fecha,
      'mes_referencia': fecha.substring(0, 7),
      'notas': 'Corrección de saldo',
    });
    await dbService.insert('movimientos_cuenta', {
      'cuenta_id': cuentaId,
      'tipo': CuentasDao.ingreso,
      'monto': monto,
      'descripcion': sinIdentificar,
      'fecha': '${fecha}T13:00:00',
      'origen': 'correccion',
      'ref_tabla': 'ingresos',
      'ref_id': id,
    });
    return id;
  }

  Widget wrapApp(Widget child) {
    return ProviderScope(
      child: MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(body: child),
      ),
    );
  }

  group('ConciliacionService · lógica pura y SQLite', () {
    test('esPosibleGmf detecta 0.4% dentro de ±15% o ±50 COP y respeta exenta_gmf', () {
      // 1,000,000 * 0.004 = 4,000; ±15% = [3400, 4600]
      expect(
        ConciliacionService.esPosibleGmf(monto: 4000, exentaGmf: false, salidasRecientes: 1000000),
        isTrue,
      );
      expect(
        ConciliacionService.esPosibleGmf(monto: 4550, exentaGmf: false, salidasRecientes: 1000000),
        isTrue,
      );
      expect(
        ConciliacionService.esPosibleGmf(monto: 3450, exentaGmf: false, salidasRecientes: 1000000),
        isTrue,
      );
      expect(
        ConciliacionService.esPosibleGmf(monto: 5000, exentaGmf: false, salidasRecientes: 1000000),
        isFalse,
      );
      // Exenta siempre falso
      expect(
        ConciliacionService.esPosibleGmf(monto: 4000, exentaGmf: true, salidasRecientes: 1000000),
        isFalse,
      );
      // Sin salidas recientes o monto <= 0
      expect(
        ConciliacionService.esPosibleGmf(monto: 4000, exentaGmf: false, salidasRecientes: 0),
        isFalse,
      );
      expect(
        ConciliacionService.esPosibleGmf(monto: 0, exentaGmf: false, salidasRecientes: 10000),
        isFalse,
      );
      // Margen mínimo ±50 COP para montos pequeños (10,000 * 0.004 = 40)
      expect(
        ConciliacionService.esPosibleGmf(monto: 85, exentaGmf: false, salidasRecientes: 10000),
        isTrue,
      );
      expect(
        ConciliacionService.esPosibleGmf(monto: 120, exentaGmf: false, salidasRecientes: 10000),
        isFalse,
      );
    });

    test('obtenerPendientes incluye Sin identificar y AJUSTE no inicial, detecta GMF y excluye micro-ajustes absorbidos', () async {
      final cuentaId = await CuentasDao.crearCuenta('Corriente Gravada', 2000000);
      await CuentasDao.actualizarExentaGmf(cuentaId, false);

      // Saldo inicial NO debe salir
      await CuentasDao.registrarMovimiento(
        cuentaId: cuentaId,
        tipo: CuentasDao.ajuste,
        monto: 100000,
        descripcion: 'Saldo inicial',
      );
      // Salida de 1M el mismo día
      await dbService.insert('movimientos_cuenta', {
        'cuenta_id': cuentaId,
        'tipo': CuentasDao.gasto,
        'monto': 1000000.0,
        'descripcion': 'Arriendo',
        'fecha': '2027-01-10T09:00:00',
        'origen': 'manual',
      });
      // Posible 4×1000 ($4,000)
      final gmfId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 4000, fecha: '2027-01-10');
      // Micro-ajuste $320
      final microId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 320, fecha: '2027-01-10');
      // Ingreso sin identificar
      final ingId = await crearSinIdentificarIngreso(cuentaId: cuentaId, monto: 50000, fecha: '2027-01-11');
      // Ajuste sin aclarar
      final ajId = await dbService.insert('movimientos_cuenta', {
        'cuenta_id': cuentaId,
        'tipo': CuentasDao.ajuste,
        'monto': -1500.0,
        'descripcion': 'Diferencia extracto',
        'fecha': '2027-01-12T10:00:00',
        'origen': 'manual',
      });
      // Ajuste ya absorbido NO debe salir
      await dbService.insert('movimientos_cuenta', {
        'cuenta_id': cuentaId,
        'tipo': CuentasDao.ajuste,
        'monto': -50.0,
        'descripcion': ConciliacionService.descAjusteMicro,
        'fecha': '2027-01-12T11:00:00',
        'origen': 'micro_ajuste',
      });

      final pendientes = await conciliacion.obtenerPendientes();
      expect(pendientes, hasLength(4));

      final itemGmf = pendientes.firstWhere((i) => i.id == gmfId && i.tipo == TipoPendienteAclarar.gasto);
      expect(itemGmf.posibleGmf, isTrue);
      expect(itemGmf.esMicroAjuste, isFalse);

      final itemMicro = pendientes.firstWhere((i) => i.id == microId && i.tipo == TipoPendienteAclarar.gasto);
      expect(itemMicro.esMicroAjuste, isTrue);
      expect(itemMicro.posibleGmf, isFalse);

      final itemIng = pendientes.firstWhere((i) => i.id == ingId && i.tipo == TipoPendienteAclarar.ingreso);
      expect(itemIng.posibleGmf, isFalse);

      final itemAj = pendientes.firstWhere((i) => i.id == ajId && i.tipo == TipoPendienteAclarar.ajuste);
      expect(itemAj.monto, -1500.0);
    });

    test('renombrarYCategorizar actualiza registro, movimiento y guarda regla aprendida; marcarComoGmf etiqueta sin crear regla', () async {
      final cuentaId = await CuentasDao.crearCuenta('Banco A', 500000);
      await CuentasDao.actualizarExentaGmf(cuentaId, false);
      await dbService.insert('movimientos_cuenta', {
        'cuenta_id': cuentaId,
        'tipo': CuentasDao.gasto,
        'monto': 500000.0,
        'descripcion': 'Pago grande',
        'fecha': '2027-01-10T08:00:00',
        'origen': 'manual',
      });
      final gId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 45000, fecha: '2027-01-10');
      final gmfId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 2000, fecha: '2027-01-10');

      final saldoAntes = await saldoCuenta(cuentaId);
      final pendientes = await conciliacion.obtenerPendientes();

      final itemGasto = pendientes.firstWhere((i) => i.id == gId);
      await conciliacion.renombrarYCategorizar(
        item: itemGasto,
        nuevoNombre: 'Restaurante El Corral',
        categoriaId: 2,
        guardarRegla: true,
      );

      final gastoDb = (await dbService.query('SELECT * FROM gastos_fijos WHERE id = ?', [gId])).single;
      expect(gastoDb['nombre'], 'Restaurante El Corral');
      expect(gastoDb['categoria_id'], 2);

      final movDb = (await dbService.query(
        "SELECT * FROM movimientos_cuenta WHERE ref_tabla = 'gastos_fijos' AND ref_id = ?",
        [gId],
      ))
          .single;
      expect(movDb['descripcion'], 'Restaurante El Corral');

      final regla = await ReglasComercioDao.instance.buscarParaTexto('compra restaurante el corral');
      expect(regla, isNotNull);
      expect(regla!['categoria_id'], 2);
      expect(regla['cuenta_id'], cuentaId);
      expect(regla['tipo'], 'gasto');

      final itemGmf = pendientes.firstWhere((i) => i.id == gmfId);
      expect(itemGmf.posibleGmf, isTrue);
      await conciliacion.marcarComoGmf(itemGmf);

      final gmfDb = (await dbService.query('SELECT * FROM gastos_fijos WHERE id = ?', [gmfId])).single;
      expect(gmfDb['nombre'], ConciliacionService.nombreGmf);
      // No se creó regla espuria para el impuesto
      expect(await ReglasComercioDao.instance.buscarParaTexto(ConciliacionService.nombreGmf), isNull);

      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.001));
      expect(await conciliacion.obtenerPendientes(), isEmpty);
    });

    test('renombrarYCategorizar sobre AJUSTE negativo lo convierte en gasto manteniendo saldo exacto', () async {
      final cuentaId = await CuentasDao.crearCuenta('Banco Aj', 300000);
      final ajId = await dbService.insert('movimientos_cuenta', {
        'cuenta_id': cuentaId,
        'tipo': CuentasDao.ajuste,
        'monto': -12000.0,
        'descripcion': 'Cargo desconocido',
        'fecha': '2027-01-12T10:00:00',
        'origen': 'manual',
      });
      final saldoAntes = await saldoCuenta(cuentaId);
      final item = (await conciliacion.obtenerPendientes()).single;
      expect(item.id, ajId);

      await conciliacion.renombrarYCategorizar(
        item: item,
        nuevoNombre: 'Comisión bancaria',
        categoriaId: 7,
        guardarRegla: true,
      );

      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.001));
      expect(await conciliacion.obtenerPendientes(), isEmpty);
      final mov = (await dbService.query('SELECT * FROM movimientos_cuenta WHERE id = ?', [ajId])).single;
      expect(mov['tipo'], CuentasDao.gasto);
      expect((mov['monto'] as num).toDouble(), 12000.0);
      expect(mov['ref_tabla'], 'gastos_fijos');
    });

    test('dividirRegistro reemplaza atómicamente con saldo exacto y rechaza sumas descuadradas', () async {
      final cuentaId = await CuentasDao.crearCuenta('Banco Split', 1000000);
      final gId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 150000, fecha: '2027-01-15');
      final saldoAntes = await saldoCuenta(cuentaId);
      final item = (await conciliacion.obtenerPendientes()).single;

      // Suma descuadrada (>= 0.5 COP) debe fallar sin tocar nada
      await expectLater(
        conciliacion.dividirRegistro(
          item: item,
          partes: const [
            ParteSplit(nombre: 'Mercado', monto: 100000, categoriaId: 2),
            ParteSplit(nombre: 'Farmacia', monto: 49999, categoriaId: 6),
          ],
        ),
        throwsArgumentError,
      );
      expect(await conciliacion.obtenerPendientes(), hasLength(1));
      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.001));

      // Menos de 2 partes también falla
      await expectLater(
        conciliacion.dividirRegistro(
          item: item,
          partes: const [ParteSplit(nombre: 'Único', monto: 150000, categoriaId: 2)],
        ),
        throwsArgumentError,
      );

      // División exacta (tolerancia < 0.5 COP) con 3 partes y reglas
      final nuevosIds = await conciliacion.dividirRegistro(
        item: item,
        partes: const [
          ParteSplit(nombre: 'Mercado', monto: 90000.3, categoriaId: 2),
          ParteSplit(nombre: 'Farmacia', monto: 39999.7, categoriaId: 6),
          ParteSplit(nombre: 'Café', monto: 20000, categoriaId: 2),
        ],
        guardarReglas: true,
      );
      expect(nuevosIds, hasLength(3));

      // Original desactivado y su movimiento reemplazado
      final orig = (await dbService.query('SELECT * FROM gastos_fijos WHERE id = ?', [gId])).single;
      expect(orig['activo'], 0);
      final origMovs = await dbService.query(
        "SELECT * FROM movimientos_cuenta WHERE ref_tabla = 'gastos_fijos' AND ref_id = ?",
        [gId],
      );
      expect(origMovs, isEmpty);

      // Hijos comparten cuenta_id, fecha y mes_referencia
      for (final id in nuevosIds) {
        final child = (await dbService.query('SELECT * FROM gastos_fijos WHERE id = ?', [id])).single;
        expect(child['activo'], 1);
        expect(child['mes_referencia'], '2027-01');
        expect(child['fecha_ultimo_pago'], '2027-01-15');
        final mov = (await dbService.query(
          "SELECT * FROM movimientos_cuenta WHERE ref_tabla = 'gastos_fijos' AND ref_id = ?",
          [id],
        ))
            .single;
        expect(mov['cuenta_id'], cuentaId);
        expect(mov['fecha'], '2027-01-15T12:00:00');
      }

      // Saldo idéntico al centavo
      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.001));
      expect(await conciliacion.obtenerPendientes(), isEmpty);
      expect(await ReglasComercioDao.instance.listar(), hasLength(3));
    });

    test('dividirRegistro también funciona para ingresos Sin identificar', () async {
      final cuentaId = await CuentasDao.crearCuenta('Banco Ing Split', 200000);
      final ingId = await crearSinIdentificarIngreso(cuentaId: cuentaId, monto: 80000, fecha: '2027-01-16');
      final saldoAntes = await saldoCuenta(cuentaId);
      final item = (await conciliacion.obtenerPendientes()).single;

      final nuevos = await conciliacion.dividirRegistro(
        item: item,
        partes: const [
          ParteSplit(nombre: 'Reembolso Ana', monto: 50000, categoriaId: 4),
          ParteSplit(nombre: 'Venta libro', monto: 30000, categoriaId: 2),
        ],
      );
      expect(nuevos, hasLength(2));
      expect(await dbService.query('SELECT * FROM ingresos WHERE id = ?', [ingId]), isEmpty);
      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.001));
      expect(await conciliacion.obtenerPendientes(), isEmpty);
    });

    test('absorberMicroAjuste preserva saldo exacto y saca el registro de totales de gastos/ingresos', () async {
      final cuentaId = await CuentasDao.crearCuenta('Banco Centavos', 100000);
      final gastoId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 350.5, fecha: '2027-01-10');
      final ingId = await crearSinIdentificarIngreso(cuentaId: cuentaId, monto: 120.25, fecha: '2027-01-10');
      final grandeId = await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 500, fecha: '2027-01-10');
      final saldoAntes = await saldoCuenta(cuentaId);

      final pendientes = await conciliacion.obtenerPendientes();
      final itemGrande = pendientes.firstWhere((i) => i.id == grandeId && i.tipo == TipoPendienteAclarar.gasto);
      await expectLater(conciliacion.absorberMicroAjuste(itemGrande), throwsArgumentError);

      await conciliacion.absorberMicroAjuste(
        pendientes.firstWhere((i) => i.id == gastoId && i.tipo == TipoPendienteAclarar.gasto),
      );
      await conciliacion.absorberMicroAjuste(
        pendientes.firstWhere((i) => i.id == ingId && i.tipo == TipoPendienteAclarar.ingreso),
      );

      // Saldo exacto al centavo
      expect(await saldoCuenta(cuentaId), closeTo(saldoAntes, 0.0001));

      // Gasto desactivado e ingreso eliminado: no contaminan reportes
      final gastosMes = (await LocalRepository.instance.getGastosFijos(mes: '2027-01'))['data'] as List;
      expect(gastosMes.where((g) => g['id'] == gastoId), isEmpty);
      final ingMes = (await LocalRepository.instance.getIngresos(mes: '2027-01'))['data'] as List;
      expect(ingMes.where((i) => i['id'] == ingId), isEmpty);

      // Solo queda el de $500 por aclarar
      final restantes = await conciliacion.obtenerPendientes();
      expect(restantes.map((e) => e.id).toList(), [grandeId]);

      // Movimientos convertidos a AJUSTE con descripción esperada
      final ajustes = await dbService.query(
        "SELECT * FROM movimientos_cuenta WHERE descripcion = ?",
        [ConciliacionService.descAjusteMicro],
      );
      expect(ajustes, hasLength(2));
    });
  });

  group('Widgets · ReglasComercioScreen, BandejaAclararScreen, GastoDetectadoDialog, Forms', () {
    Future<void> asentar(WidgetTester tester) async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    testWidgets('ReglasComercioScreen muestra estado vacío, lista y permite eliminar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrapApp(const ReglasComercioScreen()));
      await asentar(tester);
      expect(find.textContaining('Aún no hay reglas aprendidas'), findsOneWidget);

      await tester.runAsync(() async {
        final cuentaId = await CuentasDao.crearCuenta('Nequi Regla', 100000);
        await ReglasComercioDao.instance.upsertRegla(
          patron: 'Spotify',
          tipo: 'gasto',
          categoriaId: 5,
          cuentaId: cuentaId,
          esFijo: 1,
        );
      });

      await tester.tap(find.byTooltip('Actualizar'));
      await asentar(tester);

      expect(find.text('spotify'), findsOneWidget);
      expect(find.textContaining('Entretenimiento'), findsOneWidget);
      expect(find.textContaining('Nequi Regla'), findsOneWidget);

      await tester.tap(find.byTooltip('Eliminar regla'));
      await asentar(tester);
      await tester.tap(find.text('Eliminar'));
      await asentar(tester);

      expect(await tester.runAsync(() => ReglasComercioDao.instance.listar()), isEmpty);
      expect(find.textContaining('Aún no hay reglas aprendidas'), findsOneWidget);
    });

    testWidgets('BandejaAclararScreen muestra badges, etiqueta, divide con dispose seguro y vacía la bandeja', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      late int cuentaId;
      late double saldoAntes;
      await tester.runAsync(() async {
        cuentaId = await CuentasDao.crearCuenta('Banco UI', 1000000);
        await CuentasDao.actualizarExentaGmf(cuentaId, false);
        await dbService.insert('movimientos_cuenta', {
          'cuenta_id': cuentaId,
          'tipo': CuentasDao.gasto,
          'monto': 1000000.0,
          'descripcion': 'Compra grande',
          'fecha': '2027-01-10T09:00:00',
          'origen': 'manual',
        });
        await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 4000, fecha: '2027-01-10');
        await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 250, fecha: '2027-01-10');
        await crearSinIdentificarGasto(cuentaId: cuentaId, monto: 20000, fecha: '2027-01-10');
        saldoAntes = await saldoCuenta(cuentaId);
      });

      await tester.pumpWidget(wrapApp(const BandejaAclararScreen()));
      await asentar(tester);

      expect(find.text('Posible 4×1000'), findsOneWidget);
      expect(find.text('Micro-ajuste < \$500'), findsOneWidget);

      // Abrir Split en el gasto de $20,000, agregar y eliminar parte para verificar dispose seguro
      await tester.tap(find.text('Dividir (Split)').first);
      await asentar(tester);
      await tester.tap(find.text('Agregar parte'));
      await asentar(tester);
      // Quitar la primera parte (10000) deja [10000, ""] -> suma descuadrada (botón deshabilitado)
      await tester.tap(find.byTooltip('Quitar parte').first);
      await asentar(tester);
      expect(find.text('FALTA'), findsOneWidget);

      // Llenar conceptos de las 2 partes y cuadrar el monto faltante (10000 + 10000 = 20000)
      final camposTexto = find.byType(TextField);
      await tester.enterText(camposTexto.at(0), 'Parte A');
      await tester.enterText(camposTexto.at(2), 'Parte B');
      await tester.enterText(camposTexto.at(3), '10000');
      await asentar(tester);
      expect(find.text('Exacto'), findsOneWidget);

      final btnDividir = find.text('Dividir exactamente');
      await tester.ensureVisible(btnDividir);
      await tester.tap(btnDividir);
      await asentar(tester);

      // Absorber micro-ajuste (< $500)
      final btnAbsorber = find.text('Absorber centavos');
      await tester.ensureVisible(btnAbsorber);
      await tester.tap(btnAbsorber);
      await asentar(tester);

      // Marcar posible 4x1000
      final btnGmf = find.text('Marcar 4×1000 (GMF)');
      await tester.ensureVisible(btnGmf);
      await tester.tap(btnGmf);
      await asentar(tester);

      expect(find.text('No tienes movimientos pendientes por aclarar.'), findsOneWidget);
      expect(await tester.runAsync(() => saldoCuenta(cuentaId)), closeTo(saldoAntes, 0.001));
    });

    testWidgets('GastoDetectadoDialog auto-aplica regla aprendida y guarda/actualiza al confirmar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      late int cuenta1;
      late int cuenta2;
      await tester.runAsync(() async {
        cuenta1 = await CuentasDao.crearCuenta('Bancolombia Test', 500000);
        cuenta2 = await CuentasDao.crearCuenta('Nequi Test', 300000);
        await ReglasComercioDao.instance.upsertRegla(
          patron: 'Café Central',
          tipo: 'gasto',
          categoriaId: 6,
          cuentaId: cuenta2,
          esFijo: 0,
        );
      });

      final raw = <String, dynamic>{
        'package_name': 'co.com.bancolombia.personas.superapp',
        'app_label': 'Bancolombia',
        'titulo': 'Compra aprobada',
        'cuerpo': 'Compraste \$18.000 en CAFE CENTRAL',
        'comercio': 'CAFE CENTRAL',
        'monto': 18000.0,
        'tipo_tarjeta': 'debito',
        'timestamp': '2027-01-12 10:00:00',
      };
      final cls = ClassifiedTransaction(route: TransactionRoute.simpleExpense, rawData: raw);
      var doneCalled = false;

      await tester.pumpWidget(
        wrapApp(
          Builder(
            builder: (ctx) => ElevatedButton(
              onPressed: () => showModalBottomSheet(
                context: ctx,
                isScrollControlled: true,
                builder: (_) => GastoDetectadoDialog(
                  rawData: raw,
                  pendingIndex: -1,
                  classification: cls,
                  onDone: () => doneCalled = true,
                ),
              ),
              child: const Text('Abrir aviso'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir aviso'));
      await asentar(tester);

      expect(find.text('Regla aplicada'), findsOneWidget);
      expect(find.text('Salud'), findsOneWidget);
      expect(find.text('Nequi Test'), findsOneWidget);

      final btnGuardar = find.text('Guardar gasto');
      await tester.ensureVisible(btnGuardar);
      await tester.tap(btnGuardar);
      await asentar(tester);

      expect(doneCalled, isTrue);
      final res = await tester.runAsync(() async {
        final gasto = (await dbService.query('SELECT * FROM gastos_fijos ORDER BY id DESC LIMIT 1')).single;
        final mov = (await dbService.query(
          "SELECT * FROM movimientos_cuenta WHERE ref_tabla = 'gastos_fijos' AND ref_id = ?",
          [gasto['id']],
        ))
            .single;
        return (
          catId: gasto['categoria_id'],
          cuentaMov: mov['cuenta_id'],
          s1: await saldoCuenta(cuenta1),
          s2: await saldoCuenta(cuenta2),
        );
      });
      expect(res!.catId, 6);
      expect(res.cuentaMov, cuenta2);
      expect(res.s1, closeTo(500000, 0.01));
      expect(res.s2, closeTo(282000, 0.01));
    });

    testWidgets('FormGasto y FormIngreso auto-activan recordar regla al editar Sin identificar', (tester) async {
      tester.view.physicalSize = const Size(1080, 2800);
      addTearDown(tester.view.reset);

      final gastoSinId = GastoFijo(
        id: 99,
        categoriaId: 7,
        nombre: sinIdentificar,
        monto: 12000,
        diaPago: 5,
        esFijo: 0,
        mesReferencia: '2027-01',
        activo: 1,
      );
      await tester.runAsync(() => dbService.insert('gastos_fijos', {
            'id': 99,
            'categoria_id': 7,
            'nombre': sinIdentificar,
            'monto': 12000.0,
            'dia_pago': 5,
            'es_fijo': 0,
            'mes_referencia': '2027-01',
            'fecha_ultimo_pago': '2027-01-05',
          }));

      Future<void> abrirHoja(Widget child) async {
        await tester.pumpWidget(
          wrapApp(
            Builder(
              builder: (ctx) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: ctx,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => child,
                ),
                child: const Text('Abrir hoja'),
              ),
            ),
          ),
        );
        await tester.tap(find.text('Abrir hoja'));
        await asentar(tester);
      }

      await abrirHoja(FormGasto(gastoExistente: gastoSinId, onSave: (_) {}));

      final nombreField = find.widgetWithText(TextFormField, sinIdentificar);
      await tester.enterText(nombreField, 'Panadería Don Pan');
      final btnGasto = find.text('Guardar gasto');
      await tester.ensureVisible(btnGasto);
      await tester.tap(btnGasto);
      await asentar(tester);

      final reglaGasto = await tester.runAsync(
        () => ReglasComercioDao.instance.buscarParaTexto('panaderia don pan'),
      );
      expect(reglaGasto, isNotNull);
      expect(reglaGasto!['tipo'], 'gasto');

      await tester.runAsync(() => dbService.insert('ingresos', {
            'id': 88,
            'categoria_id': 4,
            'descripcion': sinIdentificar,
            'monto': 90000.0,
            'es_fijo': 0,
            'fecha': '2027-01-08',
            'mes_referencia': '2027-01',
          }));
      final ingresoSinId = Ingreso(
        id: 88,
        categoriaId: 4,
        descripcion: sinIdentificar,
        monto: 90000,
        esFijo: 0,
        fecha: '2027-01-08',
        mesReferencia: '2027-01',
      );

      await abrirHoja(FormIngreso(ingreso: ingresoSinId, onSave: (_) {}));

      final descField = find.widgetWithText(TextFormField, sinIdentificar);
      await tester.enterText(descField, 'Freelance Diseño');
      final btnIngreso = find.text('Guardar ingreso');
      await tester.ensureVisible(btnIngreso);
      await tester.tap(btnIngreso);
      await asentar(tester);

      final reglaIngreso = await tester.runAsync(
        () => ReglasComercioDao.instance.buscarParaTexto('freelance diseno'),
      );
      expect(reglaIngreso, isNotNull);
      expect(reglaIngreso!['tipo'], 'ingreso');
    });
  });
}
