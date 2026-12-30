import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/cuentas_dao.dart';

/// Cuentas activas con su saldo; se recalcula con cada `refrescarDatos()`.
final cuentasProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  ref.watch(datosVersionProvider);
  return CuentasDao.cuentasConSaldo();
});
