import 'amortization_calculator.dart';

/// Cálculos puros de inteligencia sobre tarjetas de crédito:
/// costo anualizado por tarjeta y ranking de "¿qué tarjeta usar hoy?"
/// consistente con [AmortizationCalculator.calcularPrimerPago].

String _formatearCopPuro(double valor) {
  final negativo = valor < 0;
  final entero = valor.abs().round().toString();
  final buf = StringBuffer();
  for (var i = 0; i < entero.length; i++) {
    if (i > 0 && (entero.length - i) % 3 == 0) buf.write('.');
    buf.write(entero[i]);
  }
  return '${negativo ? '-' : ''}\$$buf';
}

String _nombreTarjetaVisible(String banco, String nombreTarjeta) {
  final b = banco.trim();
  final n = nombreTarjeta.trim();
  if (n.isEmpty) return b;
  if (b.isEmpty) return n;
  return n.toLowerCase().startsWith(b.toLowerCase()) ? n : '$b $n';
}

int _intVal(Object? v, [int defecto = 0]) => (v as num?)?.toInt() ?? defecto;
double _doubleVal(Object? v, [double defecto = 0.0]) => (v as num?)?.toDouble() ?? defecto;

/// Radiografía de costo anual y uso de avances de una tarjeta.
class RadiografiaTarjeta {
  final int tarjetaId;
  final String banco;
  final String nombreTarjeta;
  final double cuotaManejoMensual;
  final double cuotaManejoAnual;
  final double interesPagado;
  final double interesPendiente;
  final int numAvances;
  final double montoAvances;
  final double deudaActual;

  const RadiografiaTarjeta({
    required this.tarjetaId,
    required this.banco,
    required this.nombreTarjeta,
    required this.cuotaManejoMensual,
    required this.cuotaManejoAnual,
    required this.interesPagado,
    required this.interesPendiente,
    required this.numAvances,
    required this.montoAvances,
    required this.deudaActual,
  });

  double get interesTotal => interesPagado + interesPendiente;
  double get costoAnualEstimado => cuotaManejoAnual + interesPagado + interesPendiente;
  String get nombreVisible => _nombreTarjetaVisible(banco, nombreTarjeta);

  /// Alertas accionables derivadas del costo real de mantener la tarjeta.
  List<String> get advertencias {
    final avisos = <String>[];
    if (deudaActual < 1 && cuotaManejoAnual > 0) {
      avisos.add('Deuda \$0 pero cobra ${_formatearCopPuro(cuotaManejoAnual)}/año de manejo');
    }
    if (numAvances > 0) {
      final etiqueta = numAvances == 1 ? 'avance' : 'avances';
      avisos.add('$numAvances $etiqueta por ${_formatearCopPuro(montoAvances)} en el historial');
    }
    if (interesPendiente > 0) {
      avisos.add('Intereses pendientes por ${_formatearCopPuro(interesPendiente)}');
    }
    return avisos;
  }
}

/// Opción en el ranking "¿Qué tarjeta usar hoy?".
class OpcionTarjetaHoy {
  final int tarjetaId;
  final String banco;
  final String nombreTarjeta;
  final String color;
  final DateTime fechaPrimerPago;
  final int diasSinInteres;
  final double cupoDisponible;
  final double cupoTotal;
  final double cuotaManejo;
  final double tasaInteresMensual;
  final int fechaCorte;
  final int fechaPago;

  const OpcionTarjetaHoy({
    required this.tarjetaId,
    required this.banco,
    required this.nombreTarjeta,
    required this.color,
    required this.fechaPrimerPago,
    required this.diasSinInteres,
    required this.cupoDisponible,
    required this.cupoTotal,
    required this.cuotaManejo,
    required this.tasaInteresMensual,
    required this.fechaCorte,
    required this.fechaPago,
  });

  String get nombreVisible => _nombreTarjetaVisible(banco, nombreTarjeta);
  bool get tieneCupo => cupoDisponible > 0;
}

/// Calcula la radiografía anualizada de una tarjeta a partir de sus compras y cuotas.
RadiografiaTarjeta calcularRadiografiaTarjeta({
  required Map<String, dynamic> tarjeta,
  required List<Map<String, dynamic>> compras,
  required List<Map<String, dynamic>> cuotas,
}) {
  final tId = _intVal(tarjeta['id']);
  final cuotaManejoMensual = _doubleVal(tarjeta['cuota_manejo']);
  final cuotaManejoAnual = cuotaManejoMensual * 12;
  final cupoTotal = _doubleVal(tarjeta['cupo_total']);
  final cupoDisponible = _doubleVal(tarjeta['cupo_disponible']);
  final deudaActual = (cupoTotal - cupoDisponible).clamp(0.0, double.infinity);

  var numAvances = 0;
  var montoAvances = 0.0;
  for (final c in compras) {
    if (c.containsKey('tarjeta_id') && _intVal(c['tarjeta_id']) != tId) continue;
    if (_intVal(c['es_avance']) == 1) {
      numAvances += 1;
      montoAvances += _doubleVal(c['monto_total']);
    }
  }

  var interesPagado = 0.0;
  var interesPendiente = 0.0;
  for (final q in cuotas) {
    if (q.containsKey('tarjeta_id') && _intVal(q['tarjeta_id']) != tId) continue;
    final interes = _doubleVal(q['valor_interes']);
    final estado = '${q['estado'] ?? ''}'.toUpperCase();
    if (estado == 'PAGADA') {
      interesPagado += interes;
    } else {
      interesPendiente += interes;
    }
  }

  return RadiografiaTarjeta(
    tarjetaId: tId,
    banco: '${tarjeta['banco'] ?? ''}',
    nombreTarjeta: '${tarjeta['nombre_tarjeta'] ?? ''}',
    cuotaManejoMensual: cuotaManejoMensual,
    cuotaManejoAnual: cuotaManejoAnual,
    interesPagado: interesPagado,
    interesPendiente: interesPendiente,
    numAvances: numAvances,
    montoAvances: montoAvances,
    deudaActual: deudaActual,
  );
}

/// Calcula la radiografía de todas las tarjetas activas.
List<RadiografiaTarjeta> calcularRadiografias({
  required List<Map<String, dynamic>> tarjetas,
  required List<Map<String, dynamic>> compras,
  required List<Map<String, dynamic>> cuotas,
}) {
  final comprasPorTarjeta = <int, List<Map<String, dynamic>>>{};
  for (final c in compras) {
    comprasPorTarjeta.putIfAbsent(_intVal(c['tarjeta_id']), () => []).add(c);
  }
  final cuotasPorTarjeta = <int, List<Map<String, dynamic>>>{};
  for (final q in cuotas) {
    cuotasPorTarjeta.putIfAbsent(_intVal(q['tarjeta_id']), () => []).add(q);
  }

  final out = <RadiografiaTarjeta>[];
  for (final t in tarjetas) {
    if (_intVal(t['activa'], 1) != 1) continue;
    final id = _intVal(t['id']);
    out.add(calcularRadiografiaTarjeta(
      tarjeta: t,
      compras: comprasPorTarjeta[id] ?? const [],
      cuotas: cuotasPorTarjeta[id] ?? const [],
    ));
  }
  return out;
}

/// Ordena las tarjetas activas según cuántos días de financiación sin interés
/// otorga una compra hecha en [hoy], usando [AmortizationCalculator.calcularPrimerPago]
/// para coincidir exactamente con `cuotas_amortizacion`.
///
/// Las tarjetas con cupo disponible (> 0) se priorizan sobre las que están en $0.
/// En empate de días se desempata por mayor cupo disponible, menor tasa mensual y menor id.
List<OpcionTarjetaHoy> rankearTarjetasParaHoy(
  List<Map<String, dynamic>> tarjetas, {
  required DateTime hoy,
}) {
  final y = hoy.year.toString().padLeft(4, '0');
  final m = hoy.month.toString().padLeft(2, '0');
  final d = hoy.day.toString().padLeft(2, '0');
  final hoyIso = '$y-$m-$d';
  final hoyUtc = DateTime.utc(hoy.year, hoy.month, hoy.day);

  final opciones = <OpcionTarjetaHoy>[];
  for (final t in tarjetas) {
    if (_intVal(t['activa'], 1) != 1) continue;
    final corte = _intVal(t['fecha_corte'], 1).clamp(1, 31);
    final pago = _intVal(t['fecha_pago'], 15).clamp(1, 31);
    final primerPago = AmortizationCalculator.calcularPrimerPago(hoyIso, corte, pago);
    final primerPagoUtc = DateTime.utc(primerPago.year, primerPago.month, primerPago.day);
    final dias = primerPagoUtc.difference(hoyUtc).inDays;

    opciones.add(OpcionTarjetaHoy(
      tarjetaId: _intVal(t['id']),
      banco: '${t['banco'] ?? ''}',
      nombreTarjeta: '${t['nombre_tarjeta'] ?? ''}',
      color: '${t['color'] ?? '#6366F1'}',
      fechaPrimerPago: primerPago,
      diasSinInteres: dias,
      cupoDisponible: _doubleVal(t['cupo_disponible']),
      cupoTotal: _doubleVal(t['cupo_total']),
      cuotaManejo: _doubleVal(t['cuota_manejo']),
      tasaInteresMensual: _doubleVal(t['tasa_interes_mensual']),
      fechaCorte: corte,
      fechaPago: pago,
    ));
  }

  opciones.sort((a, b) {
    if (a.tieneCupo != b.tieneCupo) return a.tieneCupo ? -1 : 1;
    final cmpDias = b.diasSinInteres.compareTo(a.diasSinInteres);
    if (cmpDias != 0) return cmpDias;
    final cmpCupo = b.cupoDisponible.compareTo(a.cupoDisponible);
    if (cmpCupo != 0) return cmpCupo;
    final cmpTasa = a.tasaInteresMensual.compareTo(b.tasaInteresMensual);
    if (cmpTasa != 0) return cmpTasa;
    return a.tarjetaId.compareTo(b.tarjetaId);
  });

  return opciones;
}
