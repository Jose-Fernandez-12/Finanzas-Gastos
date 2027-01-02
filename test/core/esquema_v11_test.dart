import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/cuentas_dao.dart';
import 'package:gastos_e_ingresos/core/dao/gastos_dao.dart';
import 'package:gastos_e_ingresos/core/dao/ingresos_dao.dart';
import 'package:gastos_e_ingresos/core/dao/suscripciones_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/core/reglas_mes.dart';
import 'package:gastos_e_ingresos/models/gasto_fijo.dart';
import 'package:gastos_e_ingresos/models/ingreso.dart';
import 'package:gastos_e_ingresos/models/suscripcion.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbService = DatabaseService.instance;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('esquema_v11_');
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

  group('Esquema v11', () {
    test('instalación fresca crea versión 11 y todas las columnas nuevas', () async {
      final db = await dbService.database;
      expect(DatabaseService.schemaVersion, greaterThanOrEqualTo(11));
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, DatabaseService.schemaVersion);

      expect(await columnasDe(db, 'ingresos'), contains('extraordinario'));
      expect(await columnasDe(db, 'suscripciones'), containsAll(['fecha_fin_promo', 'monto_futuro']));
      expect(await columnasDe(db, 'gastos_fijos'), containsAll(['monto_estimado', 'monto_min', 'monto_max']));
    });

    Future<void> crearBdEnVersion(int version) async {
      final dbPath = p.join(dir.path, DatabaseService.dbFileName);
      final raw = await openDatabase(dbPath, version: version);
      try {
        await raw.execute('''
          CREATE TABLE categorias_ingreso (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL, icono TEXT NOT NULL, color TEXT NOT NULL,
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.insert('categorias_ingreso', {
          'id': 1, 'nombre': 'Salario', 'icono': 'payments', 'color': '#4CAF50',
        });
        await raw.execute('''
          CREATE TABLE categorias_gasto (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL, icono TEXT NOT NULL, color TEXT NOT NULL,
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.insert('categorias_gasto', {
          'id': 1, 'nombre': 'Servicios', 'icono': 'home', 'color': '#F44336',
        });
        await raw.insert('categorias_gasto', {
          'id': 7, 'nombre': 'Otros', 'icono': 'more_horiz', 'color': '#757575',
        });
        await raw.execute('''
          CREATE TABLE ingresos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            categoria_id INTEGER NOT NULL DEFAULT 1,
            descripcion TEXT, monto REAL NOT NULL, es_fijo INTEGER DEFAULT 0,
            fecha TEXT NOT NULL DEFAULT '', mes_referencia TEXT NOT NULL DEFAULT '',
            notas TEXT, creado_en TEXT DEFAULT (datetime('now')),
            actualizado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.insert('ingresos', {
          'categoria_id': 1, 'descripcion': 'Salario previo',
          'monto': 3000000.0, 'es_fijo': 1,
          'fecha': '2026-12-01', 'mes_referencia': '2026-12',
        });
        await raw.execute('''
          CREATE TABLE suscripciones (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL, monto REAL NOT NULL, dia_cobro INTEGER NOT NULL DEFAULT 1,
            frecuencia TEXT NOT NULL DEFAULT 'Mensual', recordatorio_dias INTEGER NOT NULL DEFAULT 1,
            color TEXT NOT NULL DEFAULT '#4F46E5', notas TEXT, activa INTEGER NOT NULL DEFAULT 1,
            fecha_ultimo_cobro TEXT, tarjeta_id INTEGER,
            creado_en TEXT DEFAULT (datetime('now')), actualizado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.insert('suscripciones', {
          'nombre': 'Spotify', 'monto': 9900.0, 'dia_cobro': 10,
        });
        await raw.execute('''
          CREATE TABLE gastos_fijos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            categoria_id INTEGER NOT NULL DEFAULT 1, sobre_id INTEGER,
            nombre TEXT NOT NULL, monto REAL NOT NULL, dia_pago INTEGER NOT NULL DEFAULT 1,
            es_fijo INTEGER DEFAULT 1, mes_referencia TEXT NOT NULL DEFAULT '',
            notas TEXT, activo INTEGER NOT NULL DEFAULT 1, fecha_ultimo_pago TEXT,
            extraordinario INTEGER, tipo_frecuencia TEXT DEFAULT 'Mensual',
            recordatorio_dias INTEGER DEFAULT 1,
            creado_en TEXT DEFAULT (datetime('now')), actualizado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.insert('gastos_fijos', {
          'categoria_id': 1, 'nombre': 'Luz', 'monto': 120000.0,
          'dia_pago': 15, 'es_fijo': 1, 'mes_referencia': '2026-12',
        });
        await raw.execute('''
          CREATE TABLE tarjetas_credito (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            banco TEXT NOT NULL, nombre_tarjeta TEXT NOT NULL,
            cupo_total REAL NOT NULL DEFAULT 0, cupo_disponible REAL NOT NULL DEFAULT 0,
            fecha_corte INTEGER NOT NULL DEFAULT 1, fecha_pago INTEGER NOT NULL DEFAULT 15,
            manejo_cobrado TEXT, activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.execute('''
          CREATE TABLE compras_tarjeta (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tarjeta_id INTEGER NOT NULL, descripcion TEXT NOT NULL,
            monto_total REAL NOT NULL, num_cuotas INTEGER NOT NULL DEFAULT 1,
            cuota_actual INTEGER NOT NULL DEFAULT 1, saldo_capital REAL NOT NULL DEFAULT 0,
            fecha_compra TEXT NOT NULL, categoria_id INTEGER, actualizado_en TEXT
          )
        ''');
        await raw.execute('''
          CREATE TABLE cuentas_cobrar (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre_deudor TEXT NOT NULL, monto_total REAL NOT NULL,
            saldo_pendiente REAL NOT NULL, fecha_primer_vencimiento TEXT,
            estado TEXT NOT NULL DEFAULT 'AL_DIA', actualizado_en TEXT
          )
        ''');
        if (version >= 10) {
          await raw.execute('''
            CREATE TABLE pagos_cuenta_cobrar (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              cuenta_id INTEGER NOT NULL, monto_pagado REAL NOT NULL,
              fecha_pago TEXT NOT NULL, notas TEXT,
              creado_en TEXT DEFAULT (datetime('now'))
            )
          ''');
        }
        await raw.execute('PRAGMA user_version = $version');
      } finally {
        await raw.close();
      }
    }

    for (final vOrigen in [9, 10]) {
      test('migración v$vOrigen -> v11 agrega columnas sin perder datos previos', () async {
        await crearBdEnVersion(vOrigen);

        final db = await dbService.database;
        expect((await db.rawQuery('PRAGMA user_version')).first.values.first, DatabaseService.schemaVersion);

        expect(await columnasDe(db, 'ingresos'), contains('extraordinario'));
        expect(await columnasDe(db, 'suscripciones'), containsAll(['fecha_fin_promo', 'monto_futuro']));
        expect(await columnasDe(db, 'gastos_fijos'), containsAll(['monto_estimado', 'monto_min', 'monto_max']));

        final ingresos = await db.query('ingresos');
        expect(ingresos, hasLength(1));
        expect(ingresos.first['descripcion'], 'Salario previo');
        expect(ingresos.first['extraordinario'], isNull);

        final subs = await db.query('suscripciones');
        expect(subs, hasLength(1));
        expect(subs.first['nombre'], 'Spotify');
        expect(subs.first['fecha_fin_promo'], isNull);
        expect(subs.first['monto_futuro'], isNull);

        final gastos = await db.query('gastos_fijos');
        expect(gastos, hasLength(1));
        expect(gastos.first['nombre'], 'Luz');
        expect(gastos.first['monto_estimado'], 0);
        expect(gastos.first['monto_min'], isNull);
        expect(gastos.first['monto_max'], isNull);
      });
    }
  });

  group('esIngresoExtraordinario', () {
    test('respeta marca manual sobre la regla automática', () {
      expect(
        esIngresoExtraordinario(marca: 1, esFijo: true, monto: 100, totalMes: 10000, cantidadMes: 1),
        isTrue,
      );
      expect(
        esIngresoExtraordinario(marca: 0, esFijo: false, monto: 9000, totalMes: 10000, cantidadMes: 10),
        isFalse,
      );
    });

    test('detección automática requiere >=5 registros, no fijo y >=25% del total', () {
      // Menos de 5 registros
      expect(
        esIngresoExtraordinario(marca: null, esFijo: false, monto: 5000, totalMes: 10000, cantidadMes: 4),
        isFalse,
      );
      // Es fijo
      expect(
        esIngresoExtraordinario(marca: null, esFijo: true, monto: 5000, totalMes: 10000, cantidadMes: 6),
        isFalse,
      );
      // Exactamente 25% con >=5 registros
      expect(
        esIngresoExtraordinario(marca: null, esFijo: false, monto: 2500, totalMes: 10000, cantidadMes: 5),
        isTrue,
      );
      // Bajo 25%
      expect(
        esIngresoExtraordinario(marca: null, esFijo: false, monto: 2499, totalMes: 10000, cantidadMes: 5),
        isFalse,
      );
    });
  });

  group('Suscripcion promo y montoEnFecha', () {
    final s = Suscripcion(
      id: 1,
      nombre: 'Spotify',
      monto: 9900,
      diaCobro: 10,
      color: '#1DB954',
      fechaFinPromo: '2027-01-15',
      montoFuturo: 25900,
    );

    test('montoEnFecha cambia exactamente el día posterior a fechaFinPromo', () {
      expect(s.montoEnFecha(DateTime(2027, 1, 14)), 9900);
      expect(s.montoEnFecha(DateTime(2027, 1, 15)), 9900);
      expect(s.montoEnFecha(DateTime(2027, 1, 16)), 25900);
      expect(s.montoEnFecha(DateTime(2027, 2, 10)), 25900);
    });

    test('promoVencePronto detecta ventana [0, dias] inclusive', () {
      expect(s.promoVencePronto(DateTime(2026, 12, 30)), isFalse); // 16 días
      expect(s.promoVencePronto(DateTime(2026, 12, 31)), isTrue); // 15 días
      expect(s.promoVencePronto(DateTime(2027, 1, 1)), isTrue); // 14 días
      expect(s.promoVencePronto(DateTime(2027, 1, 15)), isTrue); // 0 días
      expect(s.promoVencePronto(DateTime(2027, 1, 16)), isFalse); // vencida
      expect(s.promoVencePronto(DateTime(2026, 12, 20), dias: 30), isTrue);
    });

    test('sin promo completa devuelve monto base y promoVencePronto false', () {
      final sinPromo = Suscripcion(
        id: 2,
        nombre: 'Netflix',
        monto: 39900,
        diaCobro: 5,
        color: '#E50914',
        fechaFinPromo: '2027-01-10',
      );
      expect(sinPromo.montoEnFecha(DateTime(2027, 2, 1)), 39900);
      expect(sinPromo.promoVencePronto(DateTime(2027, 1, 1)), isFalse);
    });
  });

  group('Persistencia v11 y pagarGastoFijo con montoReal', () {
    test('Ingreso, Suscripcion y GastoFijo conservan campos v11 via repo y DAOs', () async {
      await dbService.database;
      final repo = LocalRepository.instance;

      final ingId = await repo.createIngreso({
        'categoria_id': 1,
        'descripcion': 'Prima',
        'monto': 1500000.0,
        'es_fijo': 0,
        'fecha': '2027-01-05',
        'mes_referencia': '2027-01',
        'extraordinario': 1,
      });
      final ing = (await IngresosDao.instance.getIngresos(mes: '2027-01')).firstWhere((i) => i.id == ingId);
      expect(ing.extraordinario, 1);

      await repo.updateIngreso(ingId, {
        'categoria_id': 1,
        'descripcion': 'Prima',
        'monto': 1500000.0,
        'es_fijo': 0,
        'fecha': '2027-01-05',
        'mes_referencia': '2027-01',
        'extraordinario': 0,
      });
      expect(
        (await IngresosDao.instance.getIngresos(mes: '2027-01')).firstWhere((i) => i.id == ingId).extraordinario,
        0,
      );

      // Update sin la clave extraordinario debe preservarla
      await repo.updateIngreso(ingId, {
        'categoria_id': 1,
        'descripcion': 'Prima ajustada',
        'monto': 1600000.0,
        'es_fijo': 0,
        'fecha': '2027-01-05',
        'mes_referencia': '2027-01',
      });
      final ingActualizado = (await IngresosDao.instance.getIngresos(mes: '2027-01')).firstWhere((i) => i.id == ingId);
      expect(ingActualizado.extraordinario, 0);

      await repo.createSuscripcion({
        'nombre': 'Spotify Duo',
        'monto': 9900.0,
        'dia_cobro': 10,
        'fecha_fin_promo': '2027-01-15',
        'monto_futuro': 25900.0,
      });
      final sub = (await SuscripcionesDao.instance.getSuscripciones()).first;
      expect(sub.fechaFinPromo, '2027-01-15');
      expect(sub.montoFuturo, 25900.0);

      final gasId = await repo.createGastoFijo({
        'categoria_id': 1,
        'nombre': 'Energía',
        'monto': 120000.0,
        'dia_pago': 15,
        'es_fijo': 1,
        'mes_referencia': '2027-01',
        'monto_estimado': 1,
        'monto_min': 95000.0,
        'monto_max': 150000.0,
      });
      final gas = (await GastosDao.instance.getGastosFijos(mes: '2027-01')).firstWhere((g) => g.id == gasId);
      expect(gas.esEstimado, isTrue);
      expect(gas.montoMin, 95000.0);
      expect(gas.montoMax, 150000.0);

      // Modelos roundtrip
      expect(Ingreso.fromMap(ingActualizado.toMap()).extraordinario, 0);
      expect(Suscripcion.fromMap(sub.toMap()).montoFuturo, 25900.0);
      expect(GastoFijo.fromMap(gas.toMap()).montoMax, 150000.0);
    });

    test('pagarGastoFijo con montoReal actualiza gasto y movimiento de cuenta', () async {
      final db = await dbService.database;
      final cuentaId = await db.insert('cuentas', {
        'nombre': 'Principal',
        'tipo': 'debito',
        'saldo_inicial': 500000.0,
        'color': '#111111',
      });
      final repo = LocalRepository.instance;
      final gastoId = await repo.createGastoFijo({
        'categoria_id': 1,
        'nombre': 'Agua',
        'monto': 80000.0,
        'dia_pago': 20,
        'es_fijo': 1,
        'mes_referencia': '2027-01',
        'monto_estimado': 1,
        'monto_min': 60000.0,
        'monto_max': 110000.0,
      });

      await repo.pagarGastoFijo(gastoId, cuentaId: cuentaId, montoReal: 93500.0);

      final fila = (await db.query('gastos_fijos', where: 'id = ?', whereArgs: [gastoId])).single;
      expect((fila['monto'] as num).toDouble(), 93500.0);
      expect(fila['fecha_ultimo_pago'], isNotNull);

      final saldo = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId)['saldo'] as num;
      expect(saldo.toDouble(), closeTo(406500.0, 0.01));

      // GastosDao.pagarGastoFijo también acepta cuentaId y montoReal sin deriva
      await GastosDao.instance.pagarGastoFijo(gastoId, cuentaId: cuentaId, montoReal: 91000.0);
      final filaDao = (await db.query('gastos_fijos', where: 'id = ?', whereArgs: [gastoId])).single;
      expect((filaDao['monto'] as num).toDouble(), 91000.0);
      final saldoDao = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == cuentaId)['saldo'] as num;
      expect(saldoDao.toDouble(), closeTo(409000.0, 0.01));

      await expectLater(
        repo.pagarGastoFijo(gastoId, cuentaId: cuentaId, montoReal: 0),
        throwsArgumentError,
      );
      await expectLater(
        GastosDao.instance.pagarGastoFijo(gastoId, cuentaId: cuentaId, montoReal: -10),
        throwsArgumentError,
      );
    });
  });
}
