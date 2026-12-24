import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Archivo de base de datos recibido desde Android ("Abrir con" / "Compartir").
class ArchivoImportacionPendiente {
  final String? ruta;
  final String? nombreMostrar;
  final String? error;

  const ArchivoImportacionPendiente({
    this.ruta,
    this.nombreMostrar,
    this.error,
  });

  bool get tieneError => error != null && error!.isNotEmpty;
  bool get tieneArchivo => ruta != null && ruta!.isNotEmpty;
}

/// Canal nativo para recibir archivos `.db`/SQLite abiertos con la app en Android.
class ImportarBdChannel {
  static final ImportarBdChannel instance = ImportarBdChannel._();

  static const MethodChannel _channel = MethodChannel('gastos_app/importar_bd');

  final StreamController<void> _pendienteController =
      StreamController<void>.broadcast();
  bool _handlerRegistrado = false;

  ImportarBdChannel._();

  bool get disponible =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Notifica cuando Android recibe un `onNewIntent` con un archivo mientras
  /// la app ya está abierta.
  Stream<void> get onArchivoRecibido {
    _asegurarHandler();
    return _pendienteController.stream;
  }

  void _asegurarHandler() {
    if (_handlerRegistrado || !disponible) return;
    _handlerRegistrado = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onPendingImport') {
        _pendienteController.add(null);
      }
    });
  }

  /// Consulta y limpia el archivo pendiente de importación copiado en `cacheDir`.
  Future<ArchivoImportacionPendiente?> getPendingImportFile() async {
    if (!disponible) return null;
    _asegurarHandler();
    try {
      final raw = await _channel.invokeMethod<dynamic>('getPendingImportFile');
      if (raw == null) return null;
      if (raw is String) {
        if (raw.isEmpty) return null;
        return ArchivoImportacionPendiente(ruta: raw);
      }
      if (raw is Map) {
        final mapa = Map<String, dynamic>.from(raw);
        final ruta = mapa['path']?.toString();
        final nombre = mapa['displayName']?.toString();
        final error = mapa['error']?.toString();
        if ((ruta == null || ruta.isEmpty) &&
            (error == null || error.isEmpty)) {
          return null;
        }
        return ArchivoImportacionPendiente(
          ruta: ruta,
          nombreMostrar: nombre,
          error: error,
        );
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Borra de forma segura un archivo temporal copiado en `cacheDir`.
  Future<void> eliminarTemporal(String? ruta) async {
    if (ruta == null || ruta.isEmpty) return;
    try {
      final f = File(ruta);
      if (await f.exists()) {
        await f.delete();
      }
    } catch (_) {}
  }
}
