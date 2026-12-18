import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/gastos_dao.dart';
import '../models/gasto_fijo.dart';

final gastosProvider = FutureProvider.family<List<GastoFijo>, String?>((ref, mes) async {
  ref.watch(datosVersionProvider);
  return await GastosDao.instance.getGastosFijos(mes: mes);
});
