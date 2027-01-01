import '../database_service.dart';

/// Reglas aprendidas para clasificar y asignar categoría/cuenta según el texto
/// de un comercio o notificación bancaria.
class ReglasComercioDao {
  static final ReglasComercioDao instance = ReglasComercioDao._();
  ReglasComercioDao._();

  /// Normaliza un patrón o texto de búsqueda: minúsculas, sin tildes/diacríticos
  /// comunes, sin espacios repetidos y con `trim()`.
  static String normalizarPatron(String texto) {
    final limpio = texto
        .trim()
        .toLowerCase()
        .replaceAll('á', 'a')
        .replaceAll('à', 'a')
        .replaceAll('ä', 'a')
        .replaceAll('â', 'a')
        .replaceAll('ã', 'a')
        .replaceAll('é', 'e')
        .replaceAll('è', 'e')
        .replaceAll('ë', 'e')
        .replaceAll('ê', 'e')
        .replaceAll('í', 'i')
        .replaceAll('ì', 'i')
        .replaceAll('ï', 'i')
        .replaceAll('î', 'i')
        .replaceAll('ó', 'o')
        .replaceAll('ò', 'o')
        .replaceAll('ö', 'o')
        .replaceAll('ô', 'o')
        .replaceAll('õ', 'o')
        .replaceAll('ú', 'u')
        .replaceAll('ù', 'u')
        .replaceAll('ü', 'u')
        .replaceAll('û', 'u')
        .replaceAll('ñ', 'n')
        .replaceAll('ç', 'c');
    return limpio.replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Inserta o actualiza la regla asociada al patrón normalizado.
  /// Devuelve el `id` persistido (preservado al actualizar).
  Future<int> upsertRegla({
    required String patron,
    required String tipo,
    int? categoriaId,
    int? cuentaId,
    int? esFijo,
  }) async {
    final patronNorm = normalizarPatron(patron);
    if (patronNorm.isEmpty) {
      throw ArgumentError.value(patron, 'patron', 'El patrón no puede estar vacío');
    }
    final tipoLimpio = tipo.trim();
    if (tipoLimpio.isEmpty) {
      throw ArgumentError.value(tipo, 'tipo', 'El tipo no puede estar vacío');
    }
    final ahora = DateTime.now().toIso8601String();
    await DatabaseService.instance.execute(
      '''
      INSERT INTO reglas_comercio (patron, tipo, categoria_id, cuenta_id, es_fijo, actualizado_en)
      VALUES (?, ?, ?, ?, ?, ?)
      ON CONFLICT(patron) DO UPDATE SET
        tipo = excluded.tipo,
        categoria_id = excluded.categoria_id,
        cuenta_id = excluded.cuenta_id,
        es_fijo = excluded.es_fijo,
        actualizado_en = excluded.actualizado_en
      ''',
      [patronNorm, tipoLimpio, categoriaId, cuentaId, esFijo, ahora],
    );
    final row = await DatabaseService.instance.getOne(
      'SELECT id FROM reglas_comercio WHERE patron = ? LIMIT 1',
      [patronNorm],
    );
    return (row!['id'] as num).toInt();
  }

  /// Busca la regla que mejor coincide con [texto] (opcionalmente filtrando por
  /// [tipo], sin distinguir mayúsculas/minúsculas).
  ///
  /// Prioridad:
  /// 1. Coincidencia exacta tras normalizar.
  /// 2. Subcadena contenida (`textoNorm.contains(patron)`) más larga.
  Future<Map<String, dynamic>?> buscarParaTexto(
    String texto, {
    String? tipo,
  }) async {
    final needle = normalizarPatron(texto);
    if (needle.isEmpty) return null;

    final tipoNorm = tipo?.trim().toLowerCase();
    final reglas = await listar();
    Map<String, dynamic>? mejorParcial;
    var mejorLargo = 0;

    for (final r in reglas) {
      if (tipoNorm != null &&
          tipoNorm.isNotEmpty &&
          r['tipo']?.toString().trim().toLowerCase() != tipoNorm) {
        continue;
      }
      final patron = normalizarPatron(r['patron']?.toString() ?? '');
      if (patron.isEmpty) continue;
      if (patron == needle) return r;
      if (needle.contains(patron) && patron.length > mejorLargo) {
        mejorLargo = patron.length;
        mejorParcial = r;
      }
    }
    return mejorParcial;
  }

  /// Lista todas las reglas ordenadas por actualización más reciente.
  Future<List<Map<String, dynamic>>> listar() {
    return DatabaseService.instance.query(
      'SELECT * FROM reglas_comercio ORDER BY actualizado_en DESC, id DESC',
    );
  }

  /// Elimina una regla por su [id]. Devuelve las filas eliminadas.
  Future<int> eliminar(int id) {
    return DatabaseService.instance.delete(
      'reglas_comercio',
      where: 'id = ?',
      whereArgs: [id],
    );
  }
}
