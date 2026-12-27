import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'database_service.dart';

/// Resultado de validar un archivo candidato a importarse como base de datos.
class ResultadoValidacionBd {
  final bool esValida;
  final String? error;
  final int? userVersion;
  final bool requiereMigracion;
  final int tamanoBytes;

  const ResultadoValidacionBd({
    required this.esValida,
    this.error,
    this.userVersion,
    this.requiereMigracion = false,
    this.tamanoBytes = 0,
  });

  const ResultadoValidacionBd.valida({
    required int userVersion,
    required bool requiereMigracion,
    required int tamanoBytes,
  }) : this(
          esValida: true,
          userVersion: userVersion,
          requiereMigracion: requiereMigracion,
          tamanoBytes: tamanoBytes,
        );

  const ResultadoValidacionBd.invalida(
    String mensaje, {
    int? userVersion,
    int tamanoBytes = 0,
  }) : this(
          esValida: false,
          error: mensaje,
          userVersion: userVersion,
          tamanoBytes: tamanoBytes,
        );
}

/// Conteo de registros principales de una base de datos de Finanzas&Gastos.
class ResumenBd {
  final int ingresos;
  final int gastosFijos;
  final int tarjetas;
  final int comprasTarjeta;
  final int? cuentas;
  final int? movimientosCuenta;
  final int bolsillosAhorro;
  final int cuentasCobrar;
  final int suscripciones;
  final String? fechaUltimoIngreso;
  final int userVersion;
  final int tamanoBytes;

  const ResumenBd({
    required this.ingresos,
    required this.gastosFijos,
    required this.tarjetas,
    required this.comprasTarjeta,
    this.cuentas,
    this.movimientosCuenta,
    this.bolsillosAhorro = 0,
    this.cuentasCobrar = 0,
    this.suscripciones = 0,
    this.fechaUltimoIngreso,
    this.userVersion = 0,
    this.tamanoBytes = 0,
  });

  /// Total de registros principales contabilizados (útil para saber si está vacía).
  int get totalRegistros =>
      ingresos +
      gastosFijos +
      tarjetas +
      comprasTarjeta +
      (cuentas ?? 0) +
      (movimientosCuenta ?? 0) +
      bolsillosAhorro +
      cuentasCobrar +
      suscripciones;
}

/// Resultado de ejecutar la importación segura de una base de datos.
class ResultadoImportacionBd {
  final bool exito;
  final String mensaje;
  final String? rutaRespaldo;
  final bool respaldoRestaurado;
  final bool migrada;
  final ResumenBd? resumenImportado;

  const ResultadoImportacionBd({
    required this.exito,
    required this.mensaje,
    this.rutaRespaldo,
    this.respaldoRestaurado = false,
    this.migrada = false,
    this.resumenImportado,
  });

  factory ResultadoImportacionBd.exito({
    String? rutaRespaldo,
    ResumenBd? resumenImportado,
    bool migrada = false,
  }) {
    final extra = migrada
        ? ' La base fue actualizada al esquema actual de la app.'
        : '';
    return ResultadoImportacionBd(
      exito: true,
      mensaje: 'Base de datos importada correctamente.$extra',
      rutaRespaldo: rutaRespaldo,
      migrada: migrada,
      resumenImportado: resumenImportado,
    );
  }

  factory ResultadoImportacionBd.fallo(
    String mensaje, {
    String? rutaRespaldo,
    bool respaldoRestaurado = false,
  }) {
    return ResultadoImportacionBd(
      exito: false,
      mensaje: mensaje,
      rutaRespaldo: rutaRespaldo,
      respaldoRestaurado: respaldoRestaurado,
    );
  }
}

/// Servicio puro de validación, inspección e importación segura de `finanzas.db`.
///
/// No contiene lógica de UI; las pantallas o diálogos consumen sus resultados.
class ImportarBdService {
  static final ImportarBdService instance = ImportarBdService._();

  /// Cabecera mágica de todo archivo SQLite 3 (`"SQLite format 3\0"`).
  static const List<int> _cabeceraSqlite = <int>[
    0x53, 0x51, 0x4C, 0x69, 0x74, 0x65, 0x20, 0x66,
    0x6F, 0x72, 0x6D, 0x61, 0x74, 0x20, 0x33, 0x00,
  ];

  /// Tablas mínimas obligatorias para reconocer una base de Finanzas&Gastos.
  static const List<String> tablasRequeridas = <String>[
    'ingresos',
    'gastos_fijos',
    'tarjetas_credito',
    'compras_tarjeta',
    'categorias_ingreso',
    'categorias_gasto',
  ];

  static const String nombreCarpetaRespaldos = 'respaldos';
  static const int maxRespaldos = 5;

  final DatabaseService _dbService;
  final Future<Directory> Function()? _tempDirectoryProvider;

  /// Hook exclusivo para pruebas unitarias: se ejecuta justo después de copiar
  /// el archivo importado sobre `finanzas.db` y antes de reabrir/verificar.
  @visibleForTesting
  Future<void> Function(String rutaDestino)? hookPostCopiaParaPruebas;

  ImportarBdService._()
      : _dbService = DatabaseService.instance,
        _tempDirectoryProvider = null;

  @visibleForTesting
  ImportarBdService.conDependencias(
    this._dbService, {
    Future<Directory> Function()? tempDirProvider,
    this.hookPostCopiaParaPruebas,
  }) : _tempDirectoryProvider = tempDirProvider;

  /// Ruta donde se guardan los respaldos automáticos previos a una importación.
  Future<String> obtenerRutaCarpetaRespaldos() async {
    final docs = await _dbService.getDocumentsDirectory();
    return p.join(docs.path, nombreCarpetaRespaldos);
  }

  /// Valida si [ruta] es una base de datos SQLite íntegra y compatible con la app.
  ///
  /// Nunca modifica el archivo original: trabaja sobre una copia temporal
  /// abierta en modo solo lectura y la elimina al terminar.
  Future<ResultadoValidacionBd> validar(String ruta) async {
    if (ruta.trim().isEmpty) {
      return const ResultadoValidacionBd.invalida(
        'No se indicó ningún archivo para importar.',
      );
    }

    final archivo = File(ruta);
    if (!await archivo.exists()) {
      return const ResultadoValidacionBd.invalida(
        'El archivo seleccionado no existe o ya no está disponible.',
      );
    }

    int tamano;
    try {
      tamano = await archivo.length();
    } catch (e) {
      return ResultadoValidacionBd.invalida(
        'No se pudo leer el archivo seleccionado: $e',
      );
    }

    if (tamano < _cabeceraSqlite.length) {
      return ResultadoValidacionBd.invalida(
        'El archivo seleccionado está vacío o no es una base de datos SQLite válida.',
        tamanoBytes: tamano,
      );
    }

    try {
      final cabecera = await _leerCabecera(archivo);
      if (!_esCabeceraSqlite(cabecera)) {
        return ResultadoValidacionBd.invalida(
          'El archivo seleccionado no es una base de datos SQLite válida.',
          tamanoBytes: tamano,
        );
      }
    } catch (e) {
      return ResultadoValidacionBd.invalida(
        'No se pudo leer la cabecera del archivo: $e',
        tamanoBytes: tamano,
      );
    }

    if (tamano < 100) {
      return ResultadoValidacionBd.invalida(
        'El archivo SQLite está truncado o incompleto.',
        tamanoBytes: tamano,
      );
    }

    Directory? tempDir;
    Database? tempDb;
    try {
      tempDir = await _crearDirectorioTemporal('validar_');
      final copiaPath = p.join(tempDir.path, 'candidata.db');
      await archivo.copy(copiaPath);

      tempDb = await openDatabase(
        copiaPath,
        readOnly: true,
        singleInstance: false,
      );

      // 1) Verificación de integridad completa
      final checkRows = await tempDb.rawQuery('PRAGMA integrity_check');
      if (!_integrityCheckOk(checkRows)) {
        return ResultadoValidacionBd.invalida(
          'El archivo está dañado o incompleto (falló la verificación de integridad de SQLite).',
          tamanoBytes: tamano,
        );
      }

      // 2) Verificación de tablas mínimas de Finanzas&Gastos
      final tablas = await _listarTablas(tempDb);
      final faltantes =
          tablasRequeridas.where((t) => !tablas.contains(t)).toList();
      if (faltantes.isNotEmpty) {
        return ResultadoValidacionBd.invalida(
          'Este archivo SQLite no pertenece a Finanzas&Gastos '
          '(faltan tablas requeridas: ${faltantes.join(', ')}).',
          tamanoBytes: tamano,
        );
      }

      // 3) Verificación de versión del esquema
      final verRows = await tempDb.rawQuery('PRAGMA user_version');
      final userVersion = _extraerEntero(verRows) ?? 0;
      if (userVersion > DatabaseService.schemaVersion) {
        return ResultadoValidacionBd.invalida(
          'Esta base de datos proviene de una versión más nueva de la app '
          '(versión $userVersion; esta versión soporta hasta ${DatabaseService.schemaVersion}). '
          'Actualiza la app antes de importarla.',
          userVersion: userVersion,
          tamanoBytes: tamano,
        );
      }

      return ResultadoValidacionBd.valida(
        userVersion: userVersion,
        requiereMigracion: userVersion < DatabaseService.schemaVersion,
        tamanoBytes: tamano,
      );
    } on DatabaseException catch (_) {
      return ResultadoValidacionBd.invalida(
        'El archivo SQLite está dañado, truncado o no se puede abrir.',
        tamanoBytes: tamano,
      );
    } catch (e) {
      return ResultadoValidacionBd.invalida(
        'No se pudo validar el archivo seleccionado: $e',
        tamanoBytes: tamano,
      );
    } finally {
      await _cerrarSilencioso(tempDb);
      await _borrarDirectorioSilencioso(tempDir);
    }
  }

  /// Obtiene conteos de registros y la fecha del último ingreso de la BD en [ruta].
  ///
  /// Trabaja sobre una copia temporal en solo lectura.
  Future<ResumenBd> resumen(String ruta) async {
    final archivo = File(ruta);
    if (!await archivo.exists()) {
      throw const FileSystemException(
        'El archivo no existe o ya no está disponible.',
      );
    }

    final tamano = await archivo.length();
    Directory? tempDir;
    Database? tempDb;
    try {
      tempDir = await _crearDirectorioTemporal('resumen_');
      final copiaPath = p.join(tempDir.path, 'resumen.db');
      await archivo.copy(copiaPath);

      tempDb = await openDatabase(
        copiaPath,
        readOnly: true,
        singleInstance: false,
      );

      return await _extraerResumen(tempDb, tamanoBytes: tamano);
    } finally {
      await _cerrarSilencioso(tempDb);
      await _borrarDirectorioSilencioso(tempDir);
    }
  }

  /// Obtiene el resumen de la base de datos actualmente abierta en la app.
  Future<ResumenBd> resumenActual() async {
    final db = await _dbService.database;
    final rutaActual = await _dbService.getDatabasePath();
    final archivo = File(rutaActual);
    final tamano = await archivo.exists() ? await archivo.length() : 0;
    return _extraerResumen(db, tamanoBytes: tamano);
  }

  /// Importa de forma segura la base de datos en [ruta]:
  /// 1. Valida el archivo antes de tocar la base actual.
  /// 2. Crea un respaldo automático en `<documentos>/respaldos/finanzas_YYYYMMDD_HHMMSS.db`
  ///    (conservando los 5 más recientes).
  /// 3. Cierra la conexión de [DatabaseService], limpia `-wal`/`-shm`/`-journal`
  ///    y copia el archivo validado.
  /// 4. Reabre la base (disparando migraciones si `user_version` es menor) y
  ///    verifica `PRAGMA integrity_check`.
  /// 5. Si cualquier paso falla, restaura automáticamente el respaldo anterior
  ///    y vuelve a abrir la base para nunca dejar la app sin datos.
  Future<ResultadoImportacionBd> importar(String ruta) async {
    final validacion = await validar(ruta);
    if (!validacion.esValida) {
      return ResultadoImportacionBd.fallo(
        validacion.error ?? 'El archivo no pasó la validación.',
      );
    }

    Directory? stagingDir;
    try {
      // Copiamos primero a staging para evitar sobrescribir el mismo archivo
      // o quedarnos sin origen si un almacenamiento externo desaparece.
      stagingDir = await _crearDirectorioTemporal('staging_');
      final archivoStaged = File(p.join(stagingDir.path, 'importar.db'));
      await File(ruta).copy(archivoStaged.path);

      final rutaDestino = await _dbService.getDatabasePath();
      final archivoDestino = File(rutaDestino);
      final carpetaRespaldos = Directory(await obtenerRutaCarpetaRespaldos());

      // (a) Volcar WAL si la base actual está abierta/existe para respaldar todo
      if (await archivoDestino.exists()) {
        try {
          final dbActual = await _dbService.database;
          await dbActual.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
        } catch (_) {
          // Si la base actual tuviera algún problema, igual respaldamos el archivo.
        }
      }

      // (b) Cerrar la conexión de DatabaseService
      await _dbService.cerrar();

      // Crear respaldo automático de la base actual
      String? rutaRespaldo;
      if (await archivoDestino.exists()) {
        await carpetaRespaldos.create(recursive: true);
        final sello = _formatearSelloTiempo(DateTime.now());
        rutaRespaldo = await _rutaRespaldoUnica(carpetaRespaldos.path, sello);
        await archivoDestino.copy(rutaRespaldo);
      }

      try {
        // (c) Eliminar archivos auxiliares -wal, -shm y -journal de la base actual
        await _eliminarArchivosAuxiliares(rutaDestino);

        // (d) Copiar el archivo validado sobre la ruta activa
        await archivoDestino.parent.create(recursive: true);
        await archivoStaged.copy(rutaDestino);

        if (hookPostCopiaParaPruebas != null) {
          await hookPostCopiaParaPruebas!(rutaDestino);
        }

        // (e) Reabrir la base (dispara onUpgrade si hace falta) y verificar integridad
        final nuevaDb = await _dbService.reabrir();
        final checkRows = await nuevaDb.rawQuery('PRAGMA integrity_check');
        if (!_integrityCheckOk(checkRows)) {
          throw const FormatException(
            'La base importada falló la verificación de integridad al abrirse.',
          );
        }

        final tablas = await _listarTablas(nuevaDb);
        final faltantes =
            tablasRequeridas.where((t) => !tablas.contains(t)).toList();
        if (faltantes.isNotEmpty) {
          throw FormatException(
            'Faltan tablas requeridas tras abrir la base: ${faltantes.join(', ')}.',
          );
        }

        final tamanoFinal = await archivoDestino.length();
        final resumenNuevo =
            await _extraerResumen(nuevaDb, tamanoBytes: tamanoFinal);

        // Conservar solo los 5 respaldos más recientes
        await _podarRespaldosAntiguos(carpetaRespaldos);

        return ResultadoImportacionBd.exito(
          rutaRespaldo: rutaRespaldo,
          resumenImportado: resumenNuevo,
          migrada: validacion.requiereMigracion,
        );
      } catch (e) {
        // (f) Rollback automático: restaurar el respaldo y reabrir
        final restaurado = await _restaurarRespaldo(
          rutaDestino: rutaDestino,
          rutaRespaldo: rutaRespaldo,
        );
        await _podarRespaldosAntiguos(carpetaRespaldos);

        final detalle = e is FormatException ? e.message : e.toString();
        final textoRollback = restaurado
            ? ' Se restauró automáticamente tu respaldo anterior.'
            : '';
        return ResultadoImportacionBd.fallo(
          'No se pudo completar la importación ($detalle).$textoRollback',
          rutaRespaldo: rutaRespaldo,
          respaldoRestaurado: restaurado,
        );
      }
    } catch (e) {
      return ResultadoImportacionBd.fallo(
        'Ocurrió un error al preparar la importación: $e',
      );
    } finally {
      await _borrarDirectorioSilencioso(stagingDir);
    }
  }

  /// Lista los archivos de respaldo existentes, ordenados del más reciente al más antiguo.
  Future<List<File>> listarRespaldos() async {
    final carpeta = Directory(await obtenerRutaCarpetaRespaldos());
    if (!await carpeta.exists()) return const [];
    final archivos = await carpeta
        .list()
        .where((e) => e is File)
        .cast<File>()
        .where((f) {
          final nombre = p.basename(f.path);
          return nombre.startsWith('finanzas_') && nombre.endsWith('.db');
        })
        .toList();

    archivos.sort((a, b) => p.basename(b.path).compareTo(p.basename(a.path)));
    return archivos;
  }

  // ── Helpers privados ────────────────────────────────────────────────────

  Future<bool> _restaurarRespaldo({
    required String rutaDestino,
    required String? rutaRespaldo,
  }) async {
    await _dbService.cerrar();
    await _eliminarArchivosAuxiliares(rutaDestino);

    final archivoDestino = File(rutaDestino);
    if (await archivoDestino.exists()) {
      try {
        await archivoDestino.delete();
      } catch (_) {}
    }

    var restaurado = false;
    if (rutaRespaldo != null) {
      final respaldo = File(rutaRespaldo);
      if (await respaldo.exists()) {
        await respaldo.copy(rutaDestino);
        restaurado = true;
      }
    }

    try {
      await _dbService.reabrir();
    } catch (_) {
      // Se reintentará al siguiente acceso si hubiera un bloqueo transitorio.
    }
    return restaurado;
  }

  Future<void> _podarRespaldosAntiguos(Directory carpetaRespaldos) async {
    if (!await carpetaRespaldos.exists()) return;
    final respaldos = await listarRespaldos();
    if (respaldos.length <= maxRespaldos) return;
    for (final antiguo in respaldos.skip(maxRespaldos)) {
      try {
        await antiguo.delete();
      } catch (_) {}
    }
  }

  Future<void> _eliminarArchivosAuxiliares(String rutaBd) async {
    for (final sufijo in const ['-wal', '-shm', '-journal']) {
      final aux = File('$rutaBd$sufijo');
      if (await aux.exists()) {
        try {
          await aux.delete();
        } catch (_) {}
      }
    }
  }

  Future<ResumenBd> _extraerResumen(
    Database db, {
    required int tamanoBytes,
  }) async {
    final tablas = await _listarTablas(db);

    Future<int?> contarOpcional(String tabla) async {
      if (!tablas.contains(tabla)) return null;
      final res = await db.rawQuery('SELECT COUNT(*) AS c FROM "$tabla"');
      return _extraerEntero(res) ?? 0;
    }

    String? ultimaFecha;
    if (tablas.contains('ingresos')) {
      final res = await db.rawQuery(
        "SELECT MAX(fecha) AS ultima FROM ingresos "
        "WHERE fecha IS NOT NULL AND TRIM(fecha) != ''",
      );
      if (res.isNotEmpty) {
        final valor = res.first['ultima']?.toString().trim();
        if (valor != null && valor.isNotEmpty) {
          ultimaFecha = valor;
        }
      }
    }

    final verRows = await db.rawQuery('PRAGMA user_version');
    final userVersion = _extraerEntero(verRows) ?? 0;

    return ResumenBd(
      ingresos: (await contarOpcional('ingresos')) ?? 0,
      gastosFijos: (await contarOpcional('gastos_fijos')) ?? 0,
      tarjetas: (await contarOpcional('tarjetas_credito')) ?? 0,
      comprasTarjeta: (await contarOpcional('compras_tarjeta')) ?? 0,
      cuentas: await contarOpcional('cuentas'),
      movimientosCuenta: await contarOpcional('movimientos_cuenta'),
      bolsillosAhorro: (await contarOpcional('bolsillos_ahorro')) ?? 0,
      cuentasCobrar: (await contarOpcional('cuentas_cobrar')) ?? 0,
      suscripciones: (await contarOpcional('suscripciones')) ?? 0,
      fechaUltimoIngreso: ultimaFecha,
      userVersion: userVersion,
      tamanoBytes: tamanoBytes,
    );
  }

  Future<List<int>> _leerCabecera(File archivo) async {
    final bytes = <int>[];
    await for (final chunk in archivo.openRead(0, _cabeceraSqlite.length)) {
      bytes.addAll(chunk);
      if (bytes.length >= _cabeceraSqlite.length) break;
    }
    return bytes;
  }

  bool _esCabeceraSqlite(List<int> bytes) {
    if (bytes.length < _cabeceraSqlite.length) return false;
    for (var i = 0; i < _cabeceraSqlite.length; i++) {
      if (bytes[i] != _cabeceraSqlite[i]) return false;
    }
    return true;
  }

  bool _integrityCheckOk(List<Map<String, Object?>> rows) {
    if (rows.length != 1) return false;
    final values = rows.first.values;
    if (values.isEmpty) return false;
    return values.first.toString().trim().toLowerCase() == 'ok';
  }

  Future<Set<String>> _listarTablas(Database db) async {
    final rows = await db.rawQuery(
      "SELECT name FROM sqlite_master WHERE type = 'table'",
    );
    return rows
        .map((r) => (r['name'] ?? '').toString())
        .where((n) => n.isNotEmpty)
        .toSet();
  }

  int? _extraerEntero(List<Map<String, Object?>> rows) {
    if (rows.isEmpty || rows.first.values.isEmpty) return null;
    final v = rows.first.values.first;
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse(v?.toString() ?? '');
  }

  Future<Directory> _crearDirectorioTemporal(String prefijo) async {
    final base = _tempDirectoryProvider != null
        ? await _tempDirectoryProvider()
        : Directory.systemTemp;
    if (!await base.exists()) {
      await base.create(recursive: true);
    }
    return base.createTemp('finanzas_import_$prefijo');
  }

  String _formatearSelloTiempo(DateTime dt) {
    String dos(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}${dos(dt.month)}${dos(dt.day)}_'
        '${dos(dt.hour)}${dos(dt.minute)}${dos(dt.second)}';
  }

  Future<String> _rutaRespaldoUnica(String dirPath, String sello) async {
    var candidato = p.join(dirPath, 'finanzas_$sello.db');
    if (!await File(candidato).exists()) return candidato;
    var contador = 1;
    while (true) {
      candidato = p.join(dirPath, 'finanzas_${sello}_$contador.db');
      if (!await File(candidato).exists()) return candidato;
      contador++;
    }
  }

  Future<void> _cerrarSilencioso(Database? db) async {
    if (db == null) return;
    try {
      if (db.isOpen) await db.close();
    } catch (_) {}
  }

  Future<void> _borrarDirectorioSilencioso(Directory? dir) async {
    if (dir == null) return;
    try {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {}
  }
}
