/// Reglas para no registrar como gasto lo que no lo es: pagos rechazados y la
/// misma compra avisada dos veces.
///
/// `NotificationListener.kt` aplica las mismas palabras al recibir el aviso; aquí
/// se repiten para limpiar pendientes viejos y encontrar gastos ya guardados.
/// Si cambias la lista, cámbiala en los dos sitios.
class FiltroMovimientos {
  FiltroMovimientos._();

  static final RegExp _rechazo = RegExp(
    r'faltan\s+fondos|fondos\s+insuficientes|saldo\s+insuficiente|cupo\s+insuficiente|sin\s+fondos'
    r'|no\s+ten[ií]as?\s+(?:saldo|fondos|cupo)|no\s+tienes\s+(?:saldo|fondos|cupo)'
    r'|rechazad[ao]|rechaz[oó]|declinad[ao]|denegad[ao]|fallid[ao]|no\s+(?:fue\s+)?exitos[ao]|no\s+aprobad[ao]'
    r'|no\s+(?:se\s+)?pud(?:o|imos)\s+(?:realizar|procesar|completar|hacer|cobrar|efectuar)'
    r'|no\s+fue\s+posible|int[eé]ntalo\s+de\s+nuevo|vuelve\s+a\s+intentar',
    caseSensitive: false,
  );

  /// El aviso dice que el pago NO se hizo.
  static bool esPagoRechazado(String texto) => _rechazo.hasMatch(texto);

  /// Dos avisos automáticos del mismo comercio y monto en menos de este tiempo
  /// se consideran la misma compra.
  static const ventanaRepetido = Duration(minutes: 3);

  static String _norma(Object? s) => (s ?? '').toString().trim().toLowerCase();

  /// Gastos ya guardados que probablemente sobran, del más reciente al más viejo.
  /// Solo mira los auto-detectados: lo que escribe el usuario no se cuestiona.
  /// [gastos] son filas de `gastos_fijos` activas; [revisados], ids ya confirmados.
  static List<GastoSospechoso> sospechosos(List<Map<String, dynamic>> gastos, {Set<int> revisados = const {}}) {
    final auto = [
      for (final g in gastos)
        if (_norma(g['notas']).startsWith('auto-detectado')) g,
    ]..sort((a, b) => (a['id'] as int).compareTo(b['id'] as int));

    final res = <GastoSospechoso>[];
    final vistos = <Map<String, dynamic>>[];
    for (final g in auto) {
      if (esPagoRechazado(_norma(g['nombre']))) {
        res.add(GastoSospechoso(g, MotivoSospecha.rechazado));
        continue; // un rechazado no sirve de original para buscar repetidos
      }
      final t = DateTime.tryParse('${g['creado_en']}');
      final repetido = t != null &&
          vistos.any((v) {
            final tv = DateTime.tryParse('${v['creado_en']}');
            return tv != null &&
                _norma(v['nombre']) == _norma(g['nombre']) &&
                ((v['monto'] as num) - (g['monto'] as num)).abs() < 0.5 &&
                t.difference(tv).abs() <= ventanaRepetido;
          });
      if (repetido) res.add(GastoSospechoso(g, MotivoSospecha.repetido));
      vistos.add(g);
    }
    return [for (final s in res.reversed) if (!revisados.contains(s.id)) s];
  }
}

enum MotivoSospecha {
  rechazado('Parece un pago rechazado: el dinero no salió'),
  repetido('Parece repetido: mismo comercio y monto con minutos de diferencia');

  final String texto;
  const MotivoSospecha(this.texto);
}

class GastoSospechoso {
  final Map<String, dynamic> gasto;
  final MotivoSospecha motivo;
  const GastoSospechoso(this.gasto, this.motivo);

  int get id => gasto['id'] as int;
  String get nombre => '${gasto['nombre']}';
  double get monto => (gasto['monto'] as num).toDouble();
}
