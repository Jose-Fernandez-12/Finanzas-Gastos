import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/balance_mes.dart';
import '../core/formatters.dart';
import 'datos_version_provider.dart';

/// Balance del mes actual, el mismo de Inicio; null si no se usan cuentas.
final balanceProvider = FutureProvider<BalanceMes?>((ref) async {
  ref.watch(datosVersionProvider);
  return BalanceMes.cargar(mesActual());
});
