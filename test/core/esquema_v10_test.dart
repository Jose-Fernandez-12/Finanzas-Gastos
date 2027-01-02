import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/dao/gastos_dao.dart';
import 'package:gastos_e_ingresos/core/dao/tarjetas_dao.dart';
import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/local_repository.dart';
import 'package:gastos_e_ingresos/models/tarjeta_credito.dart';

const _expectedIndexes = <String>[
  'idx_gastos_fijos_filtro',
  'idx_gastos_fijos_categoria',
  'idx_ingresos_mes_fecha',
  'idx_ingresos_categoria',
  'idx_compras_tarjeta_activas',
  'idx_cuotas_amortizacion_compra',
  'idx_cuotas_amortizacion_tarjeta_estado',
  'idx_movimientos_cuenta_cuenta_fecha',
  'idx_movimientos_cuenta_ref',
  'idx_aportes_ahorro_bolsillo_fecha',
  'idx_pagos_cuenta_cobrar_cuenta_fecha',
  'idx_presupuesto_sobres_mes',
  'idx_presupuesto_sobre_gastos_sobre',
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  final dbService = DatabaseService.instance;
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('esquema_v10_');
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

  group('Esquema v10 fresco', () {
    test('crea tabla pagos_cuenta_cobrar, triggers y los 13 índices', () async {
      final db = await dbService.database;

      final ver = await db.rawQuery('PRAGMA user_version');
      expect(ver.first.values.first, DatabaseService.schemaVersion);
      expect(DatabaseService.schemaVersion, greaterThanOrEqualTo(10));

      final cols = await db.rawQuery('PRAGMA table_info(pagos_cuenta_cobrar)');
      expect(
        cols.map((c) => c['name']).toList(),
        ['id', 'cuenta_id', 'monto_pagado', 'fecha_pago', 'notas', 'creado_en'],
      );

      final triggers = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'trigger' AND tbl_name = 'pagos_cuenta_cobrar'",
      );
      expect(
        triggers.map((t) => t['name']).toSet(),
        containsAll(['trg_actualizar_saldo_cuenta', 'trg_restaurar_saldo_cuenta']),
      );

      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
      );
      expect(
        indexes.map((i) => i['name']).toSet(),
        containsAll(_expectedIndexes),
      );

      expect(await dbService.categoriaGastoOtrosId(), 7);
    });

    test('categoriaGastoOtrosId resuelve categoría Otros personalizada y tiene respaldo', () async {
      final db = await dbService.database;
      await db.delete('categorias_gasto');
      expect(await dbService.categoriaGastoOtrosId(), 7);

      await db.insert('categorias_gasto', {
        'id': 20,
        'nombre': 'Comida',
        'icono': 'restaurant',
        'color': '#FF9800',
        'activa': 1,
      });
      expect(await dbService.categoriaGastoOtrosId(), 20);

      await db.insert('categorias_gasto', {
        'id': 25,
        'nombre': 'Otros gastos',
        'icono': 'more_horiz',
        'color': '#757575',
        'activa': 1,
      });
      expect(await dbService.categoriaGastoOtrosId(), 25);
    });
  });

  group('Triggers de pagos_cuenta_cobrar', () {
    Future<int> crearCuentaCobrar({
      required double monto,
      required String fechaVencimiento,
      String estado = 'AL_DIA',
    }) async {
      return dbService.insert('cuentas_cobrar', {
        'nombre_deudor': 'Carlos Pérez',
        'monto_total': monto,
        'saldo_pendiente': monto,
        'modalidad': 'CUOTAS',
        'num_cuotas': 2,
        'fecha_primer_vencimiento': fechaVencimiento,
        'estado': estado,
      });
    }

    test('abono parcial, total y sobrepago actualizan saldo_pendiente y estado', () async {
      final id = await crearCuentaCobrar(monto: 200000, fechaVencimiento: '2099-12-31');

      await LocalRepository.instance.registrarPago(id, {
        'monto_pagado': 80000.0,
        'fecha_pago': '2026-04-10',
        'notas': 'Primer abono',
      });
      var cuenta = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [id]))!;
      expect((cuenta['saldo_pendiente'] as num).toDouble(), closeTo(120000.0, 0.001));
      expect(cuenta['estado'], 'AL_DIA');

      await LocalRepository.instance.registrarPago(id, {
        'monto_pagado': 120000.0,
        'fecha_pago': '2026-04-15',
        'notas': 'Pago final',
      });
      cuenta = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [id]))!;
      expect((cuenta['saldo_pendiente'] as num).toDouble(), closeTo(0.0, 0.001));
      expect(cuenta['estado'], 'CANCELADO');

      // Sobrepago no deja saldo negativo
      final idSobre = await crearCuentaCobrar(monto: 100000, fechaVencimiento: '2099-12-31');
      await LocalRepository.instance.registrarPago(idSobre, {
        'monto_pagado': 150000.0,
        'fecha_pago': '2026-04-15',
        'notas': 'Sobrepago',
      });
      final cuentaSobre = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [idSobre]))!;
      expect((cuentaSobre['saldo_pendiente'] as num).toDouble(), 0.0);
      expect(cuentaSobre['estado'], 'CANCELADO');
    });

    test('eliminar pago restaura saldo (tope monto_total) y revierte CANCELADO a AL_DIA o MORA', () async {
      // Cuenta vigente -> al borrar pago vuelve a AL_DIA
      final idVigente = await crearCuentaCobrar(monto: 100000, fechaVencimiento: '2099-12-31');
      final pagoVigenteId = await dbService.insert('pagos_cuenta_cobrar', {
        'cuenta_id': idVigente,
        'monto_pagado': 150000.0, // sobrepago para verificar tope MIN(monto_total, ...)
        'fecha_pago': '2026-04-15',
      });
      var cuenta = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [idVigente]))!;
      expect(cuenta['estado'], 'CANCELADO');
      expect((cuenta['saldo_pendiente'] as num).toDouble(), 0.0);

      await dbService.delete('pagos_cuenta_cobrar', where: 'id = ?', whereArgs: [pagoVigenteId]);
      cuenta = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [idVigente]))!;
      expect((cuenta['saldo_pendiente'] as num).toDouble(), closeTo(100000.0, 0.001));
      expect(cuenta['estado'], 'AL_DIA');

      // Cuenta vencida -> al borrar pago vuelve a MORA
      final idVencida = await crearCuentaCobrar(
        monto: 50000,
        fechaVencimiento: '2020-01-15',
        estado: 'MORA',
      );
      final pagoVencidoId = await dbService.insert('pagos_cuenta_cobrar', {
        'cuenta_id': idVencida,
        'monto_pagado': 50000.0,
        'fecha_pago': '2026-04-15',
      });
      var vencida = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [idVencida]))!;
      expect(vencida['estado'], 'CANCELADO');

      await dbService.delete('pagos_cuenta_cobrar', where: 'id = ?', whereArgs: [pagoVencidoId]);
      vencida = (await dbService.getOne('SELECT * FROM cuentas_cobrar WHERE id = ?', [idVencida]))!;
      expect((vencida['saldo_pendiente'] as num).toDouble(), closeTo(50000.0, 0.001));
      expect(vencida['estado'], 'MORA');
    });

    test('borrar la cuenta por cobrar elimina en cascada sus pagos', () async {
      final id = await crearCuentaCobrar(monto: 50000, fechaVencimiento: '2099-12-31');
      await LocalRepository.instance.registrarPago(id, {
        'monto_pagado': 20000.0,
        'fecha_pago': '2026-04-10',
      });
      expect(
        (await dbService.query('SELECT * FROM pagos_cuenta_cobrar WHERE cuenta_id = ?', [id])).length,
        1,
      );
      await dbService.delete('cuentas_cobrar', where: 'id = ?', whereArgs: [id]);
      expect(
        await dbService.query('SELECT * FROM pagos_cuenta_cobrar WHERE cuenta_id = ?', [id]),
        isEmpty,
      );
    });
  });

  group('Migración v9 -> v10', () {
    test('repara categoria_id huérfanas (9) y permite que GastosDao.getGastosFijos las devuelva', () async {
      // Construir una BD simulando versión 9 (sin pagos_cuenta_cobrar, sin índices v10, con filas huérfanas)
      final ruta = p.join(dir.path, DatabaseService.dbFileName);
      final raw = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      try {
        await raw.execute('''
          CREATE TABLE categorias_gasto (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            icono TEXT NOT NULL,
            color TEXT NOT NULL,
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.execute('''
          INSERT INTO categorias_gasto (nombre, icono, color) VALUES
          ('Vivienda', 'home', '#F44336'),
          ('Alimentación', 'restaurant', '#FF9800'),
          ('Transporte', 'directions_car', '#03A9F4'),
          ('Educación', 'school', '#9C27B0'),
          ('Entretenimiento', 'sports_esports', '#E91E63'),
          ('Salud', 'favorite', '#00BCD4'),
          ('Otros', 'more_horiz', '#757575')
        ''');
        await raw.execute('''
          CREATE TABLE gastos_fijos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            categoria_id INTEGER NOT NULL DEFAULT 1,
            sobre_id INTEGER,
            nombre TEXT NOT NULL,
            monto REAL NOT NULL,
            dia_pago INTEGER NOT NULL DEFAULT 1,
            es_fijo INTEGER DEFAULT 1,
            mes_referencia TEXT NOT NULL DEFAULT '',
            notas TEXT,
            activo INTEGER NOT NULL DEFAULT 1,
            fecha_ultimo_pago TEXT,
            tipo_frecuencia TEXT DEFAULT 'Mensual',
            recordatorio_dias INTEGER DEFAULT 1,
            extraordinario INTEGER,
            creado_en TEXT DEFAULT (datetime('now')),
            actualizado_en TEXT DEFAULT (datetime('now'))
          )
        ''');
        await raw.execute('''
          CREATE TABLE ingresos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            categoria_id INTEGER NOT NULL DEFAULT 1,
            descripcion TEXT,
            monto REAL NOT NULL,
            es_fijo INTEGER DEFAULT 0,
            fecha TEXT NOT NULL DEFAULT '',
            mes_referencia TEXT NOT NULL DEFAULT ''
          )
        ''');
        await raw.execute('''
          CREATE TABLE tarjetas_credito (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            banco TEXT NOT NULL,
            nombre_tarjeta TEXT NOT NULL,
            cupo_total REAL NOT NULL DEFAULT 0,
            cupo_disponible REAL NOT NULL DEFAULT 0,
            fecha_corte INTEGER NOT NULL DEFAULT 1,
            fecha_pago INTEGER NOT NULL DEFAULT 15,
            cuota_manejo REAL NOT NULL DEFAULT 0,
            manejo_cobrado TEXT,
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.execute('''
          CREATE TABLE compras_tarjeta (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            tarjeta_id INTEGER NOT NULL,
            descripcion TEXT NOT NULL,
            monto_total REAL NOT NULL,
            num_cuotas INTEGER NOT NULL DEFAULT 1,
            cuota_actual INTEGER DEFAULT 1,
            saldo_capital REAL DEFAULT 0,
            fecha_compra TEXT NOT NULL,
            categoria_id INTEGER,
            actualizado_en TEXT
          )
        ''');
        await raw.execute('''
          CREATE TABLE cuotas_amortizacion (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            compra_id INTEGER NOT NULL,
            tarjeta_id INTEGER NOT NULL,
            numero_cuota INTEGER NOT NULL,
            fecha_vencimiento TEXT NOT NULL,
            estado TEXT NOT NULL DEFAULT 'PENDIENTE'
          )
        ''');
        await raw.execute('''
          CREATE TABLE cuentas (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await raw.execute('''
          CREATE TABLE movimientos_cuenta (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            cuenta_id INTEGER NOT NULL,
            tipo TEXT NOT NULL,
            monto REAL NOT NULL,
            fecha TEXT NOT NULL,
            ref_tabla TEXT,
            ref_id INTEGER
          )
        ''');
        await raw.execute('''
          CREATE TABLE bolsillos_ahorro (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL
          )
        ''');
        await raw.execute('''
          CREATE TABLE aportes_ahorro (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            bolsillo_id INTEGER NOT NULL,
            monto REAL NOT NULL,
            fecha TEXT NOT NULL
          )
        ''');
        await raw.execute('''
          CREATE TABLE cuentas_cobrar (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre_deudor TEXT NOT NULL,
            monto_total REAL NOT NULL,
            saldo_pendiente REAL NOT NULL,
            fecha_primer_vencimiento TEXT,
            estado TEXT NOT NULL DEFAULT 'AL_DIA',
            actualizado_en TEXT
          )
        ''');
        await raw.execute('''
          CREATE TABLE presupuesto_sobres (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre_sobre TEXT NOT NULL,
            mes_referencia TEXT NOT NULL
          )
        ''');
        await raw.execute('''
          CREATE TABLE presupuesto_sobre_gastos (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            sobre_id INTEGER NOT NULL,
            monto REAL NOT NULL
          )
        ''');

        await raw.insert('gastos_fijos', {
          'categoria_id': 9,
          'nombre': 'Cuota Manejo Huérfana',
          'monto': 32000.0,
          'dia_pago': 10,
          'es_fijo': 1,
          'mes_referencia': '2026-04',
          'activo': 1,
        });
        await raw.insert('gastos_fijos', {
          'categoria_id': 2,
          'nombre': 'Mercado válido',
          'monto': 150000.0,
          'dia_pago': 5,
          'es_fijo': 1,
          'mes_referencia': '2026-04',
          'activo': 1,
        });
        final tarjetaId = await raw.insert('tarjetas_credito', {
          'banco': 'Bancolombia',
          'nombre_tarjeta': 'Visa',
          'cupo_total': 2000000.0,
          'cupo_disponible': 1900000.0,
          'fecha_corte': 15,
          'fecha_pago': 25,
        });
        await raw.insert('compras_tarjeta', {
          'tarjeta_id': tarjetaId,
          'descripcion': 'Cuota Manejo 2026-03',
          'monto_total': 30000.0,
          'fecha_compra': '2026-03-14',
          'categoria_id': 9,
        });
        await raw.insert('compras_tarjeta', {
          'tarjeta_id': tarjetaId,
          'descripcion': 'Compra válida',
          'monto_total': 50000.0,
          'fecha_compra': '2026-03-15',
          'categoria_id': 3,
        });
        await raw.insert('compras_tarjeta', {
          'tarjeta_id': tarjetaId,
          'descripcion': 'Compra sin categoría',
          'monto_total': 20000.0,
          'fecha_compra': '2026-03-16',
          'categoria_id': null,
        });

        await raw.execute('PRAGMA user_version = 9');
      } finally {
        await raw.close();
      }

      // Al abrir con DatabaseService corre onUpgrade(9 -> 10)
      final db = await dbService.database;
      expect((await db.rawQuery('PRAGMA user_version')).first.values.first, DatabaseService.schemaVersion);

      // GastosDao.getGastosFijos hace INNER JOIN con categorias_gasto: ahora retorna la fila reparada
      final gastos = await GastosDao.instance.getGastosFijos(mes: '2026-04');
      expect(gastos.map((g) => g.nombre), containsAll(['Cuota Manejo Huérfana', 'Mercado válido']));
      final reparado = gastos.firstWhere((g) => g.nombre == 'Cuota Manejo Huérfana');
      expect(reparado.categoriaId, 7);
      expect(reparado.categoriaNombre, 'Otros');
      final valido = gastos.firstWhere((g) => g.nombre == 'Mercado válido');
      expect(valido.categoriaId, 2);

      // compras_tarjeta reparó solo la huérfana (9 -> 7), preservó 3 y null
      final compras = await db.query('compras_tarjeta', orderBy: 'id ASC');
      expect(compras[0]['categoria_id'], 7);
      expect(compras[1]['categoria_id'], 3);
      expect(compras[2]['categoria_id'], isNull);

      // Tabla pagos_cuenta_cobrar e índices creados durante el upgrade
      final indexes = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' AND name LIKE 'idx_%'",
      );
      expect(indexes.map((i) => i['name']).toSet(), containsAll(_expectedIndexes));

      final ccId = await db.insert('cuentas_cobrar', {
        'nombre_deudor': 'Ana',
        'monto_total': 50000.0,
        'saldo_pendiente': 50000.0,
        'fecha_primer_vencimiento': '2099-12-31',
      });
      await LocalRepository.instance.registrarPago(ccId, {
        'monto_pagado': 50000.0,
        'fecha_pago': '2026-04-15',
      });
      final cc = (await db.query('cuentas_cobrar', where: 'id = ?', whereArgs: [ccId])).first;
      expect(cc['estado'], 'CANCELADO');
    });
  });

  group('Cuota de manejo usa categoria_id válido (no 9)', () {
    test('facturarCuotasManejo registra compra con categoria_id existente (Otros)', () async {
      await dbService.insert('tarjetas_credito', {
        'banco': 'Bancolombia',
        'nombre_tarjeta': 'Visa Gold',
        'cupo_total': 3000000.0,
        'cupo_disponible': 3000000.0,
        'fecha_corte': 15,
        'fecha_pago': 25,
        'cuota_manejo': 35000.0,
        'activa': 1,
      });

      await LocalRepository.instance.facturarCuotasManejo(hoy: DateTime(2026, 4, 15));

      final compras = await dbService.query('SELECT * FROM compras_tarjeta');
      expect(compras.length, 1);
      final catId = compras.first['categoria_id'] as int?;
      expect(catId, 7);
      final cat = await dbService.getOne('SELECT id FROM categorias_gasto WHERE id = ?', [catId]);
      expect(cat, isNotNull);
    });

    test('TarjetasDao.createTarjeta y updateTarjeta usan categoria_id válido para gastos_fijos', () async {
      await TarjetasDao.instance.createTarjeta(TarjetaCredito(
        id: 0,
        banco: 'Davivienda',
        nombreTarjeta: 'Mastercard',
        cupoTotal: 2000000,
        cupoDisponible: 2000000,
        fechaCorte: 10,
        fechaPago: 25,
        tasaInteresMensual: 0,
        cupoAvancesTotal: 0,
        cuotaManejo: 25000,
        color: '#1976D2',
        activa: 1,
      ));

      final gastosCreados = await GastosDao.instance.getGastosFijos(mes: 'all');
      expect(gastosCreados.any((g) => g.nombre == 'Cuota Manejo Mastercard' && g.categoriaId == 7), isTrue);

      // Update de tarjeta sin gasto previo también inserta categoria_id válido
      final tId = await dbService.insert('tarjetas_credito', {
        'banco': 'Nu',
        'nombre_tarjeta': 'Nu Morada',
        'cupo_total': 1000000.0,
        'cupo_disponible': 1000000.0,
        'fecha_corte': 5,
        'fecha_pago': 18,
        'cuota_manejo': 0.0,
        'activa': 1,
      });
      await TarjetasDao.instance.updateTarjeta(
        tId,
        TarjetaCredito(
          id: tId,
          banco: 'Nu',
          nombreTarjeta: 'Nu Morada',
          cupoTotal: 1000000,
          cupoDisponible: 1000000,
          fechaCorte: 5,
          fechaPago: 18,
          tasaInteresMensual: 0,
          cupoAvancesTotal: 0,
          cuotaManejo: 12000,
          color: '#6D28D9',
          activa: 1,
        ),
      );

      final gastosActualizados = await GastosDao.instance.getGastosFijos(mes: 'all');
      expect(gastosActualizados.any((g) => g.nombre == 'Cuota Manejo Nu Morada' && g.categoriaId == 7), isTrue);
    });
  });
}
