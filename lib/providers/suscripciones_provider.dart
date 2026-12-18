import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../models/suscripcion.dart';
import '../core/local_repository.dart';

final suscripcionesProvider = FutureProvider<List<Suscripcion>>((ref) async {
  ref.watch(datosVersionProvider);
  final rows = await LocalRepository.instance.getSuscripciones();
  return rows.map((r) => Suscripcion.fromMap(r)).toList();
});
