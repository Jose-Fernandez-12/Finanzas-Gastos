import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/amortization_calculator.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/database_service.dart';
import '../core/flujo_caja.dart';
import '../core/plan_meta.dart';
import '../core/reglas_mes.dart';
import '../models/suscripcion.dart';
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

  /// Gasto variable habitual por día (promedio móvil de los últimos 30 días).
  final double gastoDiario;

  /// Cobros esperados opcionales (`cuentas_cobrar`).
  final List<EventoFlujo> eventosCobros;

  /// Aportes previstos opcionales a metas de ahorro (`bolsillos_ahorro` vía `PlanMeta`).
  final List<EventoFlujo> eventosAhorros;

  const DatosFlujo({
    required this.saldo,
    required this.hayCuentas,
    required this.eventos,
    required this.nomina,
    this.ultimaNomina,
    required this.nominaSugerida,
    required this.gastoDiario,
    this.eventosCobros = const [],
    this.eventosAhorros = const [],
  });

  FlujoCaja calcular({
    bool conGastoDiario = false,
    bool incluirCobros = false,
    bool incluirAhorros = false,
    List<EventoFlujo> extra = const [],
  }) =>
      calcularFlujo(
        saldoInicial: saldo,
        eventos: [
          ...eventos,
          if (incluirCobros) ...eventosCobros,
          if (incluirAhorros) ...eventosAhorros,
          ...extra,
        ],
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
  double n(Object? v) => (v as num?)?.toDouble() ?? 0;

  final eventos = <EventoFlujo>[];

  // ── Entradas (excluye ingresos marcados como extraordinarios en nómina) ──
  final ingresos = await db.query("SELECT * FROM ingresos WHERE date(fecha) >= date('now', '-100 days') OR es_fijo = 1");
  final ingresosHabituales = [for (final i in ingresos) if (i['extraordinario'] != 1) i];
  final recibidos = [
    for (final i in ingresosHabituales)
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
  for (final i in ingresosHabituales.where((i) => i['es_fijo'] == 1)) {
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

  // ── Suscripciones (respetando fin de promo dentro de la ventana) ──
  final subs = await db.query(
    "SELECT s.*, t.nombre_tarjeta, t.fecha_corte, t.fecha_pago FROM suscripciones s "
    "LEFT JOIN tarjetas_credito t ON t.id = s.tarjeta_id AND t.activa = 1 WHERE s.activa = 1",
  );
  for (final s in subs) {
    final sub = Suscripcion.fromMap(s);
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
      final montoFecha = sub.montoEnFecha(f);
      final finPromoAplicado = sub.montoFuturo != null && montoFecha != sub.monto;
      final baseNombre = conTarjeta ? '${s['nombre']} (${s['nombre_tarjeta']})' : '${s['nombre']}';
      eventos.add(EventoFlujo(
        fecha: sale,
        nombre: finPromoAplicado ? '$baseNombre · fin promo' : baseNombre,
        monto: -montoFecha,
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

  // ── Cobros esperados opcionales (cuentas por cobrar) ────────
  final eventosCobros = <EventoFlujo>[];
  final porCobrar = await db.query(
    "SELECT nombre_deudor, monto_total, saldo_pendiente, num_cuotas, valor_cuota, "
    "fecha_primer_vencimiento, periodicidad FROM cuentas_cobrar "
    "WHERE estado IN ('AL_DIA', 'MORA') AND saldo_pendiente > 0.005",
  );
  for (final c in porCobrar) {
    final saldoPendiente = n(c['saldo_pendiente']);
    final numCuotas = math.max(1, (c['num_cuotas'] as num?)?.toInt() ?? 1);
    final valorCuotaRaw = (c['valor_cuota'] as num?)?.toDouble();
    final cuotaBase = (valorCuotaRaw != null && valorCuotaRaw > 0) ? valorCuotaRaw : n(c['monto_total']) / numCuotas;
    if (cuotaBase <= 0) continue;
    final primera = DateTime.tryParse('${c['fecha_primer_vencimiento'] ?? ''}') ?? hoy;
    var restante = saldoPendiente;
    for (final f in fechasPeriodicas(primera, c['periodicidad'] as String?, hoy, fin)) {
      if (restante <= 0.005) break;
      final monto = math.min(cuotaBase, restante);
      eventosCobros.add(EventoFlujo(
        fecha: f,
        nombre: 'Cobro ${c['nombre_deudor']}',
        monto: monto,
        tipo: TipoFlujo.cobro,
      ));
      restante -= monto;
    }
  }

  // ── Metas de ahorro opcionales (bolsillos vía PlanMeta) ─────
  final eventosAhorros = <EventoFlujo>[];
  final bolsillos = await db.query('SELECT * FROM bolsillos_ahorro WHERE activo = 1');
  for (final b in bolsillos) {
    final metaMonto = n(b['meta_monto']);
    final actual = n(b['monto_actual']);
    final faltan = metaMonto - actual;
    if (metaMonto > 0 && faltan <= 0.005) continue;
    final frec = '${b['frecuencia_cuota'] ?? 'Mensual'}';
    var cuota = n(b['cuota_monto']);
    final fechaMeta = DateTime.tryParse('${b['fecha_meta'] ?? ''}');
    if (cuota <= 0 && fechaMeta != null && faltan > 0) {
      cuota = PlanMeta.cuotaNecesaria(faltan: faltan, fechaMeta: fechaMeta, frecuencia: frec, hoy: hoy);
    }
    if (cuota <= 0) continue;
    var restante = metaMonto > 0 ? faltan : double.infinity;
    for (final f in fechasAhorroMeta(frec, hoy, fin)) {
      if (restante <= 0.005) break;
      final aporte = metaMonto > 0 ? math.min(cuota, restante) : cuota;
      eventosAhorros.add(EventoFlujo(
        fecha: f,
        nombre: 'Ahorro ${b['nombre']}',
        monto: -aporte,
        tipo: TipoFlujo.ahorro,
      ));
      restante -= aporte;
    }
  }

  // ── Gasto variable habitual: promedio móvil últimos 30 días ─
  final gastosVarRows = await db.query(
    "SELECT monto, es_fijo, extraordinario, notas, nombre, fecha_ultimo_pago, creado_en "
    "FROM gastos_fijos "
    "WHERE activo = 1 AND es_fijo = 0 AND nombre NOT LIKE 'Cuota TC:%' "
    "AND NOT ${ReglasMes.conTarjeta()}",
  );
  final inicioVar = DateTime(hoy.year, hoy.month, hoy.day - 29);
  final enVentana = <({Map<String, dynamic> row, DateTime fecha})>[];
  for (final g in gastosVarRows) {
    var fechaRaw = '${g['fecha_ultimo_pago'] ?? ''}'.trim();
    if (fechaRaw.isEmpty) fechaRaw = '${g['creado_en'] ?? ''}'.trim();
    final f = DateTime.tryParse(fechaRaw.replaceFirst(' ', 'T'));
    if (f == null) continue;
    final d = soloDia(f);
    if (d.isBefore(inicioVar) || d.isAfter(hoy)) continue;
    enVentana.add((row: g, fecha: d));
  }
  final varTotal = enVentana.fold<double>(0, (a, e) => a + n(e.row['monto']));
  final registrosVar = <GastoVariableRegistro>[
    for (final e in enVentana)
      (
        fecha: e.fecha,
        monto: n(e.row['monto']),
        esFijo: e.row['es_fijo'] == 1,
        esCuotaTC: '${e.row['nombre']}'.startsWith('Cuota TC:'),
        esExtraordinario: esGastoExtraordinario(
          marca: e.row['extraordinario'] as int?,
          esFijo: e.row['es_fijo'] == 1,
          monto: n(e.row['monto']),
          totalMes: varTotal,
          cantidadMes: enVentana.length,
        ),
      ),
  ];
  final gastoDiario = calcularGastoDiarioMovil(registrosVar, hoy: hoy, ventanaDias: 30);

  // Quincena sugerida: el salario habitual más bajo reciente que no sea muy
  // inferior al mayor (excluye ingresos marcados extraordinarios).
  final salarios = [
    for (final i in ingresosHabituales)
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
    gastoDiario: gastoDiario,
    eventosCobros: eventosCobros,
    eventosAhorros: eventosAhorros,
  );
});
