import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/local_repository.dart';
import 'datos_version_provider.dart';

/// Pagos de tarjeta hechos en el mes 'yyyy-MM' (cuotas pagadas por tarjeta y día).
final pagosTarjetaProvider = FutureProvider.family<List<Map<String, dynamic>>, String>((ref, mes) async {
  ref.watch(datosVersionProvider);
  return LocalRepository.instance.getPagosTarjeta(mes);
});
