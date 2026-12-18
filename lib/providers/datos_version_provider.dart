import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Versión global de los datos financieros.
///
/// Todos los providers de datos hacen `ref.watch(datosVersionProvider)`, así
/// que una sola llamada a [RefrescarDatosX.refrescarDatos] después de guardar,
/// editar o borrar algo recalcula todas las pantallas. Antes cada acción
/// invalidaba a mano su propia lista de providers (~105 llamadas) y era fácil
/// olvidar alguno, dejando el dashboard o los totales desactualizados.
class DatosVersion extends Notifier<int> {
  @override
  int build() => 0;

  void subir() => state++;
}

final datosVersionProvider = NotifierProvider<DatosVersion, int>(DatosVersion.new);

extension RefrescarDatosX on WidgetRef {
  /// Marca los datos como cambiados: todas las pantallas se recalculan.
  void refrescarDatos() => read(datosVersionProvider.notifier).subir();
}
