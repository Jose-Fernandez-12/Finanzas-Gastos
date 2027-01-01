import 'dart:math' as math;

import 'formatters.dart';
import 'plan_meta.dart';

/// Categoría de hallazgo determinístico en Inicio.
enum TipoInsight {
  facturaAlta,
  tcSinUsoManejo,
  porAclarar,
  suscripcionPendiente,
  metaSobrecuota,
}

/// Próxima factura estimada de una tarjeta (mes más próximo con cuotas pendientes).
typedef FacturaTarjetaProxima = ({
  int tarjetaId,
  String nombreTarjeta,
  String mes,
  double total,
});

/// Hallazgo accionable y determinístico que enlaza directo a su pantalla de acción.
class InsightAccionable {
  final String id;
  final TipoInsight tipo;

  /// Prioridad ascendente: 1 es la más urgente.
  final int prioridad;
  final String titulo;
  final String detalle;
  final String accionLabel;
  final int? refId;
  final double? montoSugerido;
  final Map<String, dynamic>? payload;

  const InsightAccionable({
    required this.id,
    required this.tipo,
    required this.prioridad,
    required this.titulo,
    required this.detalle,
    required this.accionLabel,
    this.refId,
    this.montoSugerido,
    this.payload,
  });
}

double _toDouble(Object? v) => (v as num?)?.toDouble() ?? 0.0;

int _toInt(Object? v, [int fallback = 0]) =>
    v is int ? v : (v is num ? v.toInt() : int.tryParse('$v') ?? fallback);

String _ym(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}';

int _diasEnMes(int year, int month) => DateTime(year, month + 1, 0).day;

bool _cobradaEnMes(String? fechaUltimoCobro, DateTime hoy) {
  if (fechaUltimoCobro == null || fechaUltimoCobro.trim().isEmpty) return false;
  final dt = DateTime.tryParse(fechaUltimoCobro.trim());
  if (dt == null) return false;
  return dt.year == hoy.year && dt.month == hoy.month;
}

/// Calcula hallazgos determinísticos y priorizados para el usuario.
///
/// No usa IA ni heurísticas opacas: solo reglas explícitas sobre sus datos reales.
List<InsightAccionable> calcularInsightsAccionables({
  required List<Map<String, dynamic>> tarjetas,
  required int cantidadPorAclarar,
  required double totalPorAclarar,
  required List<Map<String, dynamic>> suscripciones,
  required List<Map<String, dynamic>> ahorros,
  required List<FacturaTarjetaProxima> proximasFacturas,
  required double nominaMensual,
  required DateTime hoy,
  Set<String> descartados = const {},
}) {
  final hallazgos = <InsightAccionable>[];
  final mesHoy = _ym(hoy);

  // 1. Próxima factura de tarjeta > 40% de la nómina mensual esperada.
  if (nominaMensual > 0) {
    for (final f in proximasFacturas) {
      if (f.total <= 0) continue;
      final ratio = f.total / nominaMensual;
      if (ratio > 0.40) {
        final id = 'factura_alta_${f.tarjetaId}_${f.mes}';
        if (descartados.contains(id)) continue;
        final pct = (ratio * 100).round();
        hallazgos.add(InsightAccionable(
          id: id,
          tipo: TipoInsight.facturaAlta,
          prioridad: 1,
          titulo:
              'Factura ${f.nombreTarjeta} (${formatCOP(f.total)}) equivale al $pct% de tu nómina',
          detalle:
              'Próximo corte en ${f.mes} frente a ${formatCOP(nominaMensual)}/mes esperados. Revisa tu flujo de caja.',
          accionLabel: 'Ver flujo de caja',
          refId: f.tarjetaId,
        ));
      }
    }
  }

  // 2. Tarjeta activa con deuda $0 y cuota de manejo > 0.
  for (final t in tarjetas) {
    final activa = t['activa'] == null || _toInt(t['activa'], 1) == 1;
    if (!activa) continue;
    final cuotaManejo = _toDouble(t['cuota_manejo']);
    if (cuotaManejo <= 0) continue;
    final cupoTotal = _toDouble(t['cupo_total']);
    final cupoDisp = _toDouble(t['cupo_disponible']);
    final deuda = math.max(0.0, cupoTotal - cupoDisp);
    if (deuda >= 1.0) continue;

    final tarjetaId = _toInt(t['id']);
    final id = 'tc_manejo_$tarjetaId';
    if (descartados.contains(id)) continue;
    final nombreRaw = (t['nombre_tarjeta'] ?? '').toString().trim();
    final bancoRaw = (t['banco'] ?? '').toString().trim();
    final nombre = nombreRaw.isNotEmpty
        ? nombreRaw
        : (bancoRaw.isNotEmpty ? bancoRaw : 'Tu tarjeta');
    final costoAnual = cuotaManejo * 12;

    hallazgos.add(InsightAccionable(
      id: id,
      tipo: TipoInsight.tcSinUsoManejo,
      prioridad: 2,
      titulo:
          '$nombre tiene deuda \$0 pero cobra ${formatCOP(costoAnual)}/año de manejo',
      detalle:
          'Equivale a ${formatCOP(cuotaManejo)}/mes sin usar cupo. Revisa sus costos o solicita exoneración.',
      accionLabel: 'Ver tarjeta',
      refId: tarjetaId,
      payload: Map<String, dynamic>.from(t),
    ));
  }

  // 3. Movimientos «Sin identificar» / AJUSTE pendientes por aclarar.
  if (cantidadPorAclarar > 0) {
    const id = 'por_aclarar';
    if (!descartados.contains(id)) {
      final totalAbs = totalPorAclarar.abs();
      final textoMovs = cantidadPorAclarar == 1
          ? 'Tienes 1 movimiento por aclarar (${formatCOP(totalAbs)})'
          : 'Tienes $cantidadPorAclarar movimientos por aclarar (${formatCOP(totalAbs)})';
      hallazgos.add(InsightAccionable(
        id: id,
        tipo: TipoInsight.porAclarar,
        prioridad: 3,
        titulo: textoMovs,
        detalle:
            'Ponles nombre y categoría en la bandeja para que tus saldos y gráficas cuadren.',
        accionLabel: 'Aclarar ahora',
      ));
    }
  }

  // 4. Suscripción activa pasada de dia_cobro sin cobro registrado este mes.
  final diasMes = _diasEnMes(hoy.year, hoy.month);
  for (final s in suscripciones) {
    final activa = s['activa'] == null || _toInt(s['activa'], 1) == 1;
    if (!activa) continue;
    final frec = (s['frecuencia'] ?? 'Mensual').toString();
    if (frec != 'Mensual') continue;
    final diaCobro = _toInt(s['dia_cobro'], 1).clamp(1, diasMes);
    if (hoy.day <= diaCobro) continue;
    if (_cobradaEnMes(s['fecha_ultimo_cobro']?.toString(), hoy)) continue;

    final subId = _toInt(s['id']);
    final id = 'sub_pendiente_${subId}_$mesHoy';
    if (descartados.contains(id)) continue;
    final nombre = (s['nombre'] ?? 'Suscripción').toString().trim();
    final monto = _toDouble(s['monto']);

    hallazgos.add(InsightAccionable(
      id: id,
      tipo: TipoInsight.suscripcionPendiente,
      prioridad: 4,
      titulo: '$nombre (${formatCOP(monto)}) aún no registra cobro de este mes',
      detalle:
          'Su día de cobro era el $diaCobro. Márcala como pagada o confirma si fue cancelada.',
      accionLabel: 'Ver suscripciones',
      refId: subId,
    ));
  }

  // 5. Meta de ahorro cuya cuota actual proyecta > 1.25× de meta_monto.
  for (final a in ahorros) {
    final activo = a['activo'] == null || _toInt(a['activo'], 1) == 1;
    if (!activo) continue;
    final metaMonto = _toDouble(a['meta_monto']);
    final montoActual = _toDouble(a['monto_actual']);
    final cuotaMonto = _toDouble(a['cuota_monto']);
    final faltan = metaMonto - montoActual;
    if (metaMonto <= 0 || cuotaMonto <= 0 || faltan <= 0) continue;

    final fechaMetaStr = a['fecha_meta']?.toString().trim();
    if (fechaMetaStr == null || fechaMetaStr.isEmpty) continue;
    final fechaMeta = DateTime.tryParse(fechaMetaStr);
    if (fechaMeta == null) continue;

    final frecuencia = (a['frecuencia_cuota'] ?? 'Mensual').toString();
    final aportes = PlanMeta.aportesHasta(fechaMeta, frecuencia, hoy);
    if (aportes <= 0) continue;

    final proyectado = montoActual + aportes * cuotaMonto;
    if (proyectado <= metaMonto * 1.25) continue;

    final ahorroId = _toInt(a['id']);
    final id = 'meta_sobrecuota_$ahorroId';
    if (descartados.contains(id)) continue;
    final sugerida = PlanMeta.cuotaNecesaria(
      faltan: faltan,
      fechaMeta: fechaMeta,
      frecuencia: frecuencia,
      hoy: hoy,
    );
    final nombre = (a['nombre'] ?? 'Tu meta').toString().trim();

    hallazgos.add(InsightAccionable(
      id: id,
      tipo: TipoInsight.metaSobrecuota,
      prioridad: 5,
      titulo:
          '$nombre proyecta ${formatCOP(proyectado)} para una meta de ${formatCOP(metaMonto)}',
      detalle:
          'Con ${formatCOP(cuotaMonto)} ${PlanMeta.cada(frecuencia)} superarías la meta. Cuota sugerida: ${formatCOP(sugerida)}.',
      accionLabel: 'Ajustar cuota',
      refId: ahorroId,
      montoSugerido: sugerida,
    ));
  }

  hallazgos.sort((a, b) {
    final cmp = a.prioridad.compareTo(b.prioridad);
    return cmp != 0 ? cmp : a.id.compareTo(b.id);
  });
  return hallazgos;
}
