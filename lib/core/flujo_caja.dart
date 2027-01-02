import 'dart:math' as math;

enum TipoFlujo { ingreso, cuota, suscripcion, gastoFijo, cobro, ahorro }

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

typedef PagoRecibido = ({DateTime fecha, double monto});

/// Días que un pago de nómina puede adelantarse o atrasarse.
const margenNomina = 5;

/// Cruza los días de pago con lo que entró de verdad. [minimo] es lo que se
/// recibe seguro: el pago real puede ser mucho mayor (turnos, recargos, horas
/// extra) y ya está en el saldo, así que solo se prevén los que faltan.
///
/// Un pago cuenta como nómina si llega a [margenNomina] días o menos del día
/// previsto y es al menos el 60 % de [minimo]; cada uno cubre un solo día de pago.
/// [pendientes] incluye los atrasados que aún están dentro del margen.
({List<DateTime> pendientes, PagoRecibido? ultimo}) cruzarNomina({
  required List<int> dias,
  required double minimo,
  required List<PagoRecibido> recibidos,
  required DateTime hoy,
  required DateTime hasta,
}) {
  final inicio = soloDia(hoy);
  int distancia(DateTime a, DateTime b) =>
      DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays.abs();

  // Se empieza un mes atrás para que un pago viejo no cubra el siguiente.
  final desde = DateTime(inicio.year, inicio.month, inicio.day - 31);
  final fechas = {for (final d in dias) ...fechasMensuales(d, desde, hasta)}.toList()..sort();
  final libres = [for (final r in recibidos) if (r.monto >= minimo * 0.6) r];
  final pendientes = <DateTime>[];
  PagoRecibido? ultimo;
  for (final f in fechas) {
    final cerca = [for (final r in libres) if (distancia(f, r.fecha) <= margenNomina) r]
      ..sort((a, b) => distancia(f, a.fecha).compareTo(distancia(f, b.fecha)));
    if (cerca.isNotEmpty) {
      ultimo = cerca.first;
      libres.remove(ultimo);
    } else if (!f.isBefore(inicio) || distancia(f, inicio) <= margenNomina) {
      pendientes.add(f);
    }
  }
  return (pendientes: pendientes, ultimo: ultimo);
}

/// Gasto variable registrado para el promedio móvil de 30 días.
typedef GastoVariableRegistro = ({
  DateTime fecha,
  double monto,
  bool esFijo,
  bool esCuotaTC,
  bool esExtraordinario,
});

/// Promedio diario móvil de gastos variables habituales en los últimos [ventanaDias]
/// días (excluye fijos, cuotas de tarjeta y extraordinarios). Devuelve `0` si no hay datos.
double calcularGastoDiarioMovil(
  List<GastoVariableRegistro> gastos, {
  required DateTime hoy,
  int ventanaDias = 30,
}) {
  final fin = soloDia(hoy);
  final inicio = DateTime(fin.year, fin.month, fin.day - (ventanaDias - 1));
  double total = 0;
  DateTime? masAntigua;
  for (final g in gastos) {
    if (g.esFijo || g.esCuotaTC || g.esExtraordinario || g.monto <= 0) continue;
    final f = soloDia(g.fecha);
    if (f.isBefore(inicio) || f.isAfter(fin)) continue;
    total += g.monto;
    if (masAntigua == null || f.isBefore(masAntigua)) masAntigua = f;
  }
  if (masAntigua == null || total <= 0) return 0;
  final span = DateTime.utc(fin.year, fin.month, fin.day)
          .difference(DateTime.utc(masAntigua.year, masAntigua.month, masAntigua.day))
          .inDays +
      1;
  final divisor = math.max(1, math.min(ventanaDias, span));
  return total / divisor;
}

/// Fechas de una obligación/cobro periódico entre [desde] y [hasta] (inclusive),
/// partiendo de [primera]. Soporta `SEMANAL`, `QUINCENAL` y `MENSUAL`.
List<DateTime> fechasPeriodicas(
  DateTime primera,
  String? periodicidad,
  DateTime desde,
  DateTime hasta, {
  int maxOcurrencias = 120,
}) {
  final p = (periodicidad ?? 'MENSUAL').toUpperCase().trim();
  final d0 = soloDia(primera);
  final lo = soloDia(desde);
  final hi = soloDia(hasta);
  final out = <DateTime>[];
  for (var k = 0; k < maxOcurrencias; k++) {
    final DateTime f = switch (p) {
      'SEMANAL' => DateTime(d0.year, d0.month, d0.day + k * 7),
      'QUINCENAL' => DateTime(d0.year, d0.month, d0.day + k * 15),
      _ => diaDelMes(d0.year, d0.month + k, d0.day),
    };
    if (f.isAfter(hi)) break;
    if (!f.isBefore(lo)) out.add(f);
  }
  return out;
}

/// Aportes futuros de una meta de ahorro entre `(hoy, hasta]` alineados con `PlanMeta`:
/// semanal cada 7 días, quincenal días 15 y último de mes, mensual último de mes.
List<DateTime> fechasAhorroMeta(String frecuencia, DateTime hoy, DateTime hasta) {
  final h = soloDia(hoy);
  final hi = soloDia(hasta);
  final frec = frecuencia.trim();
  if (frec == 'Semanal') {
    return [
      for (var f = DateTime(h.year, h.month, h.day + 7);
          !f.isAfter(hi);
          f = DateTime(f.year, f.month, f.day + 7))
        f,
    ];
  }
  final out = <DateTime>[];
  for (var m = DateTime(h.year, h.month); !m.isAfter(hi); m = DateTime(m.year, m.month + 1)) {
    final dias = [
      if (frec == 'Quincenal') DateTime(m.year, m.month, 15),
      DateTime(m.year, m.month + 1, 0),
    ];
    for (final d in dias) {
      if (d.isAfter(h) && !d.isAfter(hi)) out.add(d);
    }
  }
  return out;
}

/// Simulación puntual *"¿Qué pasa si...?"* superpuesta al flujo de caja.
class EscenarioWhatIf {
  final double monto;
  final int diaOffset;
  final bool esAbonoTarjeta;

  const EscenarioWhatIf({
    required this.monto,
    required this.diaOffset,
    this.esAbonoTarjeta = false,
  });

  bool get activo => monto > 0;

  EventoFlujo aEvento(DateTime hoy) {
    final base = soloDia(hoy);
    return EventoFlujo(
      fecha: DateTime(base.year, base.month, base.day + diaOffset),
      nombre: esAbonoTarjeta ? '¿Qué pasa si? Abono extra TC' : '¿Qué pasa si? Gasto puntual',
      monto: -monto.abs(),
      tipo: esAbonoTarjeta ? TipoFlujo.cuota : TipoFlujo.gastoFijo,
    );
  }
}
