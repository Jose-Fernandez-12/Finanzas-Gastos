import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/amortization_calculator.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/database_service.dart';
import '../core/flujo_caja.dart';
import '../core/formatters.dart';
import '../core/resumen_mensual.dart';
import 'datos_version_provider.dart';

const diasFlujo = 60;

/// Un pago de nómina previsto: al menos [monto] cada mes el día [dia].
class IngresoEsperado {
  final String nombre;
  final double monto;
  final int dia;
  const IngresoEsperado(this.nombre, this.monto, this.dia);
}

class DatosFlujo {
  final double saldo;
  final bool hayCuentas;
  final List<EventoFlujo> eventos;
  final List<IngresoEsperado> nomina;

  /// Último pago real que reemplazó a uno previsto (null si no hay).
  final PagoRecibido? ultimaNomina;

  /// Monto de quincena que proponemos según los salarios ya registrados (0 si no hay).
  final double nominaSugerida;

  /// Gasto variable habitual por día (sin fijos ni extraordinarios).
  final double gastoDiario;
  const DatosFlujo({
    required this.saldo,
    required this.hayCuentas,
    required this.eventos,
    required this.nomina,
    this.ultimaNomina,
    required this.nominaSugerida,
    required this.gastoDiario,
  });

  FlujoCaja calcular({bool conGastoDiario = false}) => calcularFlujo(
        saldoInicial: saldo,
        eventos: eventos,
        hoy: DateTime.now(),
        dias: diasFlujo,
        gastoDiario: conGastoDiario ? gastoDiario : 0,
      );
}

class IngresosEsperadosDao {
  static final _db = DatabaseService.instance;

  static Future<List<IngresoEsperado>> lista() async => [
        for (final r in await _db.query('SELECT * FROM ingresos_esperados ORDER BY dia'))
          IngresoEsperado('${r['nombre']}', (r['monto'] as num).toDouble(), r['dia'] as int),
      ];

  /// Sustituye la nómina: el mismo [monto] en cada uno de los [dias] del mes.
  static Future<void> guardarNomina(double monto, List<int> dias) => _db.transaction((txn) async {
        await txn.delete('ingresos_esperados');
        for (final d in dias.toSet()) {
          await txn.insert('ingresos_esperados', {'nombre': 'Nómina', 'monto': monto, 'dia': d});
        }
      });
}

/// Lee el saldo de las cuentas y todo lo que se sabe que entra o sale en los
/// próximos 60 días (SOLO LECTURA).
final flujoCajaProvider = FutureProvider.autoDispose<DatosFlujo>((ref) async {
  ref.watch(datosVersionProvider);
  final db = DatabaseService.instance;
  final hoy = soloDia(DateTime.now());
  final fin = DateTime(hoy.year, hoy.month, hoy.day + diasFlujo);
  final mes = mesActual();
  double n(Object? v) => (v as num?)?.toDouble() ?? 0;

  final eventos = <EventoFlujo>[];

  // ── Entradas ────────────────────────────────────────────────
  final ingresos = await db.query("SELECT * FROM ingresos WHERE date(fecha) >= date('now', '-100 days') OR es_fijo = 1");
  final recibidos = [
    for (final i in ingresos)
      if (DateTime.tryParse('${i['fecha']}') case final f? when !soloDia(f).isAfter(hoy)) (fecha: f, monto: n(i['monto'])),
  ];
  final nomina = await IngresosEsperadosDao.lista();
  PagoRecibido? ultimaNomina;
  if (nomina.isNotEmpty) {
    // guardarNomina pone el mismo monto en todos los días.
    final minimo = nomina.first.monto;
    final cruce = cruzarNomina(
        dias: [for (final e in nomina) e.dia], minimo: minimo, recibidos: recibidos, hoy: hoy, hasta: fin);
    ultimaNomina = cruce.ultimo;
    for (final f in cruce.pendientes) {
      eventos.add(EventoFlujo(
          fecha: f,
          nombre: f.isBefore(hoy) ? 'Nómina por llegar' : '${nomina.first.nombre} (mínimo)',
          monto: minimo,
          tipo: TipoFlujo.ingreso));
    }
  }
  for (final i in ingresos.where((i) => i['es_fijo'] == 1)) {
    final f0 = DateTime.tryParse('${i['fecha']}');
    if (f0 == null) continue;
    for (final f in fechasMensuales(f0.day, hoy, fin)) {
      if (!f.isAfter(hoy) || f.isBefore(soloDia(f0))) continue; // el de hoy ya está en el saldo
      eventos.add(EventoFlujo(fecha: f, nombre: '${i['descripcion']}', monto: n(i['monto']), tipo: TipoFlujo.ingreso));
    }
  }

  // ── Cuotas de tarjeta: una salida por tarjeta y día ─────────
  final cuotas = await db.query(
    "SELECT date(q.fecha_vencimiento) AS fecha, t.nombre_tarjeta, SUM(q.valor_cuota) AS total "
    "FROM cuotas_amortizacion q JOIN tarjetas_credito t ON t.id = q.tarjeta_id "
    "WHERE t.activa = 1 AND UPPER(q.estado) <> 'PAGADA' AND date(q.fecha_vencimiento) <= ? "
    "GROUP BY 1, t.id ORDER BY 1",
    [fin.toIso8601String().substring(0, 10)],
  );
  for (final q in cuotas) {
    eventos.add(EventoFlujo(
        fecha: DateTime.parse('${q['fecha']}'), nombre: 'Pago ${q['nombre_tarjeta']}', monto: -n(q['total']), tipo: TipoFlujo.cuota));
  }

  // ── Suscripciones ───────────────────────────────────────────
  final subs = await db.query(
    "SELECT s.*, t.nombre_tarjeta, t.fecha_corte, t.fecha_pago FROM suscripciones s "
    "LEFT JOIN tarjetas_credito t ON t.id = s.tarjeta_id AND t.activa = 1 WHERE s.activa = 1",
  );
  for (final s in subs) {
    final monto = n(s['monto']);
    final ultimo = DateTime.tryParse('${s['fecha_ultimo_cobro']}');
    final cobros = switch (s['frecuencia']) {
      'Anual' => [
          if (ultimo != null) DateTime(ultimo.year + 1, ultimo.month, ultimo.day),
        ],
      'Semanal' => [
          for (var f = DateTime((ultimo ?? hoy).year, (ultimo ?? hoy).month, (ultimo ?? hoy).day + 7);
              !f.isAfter(fin);
              f = DateTime(f.year, f.month, f.day + 7))
            f,
        ],
      // Desde el día 1: con tarjeta, un cobro de este mes sin registrar también
      // llegará en el extracto.
      _ => fechasMensuales(s['dia_cobro'] as int? ?? 1, DateTime(hoy.year, hoy.month), fin),
    };
    for (final f in cobros) {
      // Con tarjeta el dinero sale cuando se paga ese extracto, no al cobrar.
      final conTarjeta = s['tarjeta_id'] != null && s['fecha_corte'] != null;
      final desde = conTarjeta ? soloDia(DateTime.tryParse('${s['creado_en']}') ?? hoy) : hoy;
      if (f.isAfter(fin) || (f.isBefore(hoy) && f.isBefore(desde))) continue;
      final yaCobrada = ultimo != null &&
          (!f.isAfter(ultimo) || (s['frecuencia'] == 'Mensual' && f.year == ultimo.year && f.month == ultimo.month));
      if (yaCobrada) continue;
      final sale = conTarjeta
          ? AmortizationCalculator.calcularPrimerPago(
              f.toIso8601String().substring(0, 10), (s['fecha_corte'] as num).toInt(), (s['fecha_pago'] as num).toInt())
          : f;
      if (sale.isAfter(fin)) continue;
      eventos.add(EventoFlujo(
        fecha: sale,
        nombre: conTarjeta ? '${s['nombre']} (${s['nombre_tarjeta']})' : '${s['nombre']}',
        monto: -monto,
        tipo: TipoFlujo.suscripcion,
      ));
    }
  }

  // ── Gastos fijos del mes sin pagar y los de los meses siguientes ──
  final fijos = await db.query("SELECT * FROM gastos_fijos WHERE activo = 1 AND es_fijo = 1 AND nombre NOT LIKE 'Cuota TC:%'");
  for (final g in fijos) {
    final inicio = '${g['mes_referencia'] ?? ''}';
    final pagadoEn = '${g['fecha_ultimo_pago'] ?? ''}';
    for (final f in fechasMensuales(g['dia_pago'] as int? ?? 1, DateTime(hoy.year, hoy.month), fin)) {
      final m = f.toIso8601String().substring(0, 7);
      if (m.compareTo(inicio) < 0 || pagadoEn.startsWith(m)) continue;
      eventos.add(EventoFlujo(fecha: f, nombre: '${g['nombre']}', monto: -n(g['monto']), tipo: TipoFlujo.gastoFijo));
    }
  }

  // ── Gasto variable habitual por día ─────────────────────────
  final gastos = await ResumenMensual.instance.gastosDelMes(mes);
  final variable = gastos.habituales.where((g) => g['es_fijo'] != 1).fold<double>(0, (a, g) => a + n(g['monto']));

  // Quincena sugerida: el salario más bajo de los recientes que no sea muy
  // inferior al mayor (el mayor puede traer prima o atrasos).
  final salarios = [
    for (final i in ingresos)
      if (i['categoria_id'] == 1 && i['es_fijo'] != 1) n(i['monto']),
  ]..sort();
  final sugerida = salarios.isEmpty ? 0.0 : salarios.firstWhere((s) => s >= salarios.last * 0.4);

  final cuentas = await CuentasDao.cuentasConSaldo();
  return DatosFlujo(
    saldo: cuentas.fold(0, (a, c) => a + n(c['saldo'])),
    hayCuentas: cuentas.isNotEmpty,
    eventos: eventos,
    nomina: nomina,
    ultimaNomina: ultimaNomina,
    nominaSugerida: sugerida,
    gastoDiario: variable / hoy.day,
  );
});
