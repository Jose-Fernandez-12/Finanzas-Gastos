import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/cuentas_cobrar_dao.dart';
import '../models/cuenta_cobrar.dart';

final cuentasCobrarProvider = FutureProvider<List<CuentaCobrar>>((ref) async {
  ref.watch(datosVersionProvider);
  return await CuentasCobrarDao.instance.getCuentasCobrar();
});
