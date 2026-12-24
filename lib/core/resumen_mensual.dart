import 'database_service.dart';
import 'formatters.dart';
import 'health_score_calculator.dart';
import 'local_repository.dart';
import 'nivel_riesgo.dart';

/// Cálculo único del resumen financiero de un mes.
///
/// Antes este cálculo estaba copiado en `dashboardProvider`,
/// `LocalRepository.getDashboard` y `proyeccionCapacidadProvider`, y las copias
/// habían empezado a dar cifras distintas. Todas las pantallas y las
/// notificaciones leen ahora de aquí.
class ResumenMensual {
  ResumenMensual._();
  static final ResumenMensual instance = ResumenMensual._();

  DatabaseService get _db => DatabaseService.instance;

  /// Ingresos, egresos, liquidez y endeudamiento del mes [mes] ("YYYY-MM").
  ///
  /// Un mes sin ingresos registrados (típico en meses futuros) se marca con
  /// `sin_ingresos: true` y endeudamiento 100 %: antes mostraba "0 % · Riesgo bajo"
  /// junto a una liquidez negativa. No se inventa un ingreso estimado porque el
  /// último mes puede traer primas u otros pagos que no se repiten.
  Future<Map<String, dynamic>> capacidad(String mes) async {
    final ingresosRow = await _db.query(
      "SELECT COALESCE(SUM(monto), 0) AS total FROM ingresos WHERE mes_referencia = ? OR es_fijo = 1",
      [mes],
    );
    final ingresosMes = _num(ingresosRow.first['total']);

    final gastosRow = await _db.query(
      "SELECT COALESCE(SUM(monto), 0) AS total FROM gastos_fijos "
      "WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%'",
      [mes],
    );
    final totalGastosFijos = _num(gastosRow.first['total']);

    // Todas las cuotas que vencen en el mes, pagadas o no (las pagadas también
    // salieron de los ingresos de ese mes). Antes se exigía
    // `numero_cuota = cuota_actual`, así que los meses futuros (cuota 3, 4…) salían en 0.
    final cuotasRow = await _db.query(
      "SELECT COALESCE(SUM(c.valor_cuota), 0) AS total "
      "FROM cuotas_amortizacion c "
      "JOIN tarjetas_credito t ON c.tarjeta_id = t.id "
      "WHERE t.activa = 1 AND strftime('%Y-%m', c.fecha_vencimiento) = ?",
      [mes],
    );
    final cuotasTarjetasMes = _num(cuotasRow.first['total']);

    // Las suscripciones pagadas con tarjeta ya llegan como cuota de la tarjeta en
    // el mes del extracto: solo se estiman en meses futuros (cobros aún no hechos).
    final subsRow = await _db.query(
      "SELECT COALESCE(SUM(CASE frecuencia WHEN 'Anual' THEN monto / 12.0 "
      "WHEN 'Semanal' THEN monto * 52.0 / 12.0 ELSE monto END), 0) AS total "
      "FROM suscripciones WHERE activa = 1 AND (tarjeta_id IS NULL OR ? > ?)",
      [mes, mesActual()],
    );
    final totalSuscripciones = _num(subsRow.first['total']);

    final totalEgresos = totalGastosFijos + cuotasTarjetasMes + totalSuscripciones;
    // Sin ingresos y con egresos el endeudamiento es total, no 0 %.
    final pctEndeudamiento = ingresosMes > 0
        ? (totalEgresos / ingresosMes) * 100
        : (totalEgresos > 0 ? 100.0 : 0.0);

    return {
      'ingresos_mes': ingresosMes,
      'sin_ingresos': ingresosMes <= 0,
      'total_gastos_fijos': totalGastosFijos,
      'cuotas_tarjetas_mes': cuotasTarjetasMes,
      'total_suscripciones': totalSuscripciones,
      'liquidez_disponible': ingresosMes - totalEgresos,
      'porcentaje_endeudamiento': pctEndeudamiento,
      'nivel_riesgo': NivelRiesgo.desdePorcentaje(pctEndeudamiento).codigo,
    };
  }

  /// Datos completos del dashboard del mes actual.
  ///
  /// Antes de calcular, factura la cuota de manejo del mes de cada tarjeta
  /// (idempotente). Antes esto solo pasaba como efecto secundario del chequeo
  /// de notificaciones al abrir la app.
  Future<Map<String, dynamic>> dashboard() async {
    await LocalRepository.instance.facturarCuotasManejo();

    final cap = await capacidad(mesActual());

    final tarjetas = await _db.query("SELECT * FROM tarjetas_credito WHERE activa = 1");
    final deudaTarjetas = tarjetas.fold<double>(
      0.0,
      (sum, t) => sum + _num(t['cupo_total']) - _num(t['cupo_disponible']),
    );

    final cobrarRow = await _db.query(
      "SELECT COALESCE(SUM(saldo_pendiente), 0) AS total FROM cuentas_cobrar WHERE estado IN ('AL_DIA', 'MORA')",
    );
    final cuentasEnMora = await _db.query("SELECT * FROM cuentas_cobrar WHERE estado = 'MORA'");

    final ahorros = await _db.query("SELECT * FROM bolsillos_ahorro WHERE activo = 1");
    final totalAhorros = ahorros.fold<double>(0.0, (sum, a) => sum + _num(a['monto_actual']));

    final proximasCuotas = await _db.query('''
      SELECT
        c.id AS cuota_id, c.numero_cuota, c.fecha_vencimiento, c.valor_cuota, c.estado,
        comp.id AS compra_id, comp.descripcion AS compra_descripcion,
        t.id AS tarjeta_id, t.nombre_tarjeta, t.banco, t.color
      FROM cuotas_amortizacion c
      JOIN compras_tarjeta comp ON c.compra_id = comp.id
      JOIN tarjetas_credito t ON c.tarjeta_id = t.id
      WHERE c.estado = 'PENDIENTE'
        AND date(c.fecha_vencimiento) BETWEEN date('now') AND date('now', '+45 days')
      ORDER BY date(c.fecha_vencimiento) ASC
      LIMIT 10
    ''');

    final data = <String, dynamic>{
      'capacidad_crediticia': cap,
      'totales': {
        'deuda_tarjetas': deudaTarjetas,
        'cuentas_cobrar': _num(cobrarRow.first['total']),
        'total_ahorros': totalAhorros,
      },
      'tarjetas': tarjetas,
      'proximas_cuotas': proximasCuotas,
      'cuentas_en_mora': cuentasEnMora,
      'ahorros': ahorros,
    };
    data['health_score'] = calculateHealthScore(data);
    return data;
  }

  /// Detalle de los egresos del mes para la pantalla "Gastos del mes".
  /// Usa los mismos filtros que [capacidad] para que la suma coincida.
  Future<Map<String, List<Map<String, dynamic>>>> detalleGastos(String mes) async {
    final fijos = await _db.query(
      "SELECT nombre, monto, dia_pago AS detalle FROM gastos_fijos "
      "WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%' ORDER BY dia_pago",
      [mes],
    );
    final cuotas = await _db.query(
      "SELECT cp.descripcion AS nombre, c.valor_cuota AS monto, "
      "t.banco || ' · cuota ' || c.numero_cuota || '/' || cp.num_cuotas || ' · vence ' || c.fecha_vencimiento AS detalle "
      "FROM cuotas_amortizacion c JOIN compras_tarjeta cp ON c.compra_id = cp.id "
      "JOIN tarjetas_credito t ON t.id = c.tarjeta_id "
      "WHERE t.activa = 1 "
      "AND strftime('%Y-%m', c.fecha_vencimiento) = ? ORDER BY c.fecha_vencimiento",
      [mes],
    );
    final subs = await _db.query(
      "SELECT nombre, CASE frecuencia WHEN 'Anual' THEN monto / 12.0 "
      "WHEN 'Semanal' THEN monto * 52.0 / 12.0 ELSE monto END AS monto, frecuencia AS detalle "
      "FROM suscripciones WHERE activa = 1 AND (tarjeta_id IS NULL OR ? > ?) ORDER BY dia_cobro",
      [mes, mesActual()],
    );
    return {'Gastos fijos': fijos, 'Cuotas de tarjeta del mes': cuotas, 'Suscripciones': subs};
  }

  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0.0;
}
