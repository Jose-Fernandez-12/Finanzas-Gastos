import 'dart:math' as math;

enum TipoFlujo { ingreso, cuota, suscripcion, gastoFijo }

/// Un movimiento previsto. [monto] lleva signo: negativo si sale dinero.
class EventoFlujo {
  final DateTime fecha;
  final String nombre;
  final double monto;
  final TipoFlujo tipo;
  const EventoFlujo({required this.fecha, required this.nombre, required this.monto, required this.tipo});
}

class DiaFlujo {
  final DateTime fecha;
  final double saldo; // al cerrar el día
  final List<EventoFlujo> eventos;
  const DiaFlujo(this.fecha, this.saldo, this.eventos);
}

/// Saldo previsto día a día.
class FlujoCaja {
  final double saldoInicial;
  final List<DiaFlujo> dias; // el primero es hoy
  const FlujoCaja(this.saldoInicial, this.dias);

  /// Primer día en que el saldo no alcanza (null si siempre alcanza).
  DiaFlujo? get primerFaltante {
    for (final d in dias) {
      if (d.saldo < -0.5) return d;
    }
    return null;
  }

  /// El día con el saldo más bajo.
  DiaFlujo get minimo => dias.reduce((a, b) => b.saldo < a.saldo ? b : a);

  Iterable<EventoFlujo> get eventos => dias.expand((d) => d.eventos);
}

DateTime soloDia(DateTime d) => DateTime(d.year, d.month, d.day);

/// Día [dia] del mes, sin pasarse al siguiente (31 en febrero = 28 o 29).
DateTime diaDelMes(int anio, int mes, int dia) {
  final ultimo = DateTime(anio, mes + 1, 0).day;
  return DateTime(anio, mes, math.min(math.max(1, dia), ultimo));
}

/// Todas las fechas «día [dia] de cada mes» entre [desde] y [hasta], incluidas.
List<DateTime> fechasMensuales(int dia, DateTime desde, DateTime hasta) => [
      for (var m = DateTime(desde.year, desde.month); !m.isAfter(hasta); m = DateTime(m.year, m.month + 1))
        if (diaDelMes(m.year, m.month, dia) case final f when !f.isBefore(desde) && !f.isAfter(hasta)) f,
    ];

/// Proyecta el saldo. Lo que ya venció y sigue pendiente se paga hoy.
/// [gastoDiario] descuenta el gasto del día a día desde mañana.
FlujoCaja calcularFlujo({
  required double saldoInicial,
  required List<EventoFlujo> eventos,
  required DateTime hoy,
  int dias = 60,
  double gastoDiario = 0,
}) {
  final inicio = soloDia(hoy);
  final porDia = <DateTime, List<EventoFlujo>>{};
  for (final e in eventos) {
    final f = soloDia(e.fecha);
    porDia.putIfAbsent(f.isBefore(inicio) ? inicio : f, () => []).add(e);
  }
  var saldo = saldoInicial;
  final res = <DiaFlujo>[];
  for (var i = 0; i <= dias; i++) {
    final f = DateTime(inicio.year, inicio.month, inicio.day + i);
    final evs = porDia[f] ?? const <EventoFlujo>[];
    saldo += evs.fold<double>(0, (a, e) => a + e.monto) - (i == 0 ? 0 : gastoDiario);
    res.add(DiaFlujo(f, saldo, evs));
  }
  return FlujoCaja(saldoInicial, res);
}

/// ¿El ingreso esperado de [fecha] ya llegó? Sí, si hay uno parecido (60 % del
/// monto o más) registrado en los 5 días anteriores.
bool ingresoYaLlego(DateTime fecha, double esperado, List<({DateTime fecha, double monto})> recibidos) =>
    recibidos.any((r) {
      final d = soloDia(fecha).difference(soloDia(r.fecha)).inHours / 24;
      return d >= 0 && d <= 5.5 && r.monto >= esperado * 0.6;
    });
