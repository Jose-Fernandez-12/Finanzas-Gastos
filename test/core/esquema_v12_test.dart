import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/ahorros_dao.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_cobrar_dao.dart';
import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/dao/reglas_comercio_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/models/bolsillo_ahorro.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbService = DatabaseService.instance;
  final repo = LocalRepository.instance;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('esquema_v12_');
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = () async => dir;
  });

  tearDown(() async {
    await dbService.cerrar();
    dbService.documentsDirectoryProvider = null;
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  });

  Future<Set<String>> columnasDe(Database db, String tabla) async {
    final rows = await db.rawQuery('PRAGMA table_info($tabla)');
    return rows.map((r) => '${r['name']}').toSet();
  }

  Future<double> saldoCuenta(int cuentaId) async {
    final row = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId);
    return (row['saldo'] as num).toDouble();
  }

  group('Esquema v12', () {
    test('instalación fresca crea versión 12, reglas_comercio, cuenta_id e índice y exenta_gmf', () async {
      final db = await dbService.database;
      expect(DatabaseService.schemaVersion, 12);
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 12);

      expect(
        await columnasDe(db, 'reglas_comercio'),
        containsAll(['id', 'patron', 'tipo', 'categoria_id', 'cuenta_id', 'es_fijo', 'actualizado_en']),
      );
      expect(await columnasDe(db, 'bolsillos_ahorro'), contains('cuenta_id'));
      expect(await columnasDe(db, 'cuentas'), contains('exenta_gmf'));

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_bolsillos_ahorro_cuenta'",
      );
      expect(indexes, hasLength(1));

      final cuentas = await CuentasDao.cuentasConSaldo();
      expect(cuentas, isNotEmpty);
      expect(cuentas.every((c) => c['exenta_gmf'] == 1), isTrue);
    });

    test('migración v11 -> v12 preserva datos previos y aplica defaults seguros', () async {
      final dbPath = p.join(dir.path, DatabaseService.dbFileName);
      final raw = await openDatabase(dbPath, version: 11);
      try {
        await raw.execute('''
          CREATE TABLE bolsillos_ahorro (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            meta_monto REAL NOT NULL DEFAULT 0,
            monto_actual REAL NOT NULL DEFAULT 0,
            fecha_creacion TEXT NOT NULL DEFAULT (datetime('now')),
            fecha_meta TEXT,
            color TEXT NOT NULL DEFAULT '#4CAF50',
            notas TEXT,
            activo INTEGER NOT NULL DEFAULT 1,
            cuota_monto REAL DEFAULT 0,
            frecuencia_cuota TEXT DEFAULT 'Mensual',
            meses_meta INTEGER,
            actualizado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.insert('bolsillos_ahorro', {
          'nombre': 'Viaje',
          'meta_monto': 5000000.0,
          'monto_actual': 800000.0,
        });
        await raw.execute('''
          CREATE TABLE cuentas (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            banco_clave TEXT,
            tipo TEXT DEFAULT 'banco',
            saldo_inicial REAL NOT NULL DEFAULT 0,
            color TEXT DEFAULT '#6D28D9',
            activa INTEGER NOT NULL DEFAULT 1,
            creado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.insert('cuentas', {
          'nombre': 'Nu',
          'banco_clave': 'nu',
          'tipo': 'debito',
          'saldo_inicial': 1000000.0,
        });
        await raw.execute('PRAGMA user_version = 11');
      } finally {
        await raw.close();
      }

      final db = await dbService.database;
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, 12);

      expect(await columnasDe(db, 'reglas_comercio'), contains('patron'));
      expect(await columnasDe(db, 'bolsillos_ahorro'), contains('cuenta_id'));
      expect(await columnasDe(db, 'cuentas'), contains('exenta_gmf'));

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name = 'idx_bolsillos_ahorro_cuenta'",
      );
      expect(indexes, hasLength(1));

      final bolsillo = (await db.query('bolsillos_ahorro')).single;
      expect(bolsillo['nombre'], 'Viaje');
      expect((bolsillo['monto_actual'] as num).toDouble(), 800000.0);
      expect(bolsillo['cuenta_id'], isNull);

      final cuenta = (await db.query('cuentas')).single;
      expect(cuenta['nombre'], 'Nu');
      expect(cuenta['exenta_gmf'], 1);
    });
  });

  group('ReglasComercioDao', () {
    test('normalizarPatron, upsertRegla (preserva id), buscarParaTexto, listar y eliminar', () async {
      await dbService.database;
      final dao = ReglasComercioDao.instance;

      expect(
        ReglasComercioDao.normalizarPatron('  Éxito   SUPERMÉRCADO  Ñuñoa  '),
        'exito supermercado nunoa',
      );

      final idExito = await dao.upsertRegla(
        patron: '  Éxito ',
        tipo: 'gasto',
        categoriaId: 2,
        cuentaId: 1,
        esFijo: 0,
      );
      final idExitoUpdate = await dao.upsertRegla(
        patron: 'EXITO',
        tipo: 'gasto',
        categoriaId: 5,
        cuentaId: 2,
        esFijo: 1,
      );
      expect(idExitoUpdate, idExito);

      final idExitoExpress = await dao.upsertRegla(
        patron: 'Éxito Express',
        tipo: 'gasto',
        categoriaId: 3,
      );
      await dao.upsertRegla(
        patron: 'exito',
        tipo: 'gasto',
        categoriaId: 5,
        cuentaId: 2,
        esFijo: 1,
      );
      await dao.upsertRegla(
        patron: 'Nómina ACME',
        tipo: 'ingreso',
        categoriaId: 1,
      );

      final lista = await dao.listar();
      expect(lista, hasLength(3));

      // Exacta gana incluso frente a otras reglas.
      final exacta = await dao.buscarParaTexto('  éxito  ', tipo: 'GASTO');
      expect(exacta?['id'], idExito);
      expect(exacta?['categoria_id'], 5);
      expect(exacta?['cuenta_id'], 2);
      expect(exacta?['es_fijo'], 1);

      // Coincidencia parcial elige el patrón más largo.
      final larga = await dao.buscarParaTexto('Compra en EXITO   Express Chapinero', tipo: 'gasto');
      expect(larga?['id'], idExitoExpress);
      expect(larga?['categoria_id'], 3);

      // Filtro por tipo excluye otros tipos.
      expect(await dao.buscarParaTexto('Nómina ACME pago', tipo: 'gasto'), isNull);
      expect((await dao.buscarParaTexto('Nómina ACME pago', tipo: 'ingreso'))?['categoria_id'], 1);
      expect(await dao.buscarParaTexto('comercio desconocido'), isNull);

      expect(await dao.eliminar(idExitoExpress), 1);
      expect(await dao.listar(), hasLength(2));
      expect((await dao.buscarParaTexto('Compra en exito express chapinero'))?['id'], idExito);

      await expectLater(
        dao.upsertRegla(patron: '   ', tipo: 'gasto'),
        throwsArgumentError,
      );
    });
  });

  group('Cajitas virtuales vs bolsillos externos y AhorrosDao', () {
    test('BolsilloAhorro serializa cuentaId nullable y repo lo persiste/preserva/limpia', () async {
      await dbService.database;
      final nu = await CuentasDao.crearCuenta('Nu Ahorros', 1000000);

      await repo.createAhorro({
        'nombre': 'Cajita Impuestos',
        'meta_monto': 2000000.0,
        'cuenta_id': nu,
      });
      var b = (await AhorrosDao.instance.getAhorros()).single;
      expect(b.cuentaId, nu);
      expect(BolsilloAhorro.fromMap(b.toMap()).cuentaId, nu);

      // Sin la clave cuenta_id se conserva la vinculación.
      await repo.updateAhorro(b.id, {
        'nombre': 'Cajita Impuestos 2027',
        'meta_monto': 2500000.0,
      });
      b = (await AhorrosDao.instance.getAhorros()).single;
      expect(b.cuentaId, nu);

      // Con cuenta_id: null se desvincula.
      await repo.updateAhorro(b.id, {
        'nombre': 'Cajita Impuestos 2027',
        'meta_monto': 2500000.0,
        'cuenta_id': null,
      });
      b = (await AhorrosDao.instance.getAhorros()).single;
      expect(b.cuentaId, isNull);
      expect(BolsilloAhorro.fromMap(b.toMap()).cuentaId, isNull);
    });

    test('cajita vinculada omite movimientos_cuenta al depositar y retirar', () async {
      final db = await dbService.database;
      final nu = await CuentasDao.crearCuenta('Nu Cajitas', 1000000);
      await repo.createAhorro({
        'nombre': 'Cajita Viaje',
        'meta_monto': 1000000.0,
        'cuenta_id': nu,
      });
      final bolsillo = (await AhorrosDao.instance.getAhorros()).single;

      // Aunque el caller mande cuenta_id en data, al estar vinculada NO toca movimientos_cuenta.
      await repo.createAporte(bolsillo.id, {
        'monto': 300000.0,
        'descripcion': 'Apartado 1',
        'fecha': '2027-01-05',
        'cuenta_id': nu,
      });
      await repo.createAporte(bolsillo.id, {
        'monto': -100000.0,
        'descripcion': 'Liberación parcial',
        'fecha': '2027-01-06',
        'cuenta_id': nu,
      });

      expect(await CuentasDao.movimientos(nu), isEmpty);
      expect(await saldoCuenta(nu), closeTo(1000000, 0.01));

      final actualizado = (await db.query('bolsillos_ahorro', where: 'id = ?', whereArgs: [bolsillo.id])).single;
      expect((actualizado['monto_actual'] as num).toDouble(), closeTo(200000, 0.01));
    });

    test('bolsillo externo crea TRANSFER_OUT al aportar, TRANSFER_IN al retirar y deleteAporte revierte ambos', () async {
      await dbService.database;
      final banco = await CuentasDao.crearCuenta('Bancolombia Test', 1000000);
      await repo.createAhorro({
        'nombre': 'CDT Externo',
        'meta_monto': 2000000.0,
      });
      final bolsillo = (await AhorrosDao.instance.getAhorros()).single;

      await repo.createAporte(bolsillo.id, {
        'monto': 400000.0,
        'descripcion': 'Aporte inicial',
        'fecha': '2027-01-05',
        'cuenta_id': banco,
      });
      expect(await saldoCuenta(banco), closeTo(600000, 0.01));

      await repo.createAporte(bolsillo.id, {
        'monto': -150000.0,
        'descripcion': 'Retiro parcial',
        'fecha': '2027-01-07',
        'cuenta_id': banco,
      });
      expect(await saldoCuenta(banco), closeTo(750000, 0.01));

      final hist = await AhorrosDao.instance.historialAportes(bolsillo.id);
      expect(hist, hasLength(2));
      expect((hist.first['monto'] as num).toDouble(), -150000.0); // más reciente primero

      final movs = await CuentasDao.movimientos(banco);
      expect(movs, hasLength(2));
      final movRetiro = movs.firstWhere((m) => m['tipo'] == CuentasDao.transferIn);
      expect((movRetiro['monto'] as num).toDouble(), closeTo(150000, 0.01));
      expect(movRetiro['ref_tabla'], 'aportes_ahorro');
      final movAporte = movs.firstWhere((m) => m['tipo'] == CuentasDao.transferOut);
      expect((movAporte['monto'] as num).toDouble(), closeTo(400000, 0.01));

      // Al borrar el retiro, el bolsillo sube a 400k y el banco baja a 600k.
      await AhorrosDao.instance.deleteAporte(hist.first['id'] as int);
      expect((await AhorrosDao.instance.getAhorros()).single.montoActual, closeTo(400000, 0.01));
      expect(await saldoCuenta(banco), closeTo(600000, 0.01));

      // Al borrar el aporte, el bolsillo vuelve a 0 y el banco vuelve a 1M.
      await AhorrosDao.instance.deleteAporte(hist.last['id'] as int);
      expect((await AhorrosDao.instance.getAhorros()).single.montoActual, closeTo(0, 0.01));
      expect(await saldoCuenta(banco), closeTo(1000000, 0.01));
      expect(await CuentasDao.movimientos(banco), isEmpty);
    });

    test('retirar más que monto_actual se rechaza sin modificar saldo ni movimientos', () async {
      await dbService.database;
      final banco = await CuentasDao.crearCuenta('Banco Guard', 500000);
      await repo.createAhorro({
        'nombre': 'Ahorro Corto',
        'meta_monto': 500000.0,
      });
      final bolsillo = (await AhorrosDao.instance.getAhorros()).single;
      await repo.createAporte(bolsillo.id, {
        'monto': 100000.0,
        'descripcion': 'Base',
        'fecha': '2027-01-05',
      });

      await expectLater(
        repo.createAporte(bolsillo.id, {
          'monto': -100001.0,
          'descripcion': 'Excesivo',
          'fecha': '2027-01-06',
          'cuenta_id': banco,
        }),
        throwsArgumentError,
      );

      expect((await AhorrosDao.instance.getAhorros()).single.montoActual, closeTo(100000, 0.01));
      expect(await AhorrosDao.instance.historialAportes(bolsillo.id), hasLength(1));
      expect(await CuentasDao.movimientos(banco), isEmpty);

      // Retiro exacto sí se permite.
      await repo.createAporte(bolsillo.id, {
        'monto': -100000.0,
        'descripcion': 'Retiro total',
        'fecha': '2027-01-06',
      });
      expect((await AhorrosDao.instance.getAhorros()).single.montoActual, closeTo(0, 0.01));
    });

    test('apartadoPorCuenta agrupa solo cajitas activas vinculadas', () async {
      await dbService.database;
      final c1 = await CuentasDao.crearCuenta('Cuenta 1', 1000000);
      final c2 = await CuentasDao.crearCuenta('Cuenta 2', 1000000);

      await repo.createAhorro({'nombre': 'C1-A', 'meta_monto': 500000.0, 'cuenta_id': c1});
      await repo.createAhorro({'nombre': 'C1-B', 'meta_monto': 500000.0, 'cuenta_id': c1});
      await repo.createAhorro({'nombre': 'C1-Inactiva', 'meta_monto': 500000.0, 'cuenta_id': c1});
      await repo.createAhorro({'nombre': 'C2-A', 'meta_monto': 500000.0, 'cuenta_id': c2});
      await repo.createAhorro({'nombre': 'Externa', 'meta_monto': 500000.0});

      final bolsillos = await AhorrosDao.instance.getAhorros();
      int idOf(String nombre) => bolsillos.firstWhere((b) => b.nombre == nombre).id;

      await repo.createAporte(idOf('C1-A'), {'monto': 100000.0, 'fecha': '2027-01-05'});
      await repo.createAporte(idOf('C1-B'), {'monto': 250000.0, 'fecha': '2027-01-05'});
      await repo.createAporte(idOf('C1-Inactiva'), {'monto': 999999.0, 'fecha': '2027-01-05'});
      await repo.createAporte(idOf('C2-A'), {'monto': 75000.0, 'fecha': '2027-01-05'});
      await repo.createAporte(idOf('Externa'), {'monto': 500000.0, 'fecha': '2027-01-05'});
      await AhorrosDao.instance.deleteAhorro(idOf('C1-Inactiva'));

      final apartado = await AhorrosDao.instance.apartadoPorCuenta();
      expect(apartado, hasLength(2));
      expect(apartado[c1], closeTo(350000, 0.01));
      expect(apartado[c2], closeTo(75000, 0.01));
    });
  });

  group('CuentasDao.actualizarExentaGmf y CuentasCobrarDao.getPagos/deletePago', () {
    test('actualizarExentaGmf persiste estado y cuentasConSaldo lo expone', () async {
      await dbService.database;
      final cuentaId = await CuentasDao.crearCuenta('Davivienda GMF', 500000);

      var row = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId);
      expect(row['exenta_gmf'], 1);

      await CuentasDao.actualizarExentaGmf(cuentaId, false);
      row = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId);
      expect(row['exenta_gmf'], 0);

      await CuentasDao.actualizarExentaGmf(cuentaId, true);
      row = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId);
      expect(row['exenta_gmf'], 1);
    });

    test('getPagos lista abonos y deletePago restaura saldo_pendiente, estado y movimiento de cuenta', () async {
      final db = await dbService.database;
      final banco = await CuentasDao.crearCuenta('Banco Cobros', 1000000);
      final ccId = await db.insert('cuentas_cobrar', {
        'nombre_deudor': 'Marta Díaz',
        'monto_total': 300000.0,
        'saldo_pendiente': 300000.0,
        'fecha_primer_vencimiento': '2099-12-31',
        'estado': 'AL_DIA',
      });

      await repo.registrarPago(ccId, {
        'monto_pagado': 100000.0,
        'fecha_pago': '2027-01-05',
        'notas': 'Cuota 1',
        'cuenta_id': banco,
      });
      await repo.registrarPago(ccId, {
        'monto_pagado': 200000.0,
        'fecha_pago': '2027-01-10',
        'notas': 'Pago final',
        'cuenta_id': banco,
      });

      expect(await saldoCuenta(banco), closeTo(1300000, 0.01));
      var cc = (await db.query('cuentas_cobrar', where: 'id = ?', whereArgs: [ccId])).single;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(0, 0.01));
      expect(cc['estado'], 'CANCELADO');

      final pagos = await CuentasCobrarDao.instance.getPagos(ccId);
      expect(pagos, hasLength(2));
      expect(pagos.first['notas'], 'Pago final');

      await CuentasCobrarDao.instance.deletePago(pagos.first['id'] as int);
      cc = (await db.query('cuentas_cobrar', where: 'id = ?', whereArgs: [ccId])).single;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(200000, 0.01));
      expect(cc['estado'], 'AL_DIA');
      expect(await saldoCuenta(banco), closeTo(1100000, 0.01));
      expect(await CuentasCobrarDao.instance.getPagos(ccId), hasLength(1));

      await CuentasCobrarDao.instance.deletePago(pagos.last['id'] as int);
      cc = (await db.query('cuentas_cobrar', where: 'id = ?', whereArgs: [ccId])).single;
      expect((cc['saldo_pendiente'] as num).toDouble(), closeTo(300000, 0.01));
      expect(await saldoCuenta(banco), closeTo(1000000, 0.01));
      expect(await CuentasDao.movimientos(banco), isEmpty);
    });
  });
}
