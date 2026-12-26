import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/ahorros_dao.dart';
import '../models/bolsillo_ahorro.dart';

final ahorrosProvider = FutureProvider<List<BolsilloAhorro>>((ref) async {
  ref.watch(datosVersionProvider);
  return await AhorrosDao.instance.getAhorros();
});
