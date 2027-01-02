import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart';
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

class DatabaseService {
  static final DatabaseService instance = DatabaseService._init();

  static Future<Database>? _dbFuture;

  DatabaseService._init();

  /// Versión del esquema. Súbela y añade un bloque `if (oldVersion < N)` en
  /// [_onUpgrade] para cada cambio nuevo; así cada migración corre una sola vez.
  ///
  /// Historial:
  /// - 2: esquema base.
  /// - 3: columnas añadidas y cuentas con saldo, ahora como migración única.
  ///      Se eliminaron los arreglos que corrían en cada arranque (recalcular
  ///      cuotas RappiCard y borrar compras "nubank"/"pago minimo"): ya se
  ///      habían aplicado en todas las bases existentes y podían pisar datos.
  /// - 4: tabla `aportes_ahorro` + triggers (abonar a una meta fallaba: no existía).
  /// - 5: `suscripciones.tarjeta_id` (suscripción pagada con tarjeta de crédito).
  /// - 6: `presupuesto_sobres.categoria_id` (los gastos descuentan solos del sobre
  ///      de su categoría), `gastos_fijos.extraordinario` e `ingresos_esperados`
  ///      (nómina prevista para el flujo de caja).
  /// - 7: `compras_tarjeta.actualizado_en` (en instalaciones nuevas faltaba y
  ///      pagar una cuota fallaba).
  /// - 8: recalcula `tarjetas_credito.cupo_disponible` con lo que se debe de las
  ///      compras: editar el cupo o pagar intereses lo descuadraba.
  /// - 9: `tarjetas_credito.manejo_cobrado` ('yyyy-MM', último mes en que se cargó
  ///      la cuota de manejo).
  /// - 10: tabla `pagos_cuenta_cobrar` + triggers de saldo/estado, índices de
  ///       consulta y reparación de `categoria_id` huérfanas (p. ej. 9).
  /// - 11: `ingresos.extraordinario`, `suscripciones.fecha_fin_promo` y
  ///       `monto_futuro`, `gastos_fijos.monto_estimado`, `monto_min` y `monto_max`.
  /// - 12: tabla `reglas_comercio`, `bolsillos_ahorro.cuenta_id` (+ índice) y
  ///       `cuentas.exenta_gmf` (default 1).
  static const int schemaVersion = 12;
  static const int _schemaVersion = schemaVersion;
  static const String dbFileName = 'finanzas.db';

  /// Override opcional del directorio de documentos (usado en pruebas unitarias).
  @visibleForTesting
  Future<Directory> Function()? documentsDirectoryProvider;

  /// Directorio donde vive `finanzas.db` y la subcarpeta `respaldos/`.
  Future<Directory> getDocumentsDirectory() {
    final override = documentsDirectoryProvider;
    if (override != null) return override();
    return getApplicationDocumentsDirectory();
  }

  /// Ruta absoluta al archivo SQLite principal (`finanzas.db`).
  Future<String> getDatabasePath() async {
    final dir = await getDocumentsDirectory();
    return join(dir.path, dbFileName);
  }

  /// Una sola apertura aunque varias pantallas pidan la base a la vez
  /// (p. ej. el dashboard y la agenda de notificaciones al arrancar).
  Future<Database> get database {
    return _dbFuture ??= _initDB(dbFileName).catchError((Object e) {
      _dbFuture = null;
      throw e;
    });
  }

  Future<Database> _initDB(String filePath) async {
    final documentsDirectory = await getDocumentsDirectory();
    final path = join(documentsDirectory.path, filePath);

    return await openDatabase(
      path,
      version: _schemaVersion,
      onConfigure: (db) async {
        await db.execute("PRAGMA foreign_keys = ON;");
      },
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
  }
  Future<void> _onCreate(Database db, int version) async {
    await db.execute("PRAGMA foreign_keys = ON;");
    
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias_ingreso (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        icono TEXT NOT NULL,
        color TEXT NOT NULL,
        activa INTEGER NOT NULL DEFAULT 1
      )
    ''');
    
    await db.execute('''
      INSERT INTO categorias_ingreso (nombre, icono, color) VALUES 
      ('Salario', 'payments', '#4CAF50'),
      ('Negocio', 'storefront', '#2196F3'),
      ('Inversiones', 'trending_up', '#9C27B0'),
      ('Otros', 'more_horiz', '#757575')
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias_gasto (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre TEXT NOT NULL,
        icono TEXT NOT NULL,
        color TEXT NOT NULL,
        activa INTEGER NOT NULL DEFAULT 1
      )
    ''');
    
    await db.execute('''
      INSERT INTO categorias_gasto (nombre, icono, color) VALUES 
      ('Vivienda', 'home', '#F44336'),
      ('Alimentación', 'restaurant', '#FF9800'),
      ('Transporte', 'directions_car', '#03A9F4'),
      ('Educación', 'school', '#9C27B0'),
      ('Entretenimiento', 'sports_esports', '#E91E63'),
      ('Salud', 'favorite', '#00BCD4'),
      ('Otros', 'more_horiz', '#757575')
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS tarjetas_credito (
        id                    INTEGER PRIMARY KEY AUTOINCREMENT,
        banco                 TEXT NOT NULL,
        nombre_tarjeta        TEXT NOT NULL,
        cupo_total            REAL NOT NULL DEFAULT 0,
        cupo_disponible       REAL NOT NULL DEFAULT 0,
        fecha_corte           INTEGER NOT NULL DEFAULT 1,
        fecha_pago            INTEGER NOT NULL DEFAULT 15,
        tasa_interes_mensual  REAL NOT NULL DEFAULT 0,
        cupo_avances_total    REAL NOT NULL DEFAULT 0,
        cuota_manejo          REAL NOT NULL DEFAULT 0,
        color                 TEXT NOT NULL DEFAULT '#1976D2',
        notas                 TEXT,
        activa                INTEGER NOT NULL DEFAULT 1,
        creado_en             TEXT DEFAULT (datetime('now')),
        actualizado_en        TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS compras_tarjeta (
        id                    INTEGER PRIMARY KEY AUTOINCREMENT,
        tarjeta_id            INTEGER NOT NULL,
        descripcion           TEXT NOT NULL,
        monto_total           REAL NOT NULL,
        num_cuotas            INTEGER NOT NULL DEFAULT 1,
        fecha_compra          TEXT NOT NULL,
        tasa_interes_mensual  REAL DEFAULT 0,
        es_avance             INTEGER DEFAULT 0,
        creado_en             TEXT DEFAULT (datetime('now')),
        FOREIGN KEY(tarjeta_id) REFERENCES tarjetas_credito(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cuotas_amortizacion (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        compra_id        INTEGER NOT NULL,
        tarjeta_id       INTEGER NOT NULL,
        numero_cuota     INTEGER NOT NULL,
        fecha_vencimiento TEXT NOT NULL,
        saldo_inicial    REAL NOT NULL,
        valor_capital    REAL NOT NULL,
        valor_interes    REAL NOT NULL,
        valor_cuota      REAL NOT NULL,
        saldo_final      REAL NOT NULL,
        estado           TEXT NOT NULL DEFAULT 'pendiente',
        fecha_pago_real  TEXT,
        FOREIGN KEY(compra_id) REFERENCES compras_tarjeta(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS gastos_fijos (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        categoria_id     INTEGER NOT NULL DEFAULT 1,
        sobre_id         INTEGER,
        nombre           TEXT NOT NULL,
        monto            REAL NOT NULL,
        dia_pago         INTEGER NOT NULL DEFAULT 1,
        es_fijo          INTEGER DEFAULT 1,
        mes_referencia   TEXT NOT NULL DEFAULT '',
        notas            TEXT,
        activo           INTEGER NOT NULL DEFAULT 1,
        fecha_ultimo_pago TEXT,
        tipo_frecuencia  TEXT DEFAULT 'Mensual',
        recordatorio_dias INTEGER DEFAULT 1,
        creado_en        TEXT DEFAULT (datetime('now')),
        actualizado_en   TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingresos (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        categoria_id   INTEGER NOT NULL DEFAULT 1,
        descripcion    TEXT,
        monto          REAL NOT NULL,
        es_fijo        INTEGER DEFAULT 0,
        fecha          TEXT NOT NULL DEFAULT '',
        mes_referencia TEXT NOT NULL DEFAULT '',
        notas          TEXT,
        creado_en      TEXT DEFAULT (datetime('now')),
        actualizado_en TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS bolsillos_ahorro (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre           TEXT NOT NULL,
        meta_monto       REAL NOT NULL DEFAULT 0,
        monto_actual     REAL NOT NULL DEFAULT 0,
        fecha_creacion   TEXT NOT NULL DEFAULT (datetime('now')),
        fecha_meta       TEXT,
        color            TEXT NOT NULL DEFAULT '#4CAF50',
        notas            TEXT,
        activo           INTEGER NOT NULL DEFAULT 1,
        cuota_monto      REAL DEFAULT 0,
        frecuencia_cuota TEXT DEFAULT 'Mensual',
        meses_meta       INTEGER,
        actualizado_en   TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS cuentas_cobrar (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre_deudor TEXT NOT NULL,
        telefono     TEXT,
        monto_total  REAL NOT NULL,
        saldo_pendiente REAL NOT NULL,
        modalidad    TEXT,
        num_cuotas   INTEGER DEFAULT 1,
        valor_cuota  REAL,
        fecha_primer_vencimiento TEXT,
        periodicidad TEXT,
        estado       TEXT NOT NULL DEFAULT 'AL_DIA',
        notas        TEXT,
        creado_en    TEXT DEFAULT (datetime('now')),
        actualizado_en TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS suscripciones (
        id                  INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre              TEXT NOT NULL,
        monto               REAL NOT NULL,
        dia_cobro           INTEGER NOT NULL DEFAULT 1,
        frecuencia          TEXT NOT NULL DEFAULT 'Mensual',
        recordatorio_dias   INTEGER NOT NULL DEFAULT 1,
        color               TEXT NOT NULL DEFAULT '#4F46E5',
        notas               TEXT,
        activa              INTEGER NOT NULL DEFAULT 1,
        fecha_ultimo_cobro  TEXT,
        creado_en           TEXT DEFAULT (datetime('now')),
        actualizado_en      TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS notification_logs (
        id                  INTEGER PRIMARY KEY AUTOINCREMENT,
        package_name        TEXT NOT NULL,
        app_label           TEXT,
        titulo              TEXT,
        cuerpo              TEXT,
        monto_detectado     REAL,
        comercio_detectado  TEXT,
        tipo_tarjeta        TEXT,
        parseado            INTEGER DEFAULT 0,
        creado_en           TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS presupuesto_sobres (
        id              INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre_sobre    TEXT NOT NULL,
        monto_asignado  REAL NOT NULL DEFAULT 0,
        gastado         REAL NOT NULL DEFAULT 0,
        color           TEXT NOT NULL DEFAULT '#4F46E5',
        icono           TEXT NOT NULL DEFAULT 'account_balance_wallet',
        mes_referencia  TEXT NOT NULL,
        creado_en       TEXT DEFAULT (datetime('now')),
        actualizado_en  TEXT DEFAULT (datetime('now'))
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS presupuesto_sobre_gastos (
        id        INTEGER PRIMARY KEY AUTOINCREMENT,
        sobre_id  INTEGER NOT NULL,
        monto     REAL NOT NULL,
        concepto  TEXT,
        fecha     TEXT DEFAULT (datetime('now')),
        FOREIGN KEY(sobre_id) REFERENCES presupuesto_sobres(id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE IF NOT EXISTS logros_misiones (
        id               INTEGER PRIMARY KEY AUTOINCREMENT,
        clave            TEXT NOT NULL UNIQUE,
        titulo           TEXT NOT NULL,
        descripcion      TEXT NOT NULL,
        icono            TEXT NOT NULL DEFAULT 'emoji_events',
        categoria        TEXT NOT NULL DEFAULT 'general',
        meta_valor       REAL NOT NULL DEFAULT 0,
        progreso         REAL NOT NULL DEFAULT 0,
        completado       INTEGER NOT NULL DEFAULT 0,
        fecha_completado TEXT,
        creado_en        TEXT DEFAULT (datetime('now'))
      )
    ''');
  
    // Columnas y tablas añadidas después del esquema base.
    await _runSafeMigrations(db);
    await _ensureAhorrosSchema(db);
    await _addColumnIfMissing(db, 'suscripciones', 'tarjeta_id', 'INTEGER');
    await _ensureCuentasSchema(db);
    await _seedCuentasPorDefecto(db);
    await _migrarV6(db);
    await _addColumnIfMissing(db, 'compras_tarjeta', 'actualizado_en', 'TEXT');
    await _addColumnIfMissing(db, 'tarjetas_credito', 'manejo_cobrado', 'TEXT');
    await _ensureCuentasCobrarPagosSchema(db);
    await _ensureIndexesV10(db);
    await _migrarV11(db);
    await _migrarV12(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 3) {
      await _runSafeMigrations(db);
      await _ensureCuentasSchema(db);
      await _seedCuentasPorDefecto(db);
      await _normalizarCuentasV1(db);
    }
    if (oldVersion < 4) {
      await _ensureAhorrosSchema(db);
    }
    if (oldVersion < 5) {
      await _addColumnIfMissing(db, 'suscripciones', 'tarjeta_id', 'INTEGER');
    }
    if (oldVersion < 6) {
      await _migrarV6(db);
    }
    if (oldVersion < 7) {
      await _addColumnIfMissing(db, 'compras_tarjeta', 'actualizado_en', 'TEXT');
    }
    if (oldVersion < 8) {
      await db.execute('''
        UPDATE tarjetas_credito SET cupo_disponible = cupo_total - (
          SELECT COALESCE(SUM(c.saldo_capital), 0) FROM compras_tarjeta c
          WHERE c.tarjeta_id = tarjetas_credito.id AND c.cuota_actual <= c.num_cuotas)''');
    }
    if (oldVersion < 9) {
      await _addColumnIfMissing(db, 'tarjetas_credito', 'manejo_cobrado', 'TEXT');
      await db.execute('''
        UPDATE tarjetas_credito SET manejo_cobrado = (
          SELECT MAX(substr(c.descripcion, 14)) FROM compras_tarjeta c
          WHERE c.tarjeta_id = tarjetas_credito.id AND c.descripcion LIKE 'Cuota Manejo ____-__')''');
    }
    if (oldVersion < 10) {
      await _ensureCuentasCobrarPagosSchema(db);
      await _ensureIndexesV10(db);
      final otrosId = await categoriaGastoOtrosId(db);
      await db.rawUpdate(
        'UPDATE gastos_fijos SET categoria_id = ? '
        'WHERE categoria_id IS NULL '
        'OR categoria_id NOT IN (SELECT id FROM categorias_gasto)',
        [otrosId],
      );
      final comprasCols = await db.rawQuery('PRAGMA table_info(compras_tarjeta)');
      if (comprasCols.any((c) => c['name'] == 'categoria_id')) {
        await db.rawUpdate(
          'UPDATE compras_tarjeta SET categoria_id = ? '
          'WHERE categoria_id IS NOT NULL '
          'AND categoria_id NOT IN (SELECT id FROM categorias_gasto)',
          [otrosId],
        );
      }
    }
    if (oldVersion < 11) {
      await _migrarV11(db);
    }
    if (oldVersion < 12) {
      await _migrarV12(db);
    }
    // Próximas migraciones: if (oldVersion < 13) { ... }
  }

  /// Migración aditiva de v12: reglas aprendidas por comercio, cajitas
  /// vinculadas a una cuenta (`bolsillos_ahorro.cuenta_id`) y marca GMF 4x1000.
  Future<void> _migrarV12(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS reglas_comercio (
        id             INTEGER PRIMARY KEY AUTOINCREMENT,
        patron         TEXT NOT NULL UNIQUE,
        tipo           TEXT NOT NULL,
        categoria_id   INTEGER,
        cuenta_id      INTEGER,
        es_fijo        INTEGER,
        actualizado_en TEXT
      )
    ''');
    await _addColumnIfMissing(db, 'bolsillos_ahorro', 'cuenta_id', 'INTEGER');
    final bolsillosCols = await db.rawQuery('PRAGMA table_info(bolsillos_ahorro)');
    if (bolsillosCols.isNotEmpty) {
      await db.execute(
        'CREATE INDEX IF NOT EXISTS idx_bolsillos_ahorro_cuenta ON bolsillos_ahorro(cuenta_id)',
      );
    }
    await _addColumnIfMissing(db, 'cuentas', 'exenta_gmf', 'INTEGER DEFAULT 1');
  }

  /// Columnas aditivas/nullable de v11: ingresos extraordinarios, promociones
  /// en suscripciones y gastos estimados con rango opcional.
  Future<void> _migrarV11(Database db) async {
    await _addColumnIfMissing(db, 'ingresos', 'extraordinario', 'INTEGER');
    await _addColumnIfMissing(db, 'suscripciones', 'fecha_fin_promo', 'TEXT');
    await _addColumnIfMissing(db, 'suscripciones', 'monto_futuro', 'REAL');
    await _addColumnIfMissing(db, 'gastos_fijos', 'monto_estimado', 'INTEGER DEFAULT 0');
    await _addColumnIfMissing(db, 'gastos_fijos', 'monto_min', 'REAL');
    await _addColumnIfMissing(db, 'gastos_fijos', 'monto_max', 'REAL');
  }

  /// Devuelve el id de la categoría de gasto «Otros» (o la primera activa si no
  /// existe, con respaldo `7`). Evita hardcodear ids inexistentes como `9`.
  Future<int> categoriaGastoOtrosId([DatabaseExecutor? txn]) async {
    final exec = txn ?? await database;
    final rows = await exec.rawQuery(
      "SELECT id FROM categorias_gasto WHERE activa = 1 "
      "ORDER BY nombre LIKE 'Otro%' DESC, id ASC LIMIT 1",
    );
    if (rows.isNotEmpty && rows.first['id'] != null) {
      return (rows.first['id'] as num).toInt();
    }
    return 7;
  }

  /// Abonos a cuentas por cobrar. Los triggers mantienen `saldo_pendiente` y
  /// `estado` (`CANCELADO` / `AL_DIA` / `MORA`) sincronizados al insertar o borrar.
  Future<void> _ensureCuentasCobrarPagosSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS pagos_cuenta_cobrar (
        id           INTEGER PRIMARY KEY AUTOINCREMENT,
        cuenta_id    INTEGER NOT NULL,
        monto_pagado REAL NOT NULL,
        fecha_pago   TEXT NOT NULL,
        notas        TEXT,
        creado_en    TEXT DEFAULT (datetime('now')),
        FOREIGN KEY(cuenta_id) REFERENCES cuentas_cobrar(id) ON DELETE CASCADE
      )''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_actualizar_saldo_cuenta
      AFTER INSERT ON pagos_cuenta_cobrar
      BEGIN
        UPDATE cuentas_cobrar
        SET saldo_pendiente = MAX(0, saldo_pendiente - NEW.monto_pagado),
            estado = CASE
              WHEN saldo_pendiente - NEW.monto_pagado <= 0.005 THEN 'CANCELADO'
              ELSE estado
            END,
            actualizado_en = datetime('now')
        WHERE id = NEW.cuenta_id;
      END''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_restaurar_saldo_cuenta
      AFTER DELETE ON pagos_cuenta_cobrar
      BEGIN
        UPDATE cuentas_cobrar
        SET saldo_pendiente = MIN(monto_total, saldo_pendiente + OLD.monto_pagado),
            estado = CASE
              WHEN estado = 'CANCELADO'
                   AND MIN(monto_total, saldo_pendiente + OLD.monto_pagado) > 0.005
              THEN CASE
                WHEN fecha_primer_vencimiento IS NOT NULL
                     AND date(fecha_primer_vencimiento) < date('now')
                THEN 'MORA'
                ELSE 'AL_DIA'
              END
              ELSE estado
            END,
            actualizado_en = datetime('now')
        WHERE id = OLD.cuenta_id;
      END''');
  }

  /// Índices de consulta para filtros y joins frecuentes (v10).
  Future<void> _ensureIndexesV10(Database db) async {
    final tables = {
      for (final r in await db.rawQuery("SELECT name FROM sqlite_master WHERE type = 'table'"))
        r['name'] as String,
    };
    const indices = <(String, String, String)>[
      ('gastos_fijos', 'idx_gastos_fijos_filtro', 'activo, mes_referencia, es_fijo'),
      ('gastos_fijos', 'idx_gastos_fijos_categoria', 'categoria_id'),
      ('ingresos', 'idx_ingresos_mes_fecha', 'mes_referencia, fecha'),
      ('ingresos', 'idx_ingresos_categoria', 'categoria_id'),
      ('compras_tarjeta', 'idx_compras_tarjeta_activas', 'tarjeta_id, cuota_actual, num_cuotas'),
      ('cuotas_amortizacion', 'idx_cuotas_amortizacion_compra', 'compra_id, numero_cuota'),
      ('cuotas_amortizacion', 'idx_cuotas_amortizacion_tarjeta_estado', 'tarjeta_id, estado, fecha_vencimiento'),
      ('movimientos_cuenta', 'idx_movimientos_cuenta_cuenta_fecha', 'cuenta_id, fecha DESC'),
      ('movimientos_cuenta', 'idx_movimientos_cuenta_ref', 'ref_tabla, ref_id'),
      ('aportes_ahorro', 'idx_aportes_ahorro_bolsillo_fecha', 'bolsillo_id, fecha DESC'),
      ('pagos_cuenta_cobrar', 'idx_pagos_cuenta_cobrar_cuenta_fecha', 'cuenta_id, fecha_pago DESC'),
      ('presupuesto_sobres', 'idx_presupuesto_sobres_mes', 'mes_referencia'),
      ('presupuesto_sobre_gastos', 'idx_presupuesto_sobre_gastos_sobre', 'sobre_id'),
    ];
    for (final (tabla, nombre, columnas) in indices) {
      if (!tables.contains(tabla)) continue;
      await db.execute('CREATE INDEX IF NOT EXISTS $nombre ON $tabla($columnas)');
    }
  }

  Future<void> _migrarV6(Database db) async {
    await _addColumnIfMissing(db, 'presupuesto_sobres', 'categoria_id', 'INTEGER');
    // NULL = automático, 0 = no, 1 = sí (ver `esGastoExtraordinario`).
    await _addColumnIfMissing(db, 'gastos_fijos', 'extraordinario', 'INTEGER');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS ingresos_esperados (
        id        INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre    TEXT NOT NULL,
        monto     REAL NOT NULL,
        dia       INTEGER NOT NULL,
        creado_en TEXT DEFAULT (datetime('now'))
      )''');
    // Enlaza los sobres que ya existen con la categoría de su nombre.
    final cats = await db.query('categorias_gasto');
    for (final s in await db.query('presupuesto_sobres', where: 'categoria_id IS NULL')) {
      final cat = categoriaDeSobre('${s['nombre_sobre']}', cats);
      if (cat != null) {
        await db.update('presupuesto_sobres', {'categoria_id': cat}, where: 'id = ?', whereArgs: [s['id']]);
      }
    }
  }

  /// Categoría cuyo nombre aparece en el del sobre («Arriendo / Vivienda» →
  /// Vivienda, «Otro» → Otros). Null si no hay ninguna clara.
  static int? categoriaDeSobre(String nombre, List<Map<String, dynamic>> categorias) {
    String n(Object? s) => '$s'.toLowerCase().trim()
        .replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ú', 'u');
    final sobre = n(nombre);
    for (final c in categorias) {
      final cat = n(c['nombre']);
      if (cat.isNotEmpty && (sobre.contains(cat) || (cat == 'otros' && sobre == 'otro'))) return c['id'] as int;
    }
    return null;
  }

  /// Aportes a las metas de ahorro. Los triggers mantienen `monto_actual` del
  /// bolsillo al día (suma al aportar, resta al borrar un aporte).
  Future<void> _ensureAhorrosSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS aportes_ahorro (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        bolsillo_id INTEGER NOT NULL,
        monto       REAL NOT NULL,
        descripcion TEXT,
        fecha       TEXT NOT NULL,
        creado_en   TEXT DEFAULT (datetime('now')),
        FOREIGN KEY (bolsillo_id) REFERENCES bolsillos_ahorro(id) ON DELETE CASCADE
      )''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_actualizar_monto_bolsillo
      AFTER INSERT ON aportes_ahorro BEGIN
        UPDATE bolsillos_ahorro SET monto_actual = monto_actual + NEW.monto,
          actualizado_en = datetime('now') WHERE id = NEW.bolsillo_id;
      END''');
    await db.execute('''
      CREATE TRIGGER IF NOT EXISTS trg_restar_monto_bolsillo
      AFTER DELETE ON aportes_ahorro BEGIN
        UPDATE bolsillos_ahorro SET monto_actual = monto_actual - OLD.monto,
          actualizado_en = datetime('now') WHERE id = OLD.bolsillo_id;
      END''');
  }

  Future<void> _ensureCuentasSchema(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS cuentas (
        id            INTEGER PRIMARY KEY AUTOINCREMENT,
        nombre        TEXT NOT NULL,
        banco_clave   TEXT,
        tipo          TEXT DEFAULT 'banco',
        saldo_inicial REAL NOT NULL DEFAULT 0,
        color         TEXT DEFAULT '#6D28D9',
        activa        INTEGER NOT NULL DEFAULT 1,
        creado_en     TEXT DEFAULT (datetime('now'))
      )''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS movimientos_cuenta (
        id          INTEGER PRIMARY KEY AUTOINCREMENT,
        cuenta_id   INTEGER NOT NULL,
        tipo        TEXT NOT NULL,
        monto       REAL NOT NULL,
        descripcion TEXT,
        fecha       TEXT NOT NULL,
        origen      TEXT DEFAULT 'manual',
        ref_tabla   TEXT,
        ref_id      INTEGER,
        par_id      INTEGER,
        FOREIGN KEY (cuenta_id) REFERENCES cuentas(id) ON DELETE CASCADE
      )''');
  }

  /// Cuentas iniciales. Solo en instalación nueva o al migrar, nunca en cada
  /// arranque (antes reaparecían si el usuario las borraba todas).
  Future<void> _seedCuentasPorDefecto(Database db) async {
    final n = Sqflite.firstIntValue(await db.rawQuery('SELECT COUNT(*) FROM cuentas')) ?? 0;
    if (n > 0) return;
    await db.insert('cuentas', {'nombre': 'Bancolombia', 'banco_clave': 'bancolombia', 'tipo': 'debito', 'color': '#B8860B'});
    await db.insert('cuentas', {'nombre': 'Nequi', 'banco_clave': 'nequi', 'tipo': 'billetera', 'color': '#DA0081'});
    await db.insert('cuentas', {'nombre': 'Efectivo', 'banco_clave': 'efectivo', 'tipo': 'efectivo', 'color': '#16A34A'});
  }

  /// Cuentas creadas con la primera versión: ajustar tipo y color.
  Future<void> _normalizarCuentasV1(Database db) async {
    await db.execute("UPDATE cuentas SET tipo='billetera' WHERE tipo='banco' AND banco_clave='nequi'");
    await db.execute("UPDATE cuentas SET tipo='debito' WHERE tipo='banco'");
    await db.execute("UPDATE cuentas SET color='#B8860B' WHERE banco_clave='bancolombia' AND color='#FACC15'");
  }

  /// Añade una columna solo si no existe (en lugar de intentar el ALTER y
  /// silenciar el error, que también ocultaba fallos reales).
  Future<void> _addColumnIfMissing(Database db, String table, String column, String definition) async {
    final cols = await db.rawQuery('PRAGMA table_info($table)');
    if (cols.isEmpty) {
      debugPrint('Migración: la tabla $table no existe, se omite la columna $column');
      return;
    }
    if (cols.any((c) => c['name'] == column)) return;
    // SQLite no admite DEFAULT no constante (p. ej. datetime('now')) en
    // ALTER TABLE ADD COLUMN. Una columna que falle no debe impedir abrir la
    // base de datos, así que se registra y se sigue.
    try {
      await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    } catch (e) {
      debugPrint('Migración: no se pudo añadir $table.$column: $e');
    }
  }

  Future<void> _runSafeMigrations(Database db) async {
    // Estas migraciones son compatibles con bases de datos anteriores al esquema en código
    await _addColumnIfMissing(db, 'cuotas_amortizacion', 'fecha_pago_real', "TEXT");
    await _addColumnIfMissing(db, 'gastos_fijos', 'mes_referencia', "TEXT");
    await _addColumnIfMissing(db, 'gastos_fijos', 'es_fijo', "INTEGER DEFAULT 1");
    await _addColumnIfMissing(db, 'ingresos', 'mes_referencia', "TEXT");
    await _addColumnIfMissing(db, 'ingresos', 'es_fijo', "INTEGER DEFAULT 0");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'tasa_interes_mensual', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'es_avance', "INTEGER DEFAULT 0");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'cuota_actual', "INTEGER DEFAULT 1");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'saldo_capital', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'comercio', "TEXT");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'tipo_tasa_ingresada', "TEXT DEFAULT 'MENSUAL'");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'amortizacion_generada', "INTEGER DEFAULT 1");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'categoria_id', "INTEGER");
    await _addColumnIfMissing(db, 'compras_tarjeta', 'notas', "TEXT");
    await _addColumnIfMissing(db, 'tarjetas_credito', 'tasa_interes_mensual', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'tarjetas_credito', 'cupo_avances_total', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'tarjetas_credito', 'cuota_manejo', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'tarjetas_credito', 'color', "TEXT DEFAULT '#1976D2'");
    await _addColumnIfMissing(db, 'tarjetas_credito', 'notas', "TEXT");
    await _addColumnIfMissing(db, 'bolsillos_ahorro', 'cuota_monto', "REAL DEFAULT 0");
    await _addColumnIfMissing(db, 'bolsillos_ahorro', 'frecuencia_cuota', "TEXT DEFAULT 'Mensual'");
    await _addColumnIfMissing(db, 'bolsillos_ahorro', 'meses_meta', "INTEGER");
    await _addColumnIfMissing(db, 'gastos_fijos', 'tipo_frecuencia', "TEXT DEFAULT 'Mensual'");
    await _addColumnIfMissing(db, 'gastos_fijos', 'recordatorio_dias', "INTEGER DEFAULT 1");
    await _addColumnIfMissing(db, 'gastos_fijos', 'sobre_id', "INTEGER");

    await _addColumnIfMissing(db, 'gastos_fijos', 'actualizado_en', "TEXT");
    await _addColumnIfMissing(db, 'ingresos', 'actualizado_en', "TEXT");
    await _addColumnIfMissing(db, 'cuentas_cobrar', 'actualizado_en', "TEXT");

    // Tablas de categorias (pueden faltar en versiones viejas)
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias_ingreso (
        id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL,
        icono TEXT NOT NULL, color TEXT NOT NULL, activa INTEGER NOT NULL DEFAULT 1
      )
    ''');
    final catIngCount = (await db.rawQuery('SELECT COUNT(*) as c FROM categorias_ingreso')).first['c'] as int;
    if (catIngCount == 0) {
      await db.execute('''
        INSERT INTO categorias_ingreso (nombre, icono, color) VALUES 
        ('Salario', 'payments', '#4CAF50'), ('Negocio', 'storefront', '#2196F3'),
        ('Inversiones', 'trending_up', '#9C27B0'), ('Otros', 'more_horiz', '#757575')
      ''');
    }
    await db.execute('''
      CREATE TABLE IF NOT EXISTS categorias_gasto (
        id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL,
        icono TEXT NOT NULL, color TEXT NOT NULL, activa INTEGER NOT NULL DEFAULT 1
      )
    ''');
    final catGasCount = (await db.rawQuery('SELECT COUNT(*) as c FROM categorias_gasto')).first['c'] as int;
    if (catGasCount == 0) {
      await db.execute('''
        INSERT INTO categorias_gasto (nombre, icono, color) VALUES 
        ('Vivienda', 'home', '#F44336'), ('Alimentacion', 'restaurant', '#FF9800'),
        ('Transporte', 'directions_car', '#03A9F4'), ('Educacion', 'school', '#9C27B0'),
        ('Entretenimiento', 'sports_esports', '#E91E63'), ('Salud', 'favorite', '#00BCD4'),
        ('Otros', 'more_horiz', '#757575')
      ''');
    }

    // Crear tablas que pueden faltar en versiones anteriores
    await db.execute('''
      CREATE TABLE IF NOT EXISTS notification_logs (
        id INTEGER PRIMARY KEY AUTOINCREMENT, package_name TEXT NOT NULL,
        app_label TEXT, titulo TEXT, cuerpo TEXT, monto_detectado REAL,
        comercio_detectado TEXT, tipo_tarjeta TEXT, parseado INTEGER DEFAULT 0,
        creado_en TEXT DEFAULT (datetime('now'))
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS suscripciones (
        id INTEGER PRIMARY KEY AUTOINCREMENT, nombre TEXT NOT NULL,
        monto REAL NOT NULL, dia_cobro INTEGER NOT NULL DEFAULT 1,
        frecuencia TEXT NOT NULL DEFAULT 'Mensual', recordatorio_dias INTEGER NOT NULL DEFAULT 1,
        color TEXT NOT NULL DEFAULT '#4F46E5', notas TEXT, activa INTEGER NOT NULL DEFAULT 1,
        fecha_ultimo_cobro TEXT, creado_en TEXT DEFAULT (datetime('now')),
        actualizado_en TEXT DEFAULT (datetime('now'))
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS presupuesto_sobres (
        id INTEGER PRIMARY KEY AUTOINCREMENT, nombre_sobre TEXT NOT NULL,
        monto_asignado REAL NOT NULL DEFAULT 0, gastado REAL NOT NULL DEFAULT 0,
        color TEXT NOT NULL DEFAULT '#4F46E5', icono TEXT NOT NULL DEFAULT 'account_balance_wallet',
        mes_referencia TEXT NOT NULL, creado_en TEXT DEFAULT (datetime('now')),
        actualizado_en TEXT DEFAULT (datetime('now'))
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS presupuesto_sobre_gastos (
        id INTEGER PRIMARY KEY AUTOINCREMENT, sobre_id INTEGER NOT NULL,
        monto REAL NOT NULL, concepto TEXT, fecha TEXT DEFAULT (datetime('now')),
        FOREIGN KEY(sobre_id) REFERENCES presupuesto_sobres(id) ON DELETE CASCADE
      )
    ''');
    await db.execute('''
      CREATE TABLE IF NOT EXISTS logros_misiones (
        id INTEGER PRIMARY KEY AUTOINCREMENT, clave TEXT NOT NULL UNIQUE,
        titulo TEXT NOT NULL, descripcion TEXT NOT NULL, icono TEXT NOT NULL DEFAULT 'emoji_events',
        categoria TEXT NOT NULL DEFAULT 'general', meta_valor REAL NOT NULL DEFAULT 0,
        progreso REAL NOT NULL DEFAULT 0, completado INTEGER NOT NULL DEFAULT 0,
        fecha_completado TEXT, creado_en TEXT DEFAULT (datetime('now'))
      )
    ''');
  }

  // --- Métodos de utilidad generales para envolver las operaciones ---

  Future<List<Map<String, dynamic>>> query(String sql, [List<dynamic>? arguments]) async {
    final db = await instance.database;
    return await db.rawQuery(sql, arguments);
  }

  Future<Map<String, dynamic>?> getOne(String sql, [List<dynamic>? arguments]) async {
    final rows = await query(sql, arguments);
    if (rows.isNotEmpty) {
      return rows.first;
    }
    return null;
  }

  Future<int> insert(String table, Map<String, dynamic> values) async {
    final db = await instance.database;
    return await db.insert(table, values);
  }
  
  Future<int> rawInsert(String sql, [List<dynamic>? arguments]) async {
    final db = await instance.database;
    return await db.rawInsert(sql, arguments);
  }

  Future<int> update(String table, Map<String, dynamic> values, {String? where, List<dynamic>? whereArgs}) async {
    final db = await instance.database;
    return await db.update(table, values, where: where, whereArgs: whereArgs);
  }

  Future<int> rawUpdate(String sql, [List<dynamic>? arguments]) async {
    final db = await instance.database;
    return await db.rawUpdate(sql, arguments);
  }

  Future<int> delete(String table, {String? where, List<dynamic>? whereArgs}) async {
    final db = await instance.database;
    return await db.delete(table, where: where, whereArgs: whereArgs);
  }
  
  Future<int> rawDelete(String sql, [List<dynamic>? arguments]) async {
    final db = await instance.database;
    return await db.rawDelete(sql, arguments);
  }

  Future<void> execute(String sql, [List<dynamic>? arguments]) async {
    final db = await instance.database;
    await db.execute(sql, arguments);
  }

  Future<T> transaction<T>(Future<T> Function(Transaction txn) action) async {
    final db = await instance.database;
    return await db.transaction(action);
  }

  /// Cierra la conexión activa si existe, sin abrir una nueva.
  Future<void> cerrar() async {
    final pending = _dbFuture;
    _dbFuture = null;
    if (pending != null) {
      try {
        final db = await pending;
        if (db.isOpen) {
          await db.close();
        }
      } catch (_) {
        // Si falló al abrir, igual limpiamos la referencia.
      }
    }
  }

  /// Cierra cualquier conexión previa y vuelve a abrir la base (disparando migraciones).
  Future<Database> reabrir() async {
    await cerrar();
    return database;
  }

  Future close() => cerrar();
}
