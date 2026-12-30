/// Reconoce los avisos de «pagaste tu tarjeta de crédito».
///
/// Ese dinero sale de la cuenta pero no es un gasto nuevo: las compras ya se
/// cuentan como cuotas. Guardarlo como gasto lo contaba dos veces.
///
/// `NotificationListener.kt` usa las mismas palabras; si cambias una lista,
/// cambia la otra.
class PagoTarjeta {
  PagoTarjeta._();

  /// En pasado: el pago ya se hizo.
  static final RegExp _hecho = RegExp(
    r'pagaste\s+(?:tu|la)\s+tarjeta|recibimos\s+(?:tu|el|un)\s+pago.{0,60}tarjeta',
    caseSensitive: false,
    dotAll: true,
  );

  /// Puede ser un pago o el recordatorio de hacerlo («Tu pago de tarjeta de
  /// crédito vence mañana»): en ese caso todavía no ha salido dinero.
  static final RegExp _ambiguo = RegExp(
    r'pago\s+(?:de|a)\s+(?:(?:tu|la|su)\s+)?(?:tarjeta\s+de\s+cr[eé]dito|rappicard)',
    caseSensitive: false,
  );
  static final RegExp _recordatorio = RegExp(
    r'\bvence|vencimiento|recuerda|fecha\s+l[ií]mite|pr[oó]xim[ao]|pendiente|\bpaga\s',
    caseSensitive: false,
  );

  static bool esPago(String texto) =>
      _hecho.hasMatch(texto) || (_ambiguo.hasMatch(texto) && !_recordatorio.hasMatch(texto));

  /// Primer monto con `$` o COP. La puntuación que cierra la frase
  /// («$1.050,40. En…») no es parte del número.
  static double? leerMonto(String texto) {
    final m = RegExp(r'(?:\$|COP[\s$]*)\s*(\d[\d.,]*)', caseSensitive: false).firstMatch(texto);
    if (m == null) return null;
    final raw = m.group(1)!.replaceAll(RegExp(r'[.,]+$'), '');
    final dec = RegExp(r'[.,](\d{1,2})$').firstMatch(raw);
    final entero = (dec == null ? raw : raw.substring(0, dec.start)).replaceAll(RegExp(r'[.,]'), '');
    return double.tryParse(dec == null ? entero : '$entero.${dec.group(1)}');
  }

  /// A quién se le pagó, en «Pagaste $X a DESTINO desde…».
  static String? _destino(String texto) =>
      RegExp(r'pagaste\s+\S+\s+a\s+(.+?)(?:\s+desde|\s+el\s+\d|\.\s|$)', caseSensitive: false).firstMatch(texto)?.group(1);

  static bool _nombra(String texto, Object? banco) {
    final b = '${banco ?? ''}'.trim();
    return b.isNotEmpty &&
        RegExp('(^|[^a-z0-9])${RegExp.escape(b)}(\$|[^a-z0-9])', caseSensitive: false).hasMatch(texto);
  }

  /// Decide si [raw] es el pago de una tarjeta y, si se sabe, de cuál.
  ///
  /// Es pago si el aviso lo dice, o si se le pagó al banco de una de las
  /// [tarjetas] («Pagaste $X a NU COLOMBIA»).
  static ({bool esPago, Map<String, dynamic>? tarjeta}) detectar(
      Map<String, dynamic> raw, List<Map<String, dynamic>> tarjetas) {
    final texto = '${raw['titulo'] ?? ''} ${raw['cuerpo'] ?? ''}';
    if (raw['tipo_tarjeta'] == 'pago_tarjeta' || esPago(texto)) {
      final fuente = '$texto ${raw['app_label'] ?? ''}';
      final nombradas = [for (final t in tarjetas) if (_nombra(fuente, t['banco'])) t];
      return (
        esPago: true,
        tarjeta: nombradas.length == 1 ? nombradas.first : (tarjetas.length == 1 ? tarjetas.first : null),
      );
    }
    final destino = _destino(texto);
    if (destino == null) return (esPago: false, tarjeta: null);
    final t = [for (final t in tarjetas) if (_nombra(destino, t['banco'])) t].firstOrNull;
    return (esPago: t != null, tarjeta: t);
  }
}
