import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/database_service.dart';
import '../core/radiografia_tarjetas.dart';
import 'datos_version_provider.dart';

/// Radiografía de costo anual (manejo, intereses pagados/pendientes y avances)
/// para todas las tarjetas activas.
final radiografiasTarjetasProvider = FutureProvider<List<RadiografiaTarjeta>>((ref) async {
  ref.watch(datosVersionProvider);
  final db = DatabaseService.instance;
  final tarjetas = await db.query('SELECT * FROM tarjetas_credito WHERE activa = 1 ORDER BY banco, id');
  if (tarjetas.isEmpty) return const [];
  final compras = await db.query('SELECT id, tarjeta_id, monto_total, es_avance FROM compras_tarjeta');
  final cuotas = await db.query('SELECT tarjeta_id, valor_interes, estado FROM cuotas_amortizacion');
  return calcularRadiografias(tarjetas: tarjetas, compras: compras, cuotas: cuotas);
});

/// Radiografía de una tarjeta específica por su [tarjetaId].
final radiografiaTarjetaProvider = FutureProvider.family<RadiografiaTarjeta?, int>((ref, tarjetaId) async {
  final todas = await ref.watch(radiografiasTarjetasProvider.future);
  for (final r in todas) {
    if (r.tarjetaId == tarjetaId) return r;
  }
  return null;
});

/// Ranking "¿Qué tarjeta usar hoy?" según días hasta el primer pago sin interés.
final mejorTarjetaHoyProvider = FutureProvider<List<OpcionTarjetaHoy>>((ref) async {
  ref.watch(datosVersionProvider);
  final tarjetas = await DatabaseService.instance.query(
    'SELECT * FROM tarjetas_credito WHERE activa = 1 ORDER BY banco, id',
  );
  return rankearTarjetasParaHoy(tarjetas, hoy: DateTime.now());
});
