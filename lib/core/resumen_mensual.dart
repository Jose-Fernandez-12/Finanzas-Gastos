import 'database_service.dart';
import 'formatters.dart';
import 'health_score_calculator.dart';
import 'local_repository.dart';
import 'nivel_riesgo.dart';
import 'reglas_mes.dart';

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
      "SELECT COALESCE(SUM(monto), 0) AS total FROM ingresos WHERE ${ReglasMes.ingresos()}",
      [mes, mes],
    );
    final ingresosMes = _num(ingresosRow.first['total']);

    final gastos = await gastosDelMes(mes);
    final totalGastosFijos = gastos.total;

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
    final pctEndeudamiento = endeudamiento(cuotas: cuotasTarjetasMes, ingresos: ingresosMes);

    return {
      'ingresos_mes': ingresosMes,
      'sin_ingresos': ingresosMes <= 0,
      'total_gastos_fijos': totalGastosFijos,
      'gastos_extraordinarios': gastos.totalExtraordinario,
      'cuotas_tarjetas_mes': cuotasTarjetasMes,
      'total_suscripciones': totalSuscripciones,
      'liquidez_disponible': ingresosMes - totalEgresos,
      'porcentaje_endeudamiento': pctEndeudamiento,
      'porcentaje_comprometido': porcentajeDe(totalEgresos, ingresosMes),
      'nivel_riesgo': NivelRiesgo.desdePorcentaje(pctEndeudamiento).codigo,
    };
  }

  /// Endeudamiento: qué parte de los ingresos se va en cuotas de deuda. Antes
  /// sumaba también la comida o el arriendo, y un mes con muchos gastos parecía
  /// un mes muy endeudado (eso ahora es `porcentaje_comprometido`).
  static double endeudamiento({required double cuotas, required double ingresos}) => porcentajeDe(cuotas, ingresos);

  /// Sin ingresos y con egresos es 100 %, no 0 %.
  static double porcentajeDe(double parte, double ingresos) =>
      ingresos > 0 ? parte / ingresos * 100 : (parte > 0 ? 100.0 : 0.0);

  /// Gastos del mes (sin cuotas de tarjeta) separados en habituales y extraordinarios.
  Future<GastosClasificados> gastosDelMes(String mes) async => GastosClasificados.desde(await _db.query(
        "SELECT g.*, COALESCE(c.nombre, 'Otros') AS categoria_nombre "
        "FROM gastos_fijos g LEFT JOIN categorias_gasto c ON c.id = g.categoria_id "
        "WHERE ${ReglasMes.gastos('g.')} ORDER BY g.dia_pago",
        [mes, mes],
      ));

  /// Datos completos del dashboard del mes actual.
  ///
  /// Antes de calcular, factura la cuota de manejo del mes de cada tarjeta
  /// (idempotente). Antes esto solo pasaba como efecto secundario del chequeo
  /// de notificaciones al abrir la app.
  Future<Map<String, dynamic>> dashboard() async {
    await LocalRepository.instance.facturarCuotasManejo();

    final cap = await capacidad(mesActual());

    final tarjetas = await _db.query("SELECT * FROM tarjetas_credito WHERE activa = 1");
    final ahorros = await _db.query("SELECT * FROM bolsillos_ahorro WHERE activo = 1");
    final cuentasEnMora = await _db.query("SELECT * FROM cuentas_cobrar WHERE estado = 'MORA'");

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
      'totales': await totales(),
      'tarjetas': tarjetas,
      'proximas_cuotas': proximasCuotas,
      'cuentas_en_mora': cuentasEnMora,
      'ahorros': ahorros,
    };
    data['health_score'] = calculateHealthScore(data);
    return data;
  }

  /// Deuda de tarjetas, dinero por cobrar y ahorros, hoy.
  Future<Map<String, dynamic>> totales() async {
    Future<double> suma(String sql) async => _num((await _db.query(sql)).first.values.first);
    return {
      'deuda_tarjetas': await suma("SELECT SUM(cupo_total - cupo_disponible) FROM tarjetas_credito WHERE activa = 1"),
      'cuentas_cobrar': await suma("SELECT SUM(saldo_pendiente) FROM cuentas_cobrar WHERE estado IN ('AL_DIA', 'MORA')"),
      'total_ahorros': await suma("SELECT SUM(monto_actual) FROM bolsillos_ahorro WHERE activo = 1"),
    };
  }

  /// Detalle de los egresos del mes para la pantalla "Gastos del mes".
  /// Usa los mismos filtros que [capacidad] para que la suma coincida.
  Future<Map<String, List<Map<String, dynamic>>>> detalleGastos(String mes) async {
    final gastos = await gastosDelMes(mes);
    Map<String, dynamic> fila(Map<String, dynamic> g) => {
          'nombre': g['nombre'],
          'monto': g['monto'],
          'detalle': '${g['es_fijo'] == 1 ? 'Fijo · día ${g['dia_pago']}' : 'Día ${g['dia_pago']}'} · ${g['categoria_nombre']}',
        };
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
    return {
      'Gastos habituales': gastos.habituales.map(fila).toList(),
      if (gastos.extraordinarios.isNotEmpty) 'Extraordinarios': gastos.extraordinarios.map(fila).toList(),
      'Cuotas de tarjeta del mes': cuotas,
      'Suscripciones': subs,
    };
  }

  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0.0;
}
