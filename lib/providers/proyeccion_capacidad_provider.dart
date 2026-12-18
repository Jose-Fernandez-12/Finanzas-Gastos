import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/resumen_mensual.dart';

/// Capacidad proyectada para un mes ("YYYY-MM"). Usa el mismo cálculo que el
/// dashboard ([ResumenMensual.capacidad]) para que las cifras coincidan.
final proyeccionCapacidadProvider = FutureProvider.family<Map<String, dynamic>, String>((ref, mesProyeccion) {
  ref.watch(datosVersionProvider);
  return ResumenMensual.instance.capacidad(mesProyeccion);
});
