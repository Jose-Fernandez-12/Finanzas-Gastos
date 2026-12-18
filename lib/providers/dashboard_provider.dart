import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/resumen_mensual.dart';

/// Datos del dashboard del mes actual. El cálculo vive en [ResumenMensual].
final dashboardProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  ref.watch(datosVersionProvider);
  return {'ok': true, 'data': await ResumenMensual.instance.dashboard()};
});
