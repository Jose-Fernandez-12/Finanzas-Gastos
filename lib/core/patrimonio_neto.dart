/// Patrimonio neto real (puro, sin base de datos).
///
/// - **Líquido neto** = cuentas + ahorros − deuda de tarjetas.
/// - **Total con cartera** = líquido neto + lo que te deben (por cobrar).
///
/// La evolución mensual se reconstruye **hacia atrás** desde los saldos de hoy:
/// el valor de un componente al cierre de un mes es el de hoy menos todo lo que
/// le cambió después de ese cierre. Cada componente usa solo su propio libro
/// (movimientos de cuenta, aportes, abonos de deudores, compras y cuotas de
/// tarjeta), así que una transferencia entre cuentas propias, un aporte a una
/// meta o el cobro a un deudor no se cuentan dos veces: se anulan entre sí.
library;

/// Cambio con signo que sufrió un componente en [fecha].
typedef CambioPatrimonio = ({DateTime fecha, double delta});

/// Tipos de `movimientos_cuenta` que suman saldo (el resto resta).
const tiposMovimientoQueSuman = {'INGRESO', 'TRANSFER_IN', 'AJUSTE'};

/// Delta firmado de un movimiento de cuenta (mismo criterio que `CuentasDao.cuentasConSaldo`).
double deltaMovimientoCuenta(String tipo, double monto) =>
    tiposMovimientoQueSuman.contains(tipo) ? monto : -monto;

/// Fecha de un texto de la base (`yyyy-MM-dd` o ISO con hora). Null si no se entiende.
DateTime? fechaDe(Object? v) => v == null ? null : DateTime.tryParse('$v'.trim().replaceFirst(' ', 'T'));

class ComponentesPatrimonio {
  final double cuentas;
  final double ahorros;
  final double deudaTarjetas;
  final double porCobrar;

  const ComponentesPatrimonio({
    required this.cuentas,
    required this.ahorros,
    required this.deudaTarjetas,
    required this.porCobrar,
  });

  static const cero = ComponentesPatrimonio(cuentas: 0, ahorros: 0, deudaTarjetas: 0, porCobrar: 0);

  /// Lo que tienes de verdad: cuentas + ahorros − deuda de tarjetas.
  double get liquidoNeto => cuentas + ahorros - deudaTarjetas;

  /// Líquido neto + lo que te deben.
  double get totalConCartera => liquidoNeto + porCobrar;

  /// Activos (sin restar la deuda).
  double get activos => cuentas + ahorros + porCobrar;
}

class PuntoPatrimonio {
  /// Primer día del mes al que corresponde el cierre.
  final DateTime mes;
  final ComponentesPatrimonio valores;
  const PuntoPatrimonio(this.mes, this.valores);

  /// 'yyyy-MM'.
  String get clave => '${mes.year.toString().padLeft(4, '0')}-${mes.month.toString().padLeft(2, '0')}';
}

class PatrimonioNeto {
  PatrimonioNeto._();

  /// Suma de los deltas ocurridos desde [desde] (inclusive) en adelante.
  static double _desde(List<CambioPatrimonio> cambios, DateTime desde) {
    var s = 0.0;
    for (final c in cambios) {
      if (!c.fecha.isBefore(desde)) s += c.delta;
    }
    return s;
  }

  /// Valores al cierre del mes de [mes] (último instante del mes), partiendo de [hoy].
  ///
  /// - cuentas(fin) = hoy − Σ movimientos firmados posteriores
  /// - ahorros(fin) = hoy − Σ aportes posteriores
  /// - porCobrar(fin) = hoy − Σ deltas posteriores (abono = −monto, préstamo nuevo = +monto_total)
  /// - deudaTarjetas(fin) = hoy − Σ deltas posteriores (compra = +monto_total, capital pagado = −capital)
  static ComponentesPatrimonio alCierre({
    required DateTime mes,
    required ComponentesPatrimonio hoy,
    List<CambioPatrimonio> cuentas = const [],
    List<CambioPatrimonio> ahorros = const [],
    List<CambioPatrimonio> porCobrar = const [],
    List<CambioPatrimonio> deudaTarjetas = const [],
  }) {
    final siguiente = DateTime(mes.year, mes.month + 1);
    double noNeg(double v) => v < 0.005 ? 0 : v;
    return ComponentesPatrimonio(
      cuentas: hoy.cuentas - _desde(cuentas, siguiente),
      ahorros: noNeg(hoy.ahorros - _desde(ahorros, siguiente)),
      porCobrar: noNeg(hoy.porCobrar - _desde(porCobrar, siguiente)),
      deudaTarjetas: noNeg(hoy.deudaTarjetas - _desde(deudaTarjetas, siguiente)),
    );
  }

  /// Serie de [meses] cierres mensuales que termina en el mes de [ahora]
  /// (ese último punto es el saldo de hoy). Orden cronológico.
  static List<PuntoPatrimonio> serieMensual({
    required ComponentesPatrimonio hoy,
    required DateTime ahora,
    int meses = 12,
    List<CambioPatrimonio> cuentas = const [],
    List<CambioPatrimonio> ahorros = const [],
    List<CambioPatrimonio> porCobrar = const [],
    List<CambioPatrimonio> deudaTarjetas = const [],
  }) {
    final n = meses < 1 ? 1 : meses;
    return [
      for (var i = n - 1; i >= 0; i--)
        if (DateTime(ahora.year, ahora.month - i) case final m)
          PuntoPatrimonio(
            m,
            i == 0
                ? hoy
                : alCierre(
                    mes: m,
                    hoy: hoy,
                    cuentas: cuentas,
                    ahorros: ahorros,
                    porCobrar: porCobrar,
                    deudaTarjetas: deudaTarjetas,
                  ),
          ),
    ];
  }

  /// Serie recortada desde el primer mes con algún dato (para no dibujar meses
  /// vacíos antes de empezar a usar la app). Siempre deja al menos 2 puntos.
  static List<PuntoPatrimonio> recortarInicioVacio(List<PuntoPatrimonio> serie) {
    var i = 0;
    while (i < serie.length - 2) {
      final v = serie[i].valores;
      if (v.cuentas.abs() > 0.5 || v.ahorros > 0.5 || v.porCobrar > 0.5 || v.deudaTarjetas > 0.5) break;
      i++;
    }
    return serie.sublist(i);
  }

  /// Variación del líquido neto entre el penúltimo y el último punto.
  static double variacionUltimoMes(List<PuntoPatrimonio> serie) =>
      serie.length < 2 ? 0 : serie.last.valores.liquidoNeto - serie[serie.length - 2].valores.liquidoNeto;
}
