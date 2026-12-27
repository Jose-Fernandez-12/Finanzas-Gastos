import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database_service.dart';

/// Gasto detectado por una notificación y todavía sin revisar (SOLO LECTURA).
/// Equivale a «Detectamos un gasto» del tablero: la última notificación con monto
/// detectado que no se reconoció (`parseado = 0`). Si no hay, devuelve null.
final gastoDetectadoPendienteProvider = FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  final rows = await DatabaseService.instance.query(
    'SELECT id, app_label, comercio_detectado, monto_detectado, creado_en '
    'FROM notification_logs '
    'WHERE parseado = 0 AND monto_detectado IS NOT NULL AND monto_detectado > 0 '
    'ORDER BY id DESC LIMIT 1',
  );
  return rows.isEmpty ? null : rows.first;
});
