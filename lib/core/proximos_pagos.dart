/// Un pago de tarjeta que viene: todas las cuotas que vencen juntas.
typedef ProximoPago = ({int tarjetaId, String tarjeta, DateTime fecha, double monto, List<String> compras});

/// Junta [cuotas] (filas de `proximas_cuotas`) por tarjeta y vencimiento: al
/// banco se le paga el extracto, no cada compra por separado.
List<ProximoPago> agruparProximosPagos(Iterable<Map<String, dynamic>> cuotas) {
  final grupos = <(int, DateTime), ProximoPago>{};
  for (final c in cuotas) {
    final f = DateTime.tryParse('${c['fecha_vencimiento']}');
    final tarjetaId = (c['tarjeta_id'] as num?)?.toInt();
    if (f == null || tarjetaId == null) continue;
    final fecha = DateTime(f.year, f.month, f.day);
    final previo = grupos[(tarjetaId, fecha)];
    grupos[(tarjetaId, fecha)] = (
      tarjetaId: tarjetaId,
      tarjeta: '${c['nombre_tarjeta'] ?? c['banco'] ?? 'Tarjeta'}',
      fecha: fecha,
      monto: (previo?.monto ?? 0) + ((c['valor_cuota'] as num?)?.toDouble() ?? 0),
      compras: [...?previo?.compras, '${c['compra_descripcion'] ?? 'Compra'}'],
    );
  }
  return grupos.values.toList()..sort((a, b) => a.fecha.compareTo(b.fecha));
}

/// «hoy», «mañana» o «en 12 días». Cuenta días de calendario, no horas.
String cuantoFalta(DateTime fecha, DateTime hoy) {
  final dias = DateTime.utc(fecha.year, fecha.month, fecha.day)
      .difference(DateTime.utc(hoy.year, hoy.month, hoy.day))
      .inDays;
  return switch (dias) { <= 0 => 'hoy', 1 => 'mañana', _ => 'en $dias días' };
}
