import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/filtro_movimientos.dart';
import '../core/notification_listener_channel.dart';
import 'datos_version_provider.dart';

/// Fuente de transacciones pendientes de revisión (sobrescribible en pruebas).
final pendingTransactionsFetcherProvider =
    Provider<Future<List<Map<String, dynamic>>> Function()>((ref) {
  return () async {
    final channel = NotificationListenerChannel.instance;
    if (!channel.disponible) return const [];
    return channel.getPendingTransactions();
  };
});

double _leerMontoPendiente(Map<String, dynamic> tx) {
  final raw = tx['monto'] ?? tx['monto_detectado'];
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw?.toString() ?? '') ?? 0.0;
}

/// Gasto detectado por una notificación y todavía pendiente de confirmar.
/// Lee la cola real del listener nativo, descarta pagos rechazados y devuelve
/// la última transacción válida con las claves que espera `AvisoGastoDetectado`.
final gastoDetectadoPendienteProvider =
    FutureProvider.autoDispose<Map<String, dynamic>?>((ref) async {
  ref.watch(datosVersionProvider);
  final fetcher = ref.watch(pendingTransactionsFetcherProvider);
  final pending = await fetcher();

  final validas = <Map<String, dynamic>>[];
  for (final tx in pending) {
    final monto = _leerMontoPendiente(tx);
    if (monto <= 0) continue;
    final texto = '${tx['titulo'] ?? ''} ${tx['cuerpo'] ?? ''} ${tx['comercio'] ?? ''}';
    if (FiltroMovimientos.esPagoRechazado(texto)) continue;
    validas.add(tx);
  }
  if (validas.isEmpty) return null;

  final ultima = validas.last;
  final comercio = (ultima['comercio'] ?? ultima['comercio_detectado'])?.toString().trim() ?? '';
  final appLabel = (ultima['app_label'] ?? '').toString().trim();

  return {
    'comercio_detectado': comercio.isNotEmpty
        ? comercio
        : (appLabel.isNotEmpty ? appLabel : 'Notificación'),
    'monto_detectado': _leerMontoPendiente(ultima),
    'creado_en': (ultima['timestamp'] ?? ultima['creado_en'] ?? '').toString(),
    'app_label': appLabel,
    'pending_count': validas.length,
    if (ultima['tipo_tarjeta'] != null) 'tipo_tarjeta': ultima['tipo_tarjeta'],
  };
});
