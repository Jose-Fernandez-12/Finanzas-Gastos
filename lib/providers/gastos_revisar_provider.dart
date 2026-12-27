import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/database_service.dart';
import '../core/filtro_movimientos.dart';
import '../core/formatters.dart';
import '../core/reglas_mes.dart';
import 'datos_version_provider.dart';

const _pref = 'gastos_revisados';

/// Gastos del mes que parecen rechazados o repetidos y el usuario no ha revisado.
final gastosRevisarProvider = FutureProvider.autoDispose<List<GastoSospechoso>>((ref) async {
  ref.watch(datosVersionProvider);
  final prefs = await SharedPreferences.getInstance();
  final revisados = {for (final s in prefs.getStringList(_pref) ?? const <String>[]) int.tryParse(s) ?? -1};
  final mes = mesActual();
  final filas = await DatabaseService.instance.query(
    'SELECT * FROM gastos_fijos WHERE ${ReglasMes.gastos()}', [mes, mes]);
  return FiltroMovimientos.sospechosos(filas, revisados: revisados);
});

/// El usuario confirma que el gasto es correcto: no se vuelve a preguntar.
Future<void> marcarGastoCorrecto(int id) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.setStringList(_pref, {...?prefs.getStringList(_pref), '$id'}.toList());
}
