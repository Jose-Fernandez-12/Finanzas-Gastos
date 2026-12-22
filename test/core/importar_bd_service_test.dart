import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:gastos_e_ingresos/core/database_service.dart';
import 'package:gastos_e_ingresos/core/importar_bd_service.dart';

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;

  late Directory sandbox;
  late Directory docsDir;
  late Directory tempDir;
  late Directory fixturesDir;
  late ImportarBdService servicio;

  Future<String> crearBdMinimaValida(
    String nombreArchivo, {
    int userVersion = DatabaseService.schemaVersion,
    bool incluirCuentas = true,
    List<Map<String, Object?>> ingresos = const [],
    List<Map<String, Object?>> gastosFijos = const [],
    List<Map<String, Object?>> tarjetas = const [],
    List<Map<String, Object?>> compras = const [],
  }) async {
    final ruta = p.join(fixturesDir.path, nombreArchivo);
    final db = await databaseFactory.openDatabase(
      ruta,
      options: OpenDatabaseOptions(singleInstance: false),
    );
    try {
      await db.execute('''
        CREATE TABLE categorias_ingreso (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          nombre TEXT NOT NULL,
          icono TEXT NOT NULL,
          color TEXT NOT NULL,
          activa INTEGER NOT NULL DEFAULT 1
        )
      ''');
      await db.execute('''
        CREATE TABLE categorias_gasto (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          nombre TEXT NOT NULL,
          icono TEXT NOT NULL,
          color TEXT NOT NULL,
          activa INTEGER NOT NULL DEFAULT 1
        )
      ''');
      await db.execute('''
        CREATE TABLE tarjetas_credito (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          banco TEXT NOT NULL,
          nombre_tarjeta TEXT NOT NULL,
          cupo_total REAL NOT NULL DEFAULT 0,
          cupo_disponible REAL NOT NULL DEFAULT 0,
          fecha_corte INTEGER NOT NULL DEFAULT 1,
          fecha_pago INTEGER NOT NULL DEFAULT 15,
          activa INTEGER NOT NULL DEFAULT 1
        )
      ''');
      await db.execute('''
        CREATE TABLE compras_tarjeta (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          tarjeta_id INTEGER NOT NULL,
          descripcion TEXT NOT NULL,
          monto_total REAL NOT NULL,
          num_cuotas INTEGER NOT NULL DEFAULT 1,
          fecha_compra TEXT NOT NULL
        )
      ''');
      await db.execute('''
        CREATE TABLE gastos_fijos (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          categoria_id INTEGER NOT NULL DEFAULT 1,
          nombre TEXT NOT NULL,
          monto REAL NOT NULL,
          dia_pago INTEGER NOT NULL DEFAULT 1,
          activo INTEGER NOT NULL DEFAULT 1
        )
      ''');
      await db.execute('''
        CREATE TABLE ingresos (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          categoria_id INTEGER NOT NULL DEFAULT 1,
          descripcion TEXT,
          monto REAL NOT NULL,
          fecha TEXT NOT NULL DEFAULT ''
        )
      ''');

      if (incluirCuentas) {
        await db.execute('''
          CREATE TABLE cuentas (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            nombre TEXT NOT NULL,
            banco_clave TEXT,
            tipo TEXT DEFAULT 'debito',
            saldo_inicial REAL NOT NULL DEFAULT 0,
            color TEXT DEFAULT '#6D28D9',
            activa INTEGER NOT NULL DEFAULT 1
          )
        ''');
        await db.execute('''
          CREATE TABLE movimientos_cuenta (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            cuenta_id INTEGER NOT NULL,
            tipo TEXT NOT NULL,
            monto REAL NOT NULL,
            descripcion TEXT,
            fecha TEXT NOT NULL
          )
        ''');
        final cid = await db.insert('cuentas', {
          'nombre': 'Nequi Importado',
          'banco_clave': 'nequi',
          'tipo': 'billetera',
          'saldo_inicial': 500000,
        });
        await db.insert('movimientos_cuenta', {
          'cuenta_id': cid,
          'tipo': 'ingreso',
          'monto': 100000,
          'descripcion': 'Transferencia',
          'fecha': '2026-12-15',
        });
      }

      for (final row in ingresos) {
        await db.insert('ingresos', row);
      }
      for (final row in gastosFijos) {
        await db.insert('gastos_fijos', row);
      }
      for (final row in tarjetas) {
        await db.insert('tarjetas_credito', row);
      }
      for (final row in compras) {
        await db.insert('compras_tarjeta', row);
      }

      await db.execute('PRAGMA user_version = $userVersion');
    } finally {
      await db.close();
    }
    return ruta;
  }

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('finanzas_import_test_');
    docsDir = await Directory(p.join(sandbox.path, 'docs')).create();
    tempDir = await Directory(p.join(sandbox.path, 'tmp')).create();
    fixturesDir = await Directory(p.join(sandbox.path, 'fixtures')).create();

    await DatabaseService.instance.cerrar();
    DatabaseService.instance.documentsDirectoryProvider = () async => docsDir;

    servicio = ImportarBdService.conDependencias(
      DatabaseService.instance,
      tempDirProvider: () async => tempDir,
    );
  });

  tearDown(() async {
    await DatabaseService.instance.cerrar();
    DatabaseService.instance.documentsDirectoryProvider = null;
    if (await sandbox.exists()) {
      await sandbox.delete(recursive: true);
    }
  });

  group('ImportarBdService.validar', () {
    test('rechaza un archivo que no es SQLite (texto plano renombrado a .db)', () async {
      final falso = File(p.join(fixturesDir.path, 'no_es_sqlite.db'));
      await falso.writeAsString('Hola mundo, esto no es una base de datos SQLite.');

      final res = await servicio.validar(falso.path);

      expect(res.esValida, isFalse);
      expect(res.error, contains('no es una base de datos SQLite'));
    });

    test('rechaza un archivo SQLite sin las tablas requeridas de la app', () async {
      final ruta = p.join(fixturesDir.path, 'otra_app.db');
      final db = await databaseFactory.openDatabase(
        ruta,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await db.execute('CREATE TABLE notas (id INTEGER PRIMARY KEY, texto TEXT)');
      await db.execute('PRAGMA user_version = 1');
      await db.close();

      final res = await servicio.validar(ruta);

      expect(res.esValida, isFalse);
      expect(res.error, contains('faltan tablas requeridas'));
      expect(res.error, contains('ingresos'));
    });

    test('rechaza un archivo SQLite truncado que falla integrity_check', () async {
      final valida = await crearBdMinimaValida(
        'origen_para_truncar.db',
        ingresos: List.generate(
          40,
          (i) => {
            'descripcion': 'Ingreso #$i con texto largo para llenar varias páginas SQLite',
            'monto': 100000.0 + i,
            'fecha': '2026-12-10',
          },
        ),
      );
      final bytes = await File(valida).readAsBytes();
      expect(bytes.length, greaterThan(8192));

      // Conserva cabecera y primera página, pero trunca el resto de páginas B-tree
      final truncada = File(p.join(fixturesDir.path, 'truncada.db'));
      await truncada.writeAsBytes(bytes.sublist(0, bytes.length ~/ 2));

      final res = await servicio.validar(truncada.path);

      expect(res.esValida, isFalse);
      expect(res.error, isNotNull);
    });

    test('rechaza una base con user_version mayor al esquema actual', () async {
      final futura = await crearBdMinimaValida(
        'futura.db',
        userVersion: DatabaseService.schemaVersion + 2,
      );

      final res = await servicio.validar(futura);

      expect(res.esValida, isFalse);
      expect(res.error, contains('versión más nueva de la app'));
      expect(res.userVersion, DatabaseService.schemaVersion + 2);
    });

    test('acepta una base válida con versión actual y versión menor (migrable)', () async {
      final actual = await crearBdMinimaValida(
        'valida_v3.db',
        userVersion: DatabaseService.schemaVersion,
      );
      final antigua = await crearBdMinimaValida(
        'valida_v2.db',
        userVersion: 2,
        incluirCuentas: false,
      );

      final resActual = await servicio.validar(actual);
      expect(resActual.esValida, isTrue);
      expect(resActual.requiereMigracion, isFalse);
      expect(resActual.userVersion, DatabaseService.schemaVersion);

      final resAntigua = await servicio.validar(antigua);
      expect(resAntigua.esValida, isTrue);
      expect(resAntigua.requiereMigracion, isTrue);
      expect(resAntigua.userVersion, 2);
    });
  });

  group('ImportarBdService.resumen', () {
    test('calcula conteos por tabla y fecha del último ingreso', () async {
      final ruta = await crearBdMinimaValida(
        'con_datos.db',
        ingresos: [
          {'descripcion': 'Quincena 1', 'monto': 1500000.0, 'fecha': '2026-11-15'},
          {'descripcion': 'Quincena 2', 'monto': 1500000.0, 'fecha': '2026-12-18'},
        ],
        gastosFijos: [
          {'nombre': 'Arriendo', 'monto': 900000.0, 'dia_pago': 5},
        ],
        tarjetas: [
          {'banco': 'Nu', 'nombre_tarjeta': 'Nu Morada', 'cupo_total': 5000000.0},
        ],
        compras: [
          {
            'tarjeta_id': 1,
            'descripcion': 'Mercado',
            'monto_total': 250000.0,
            'num_cuotas': 1,
            'fecha_compra': '2026-12-12',
          },
        ],
      );

      final r = await servicio.resumen(ruta);

      expect(r.ingresos, 2);
      expect(r.gastosFijos, 1);
      expect(r.tarjetas, 1);
      expect(r.comprasTarjeta, 1);
      expect(r.cuentas, 1);
      expect(r.movimientosCuenta, 1);
      expect(r.fechaUltimoIngreso, '2026-12-18');
    });

    test('devuelve null en cuentas/movimientos cuando la BD antigua no tiene esas tablas', () async {
      final ruta = await crearBdMinimaValida(
        'sin_cuentas.db',
        userVersion: 2,
        incluirCuentas: false,
      );

      final r = await servicio.resumen(ruta);

      expect(r.cuentas, isNull);
      expect(r.movimientosCuenta, isNull);
      expect(r.fechaUltimoIngreso, isNull);
    });
  });

  group('ImportarBdService.importar', () {
    test('crea respaldo automático, reemplaza los datos y migra bases de versión anterior', () async {
      // Inicializar la base actual con un dato identificable
      await DatabaseService.instance.insert('ingresos', {
        'categoria_id': 1,
        'descripcion': 'INGRESO_ACTUAL_ORIGINAL',
        'monto': 999000.0,
        'fecha': '2026-12-01',
        'mes_referencia': '2026-12',
      });

      // Crear archivo candidato de versión 2 (sin tabla cuentas) con otro dato
      final candidata = await crearBdMinimaValida(
        'importar_v2.db',
        userVersion: 2,
        incluirCuentas: false,
        ingresos: [
          {
            'descripcion': 'INGRESO_IMPORTADO_NUEVO',
            'monto': 2500000.0,
            'fecha': '2026-12-20',
          },
        ],
      );

      final resultado = await servicio.importar(candidata);

      expect(resultado.exito, isTrue);
      expect(resultado.migrada, isTrue);
      expect(resultado.rutaRespaldo, isNotNull);
      expect(await File(resultado.rutaRespaldo!).exists(), isTrue);

      // La base activa ahora tiene el ingreso importado y fue migrada a schemaVersion
      final filasNuevas = await DatabaseService.instance.query('SELECT descripcion FROM ingresos');
      expect(filasNuevas.map((e) => e['descripcion']), ['INGRESO_IMPORTADO_NUEVO']);

      final verRows = await DatabaseService.instance.query('PRAGMA user_version');
      expect(verRows.first.values.first, DatabaseService.schemaVersion);

      // La migración creó la tabla cuentas con sus cuentas por defecto
      final cuentas = await DatabaseService.instance.query('SELECT COUNT(*) AS c FROM cuentas');
      expect((cuentas.first['c'] as num).toInt(), greaterThan(0));

      // Y el respaldo automático conserva el ingreso original intacto
      final resumenRespaldo = await servicio.resumen(resultado.rutaRespaldo!);
      expect(resumenRespaldo.ingresos, 1);
      expect(resumenRespaldo.fechaUltimoIngreso, '2026-12-01');
    });

    test('conserva como máximo los 5 respaldos más recientes', () async {
      await DatabaseService.instance.database;
      final candidata = await crearBdMinimaValida(
        'repetible.db',
        ingresos: [
          {'descripcion': 'Test', 'monto': 1000.0, 'fecha': '2026-12-10'},
        ],
      );

      for (var i = 0; i < 7; i++) {
        final res = await servicio.importar(candidata);
        expect(res.exito, isTrue);
      }

      final respaldos = await servicio.listarRespaldos();
      expect(respaldos.length, ImportarBdService.maxRespaldos);
    });

    test('restaura automáticamente el respaldo si ocurre un fallo al abrir la BD copiada', () async {
      // Dato original que NO debe perderse bajo ninguna circunstancia
      await DatabaseService.instance.insert('ingresos', {
        'categoria_id': 1,
        'descripcion': 'DATO_ORIGINAL_PROTEGIDO',
        'monto': 1234567.0,
        'fecha': '2026-12-15',
        'mes_referencia': '2026-12',
      });

      final candidata = await crearBdMinimaValida(
        'valida_pero_falla_al_copiar.db',
        ingresos: [
          {'descripcion': 'NUNCA_DEBERIA_QUEDAR', 'monto': 1.0, 'fecha': '2026-12-20'},
        ],
      );

      // Simulamos corrupción en disco justo después de copiar y antes de reabrir
      final servicioConFallo = ImportarBdService.conDependencias(
        DatabaseService.instance,
        tempDirProvider: () async => tempDir,
        hookPostCopiaParaPruebas: (rutaDestino) async {
          await File(rutaDestino).writeAsString('CORRUPTED_BYTES_AFTER_COPY');
        },
      );

      final resultado = await servicioConFallo.importar(candidata);

      expect(resultado.exito, isFalse);
      expect(resultado.respaldoRestaurado, isTrue);
      expect(resultado.mensaje, contains('restauró automáticamente'));

      // Verificamos que la base activa sigue funcionando y conserva el dato original
      final filas = await DatabaseService.instance.query('SELECT descripcion, monto FROM ingresos');
      expect(filas.length, 1);
      expect(filas.first['descripcion'], 'DATO_ORIGINAL_PROTEGIDO');
      expect(filas.first['monto'], 1234567.0);
    });
  });
}
