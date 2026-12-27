import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'datos_version_provider.dart';
import '../core/dao/analytics_dao.dart';

/// Radar de gastos pequeños y simulador, con el abono que se está probando.
final advancedAnalyticsProvider = FutureProvider.family<Map<String, dynamic>, double>((ref, abonoExtra) async {
  ref.watch(datosVersionProvider);
  return await AnalyticsDao.instance.getAdvancedAnalytics(abonoExtra: abonoExtra);
});
