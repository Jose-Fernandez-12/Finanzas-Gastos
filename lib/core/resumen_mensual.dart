import 'balance_mes.dart';
import 'database_service.dart';
import 'formatters.dart';
import 'health_score_calculator.dart';
import 'local_repository.dart';
import 'nivel_riesgo.dart';
import 'nomina_prevista.dart';
import 'reglas_extracto.dart';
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
  /// En meses futuros (`mes > mesActual()`) sin ingresos ni fijos cubriendo el
  /// mes, si hay nómina prevista en `ingresos_esperados`, usa esa suma base y
  /// devuelve `'usando_nomina_base': true`. Los meses pasados y el actual dejan
  /// `ingresos_mes` y `liquidez_disponible` en lo que entró de verdad.
  ///
  /// Los porcentajes se calculan sobre `ingresos_previstos`: en el mes actual suma
  /// las quincenas que faltan (`nomina_pendiente`). Sin eso, cada mes empezaba con
  /// endeudamiento del 100 % hasta que llegaba el primer pago.
  Future<Map<String, dynamic>> capacidad(String mes) async {
    final ingresosRows = await _db.query(
      "SELECT monto, es_fijo, extraordinario FROM ingresos WHERE ${ReglasMes.ingresos()}",
      [mes, mes],
    );
    final ingresosReales = ingresosRows.fold<double>(0.0, (a, r) => a + _num(r['monto']));
    final ingresosExtraordinarios = ingresosRows
        .where((r) => esIngresoExtraordinario(
              marca: r['extraordinario'] as int?,
              esFijo: r['es_fijo'] == 1,
              monto: _num(r['monto']),
              totalMes: ingresosReales,
              cantidadMes: ingresosRows.length,
            ))
        .fold<double>(0.0, (a, r) => a + _num(r['monto']));

    final nominaRow = await _db.query(
      'SELECT COALESCE(SUM(monto), 0) AS total FROM ingresos_esperados',
    );
    final nominaBase = _num(nominaRow.first['total']);
    final esFuturo = mes.compareTo(mesActual()) > 0;
    final usandoNominaBase = esFuturo && ingresosReales <= 0 && nominaBase > 0;
    final ingresosMes = usandoNominaBase ? nominaBase : ingresosReales;

    // Una quincena atrasada del mes anterior no es ingreso de este.
    final nominaPendiente = (await nominaPorLlegar(mes))
        .where((p) => p.fecha.toIso8601String().startsWith(mes))
        .fold<double>(0.0, (a, p) => a + p.monto);
    final ingresosPrevistos = ingresosMes + nominaPendiente;

    final gastos = await gastosDelMes(mes);
    // Lo comprado con tarjeta ya entra con el pago de la tarjeta.
    final conTarjeta = await _db.query(
      "SELECT COALESCE(SUM(monto), 0) AS total FROM gastos_fijos WHERE ${ReglasMes.gastos()} AND ${ReglasMes.conTarjeta()}",
      [mes, mes],
    );
    final totalGastosFijos = gastos.total - _num(conTarjeta.first['total']);

    // Cada cuota cuenta en el mes de su extracto, no en el de la fecha límite: la
    // que se paga hasta el 1 de enero es de diciembre.
    final cuotasTarjetasMes = (await cargarCuotasPorExtracto())[mes] ?? 0;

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
    final pctEndeudamiento = endeudamiento(cuotas: cuotasTarjetasMes, ingresos: ingresosPrevistos);

    return {
      'ingresos_mes': ingresosMes,
      'ingresos_reales': ingresosReales,
      'ingresos_extraordinarios': ingresosExtraordinarios,
      'nomina_base': nominaBase,
      'nomina_pendiente': nominaPendiente,
      'ingresos_previstos': ingresosPrevistos,
      'usando_nomina_base': usandoNominaBase,
      'sin_ingresos': ingresosMes <= 0,
      'total_gastos_fijos': totalGastosFijos,
      'gastos_extraordinarios': gastos.totalExtraordinario,
      'cuotas_tarjetas_mes': cuotasTarjetasMes,
      'total_suscripciones': totalSuscripciones,
      'liquidez_disponible': ingresosMes - totalEgresos,
      'porcentaje_endeudamiento': pctEndeudamiento,
      'porcentaje_comprometido': porcentajeDe(totalEgresos, ingresosPrevistos),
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
        AND date(c.fecha_vencimiento) BETWEEN date('now', 'localtime') AND date('now', 'localtime', '+45 days')
      ORDER BY date(c.fecha_vencimiento) ASC
    ''');

    final data = <String, dynamic>{
      'capacidad_crediticia': cap,
      'balance': await BalanceMes.cargar(mesActual()),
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

  /// Salidas del mes por grupo, para la pantalla «Salidas del mes». Lo de [grupos]
  /// suma lo mismo que en Inicio; lo de [aparte] todavía no ha salido de las cuentas.
  Future<({Map<String, List<Map<String, dynamic>>> grupos, Map<String, List<Map<String, dynamic>>> aparte})>
      detalleSalidas(String mes) async {
    Map<String, dynamic> fila(Map<String, dynamic> g) => {
          'nombre': g['nombre'],
          'monto': g['monto'],
          'detalle': '${g['es_fijo'] == 1 ? 'Fijo · día ${g['dia_pago']}' : 'Día ${g['dia_pago']}'} · ${g['categoria_nombre']}',
        };
    Map<String, dynamic> cuota(Map<String, dynamic> q) => {
          'nombre': q['nombre'],
          'monto': q['monto'],
          'detalle': '${q['nombre_tarjeta']} · vence ${q['fecha_vencimiento']}',
        };
    final todos = (await gastosDelMes(mes)).filas;
    final pagados = await BalanceMes.gastosPagados(mes);
    final fijos = await BalanceMes.fijosPorPagar(mes);
    final pendientes = await BalanceMes.cuotasPorPagar(mes);
    final fuera = {for (final g in [...pagados, ...fijos]) g['id']};
    final identificados = GastosClasificados.desde([for (final g in pagados) if (g['nombre'] != sinIdentificar) g]);
    final sinNombre = [for (final g in pagados) if (g['nombre'] == sinIdentificar) fila(g)];
    final pagos = [
      for (final p in await LocalRepository.instance.getPagosTarjeta(mes))
        if (p['sin_cuenta'] != 1)
          {'nombre': 'Pago ${p['nombre_tarjeta']}', 'monto': p['monto'], 'detalle': 'Día ${'${p['fecha']}'.substring(8, 10)}'},
    ];
    final aportesRows = await _db.query('''
      SELECT m.monto, m.descripcion, substr(m.fecha, 1, 10) AS fecha,
             COALESCE(b.nombre, 'Ahorro') AS bolsillo_nombre
      FROM movimientos_cuenta m
      JOIN cuentas c ON c.id = m.cuenta_id
      LEFT JOIN aportes_ahorro a ON a.id = m.ref_id
      LEFT JOIN bolsillos_ahorro b ON b.id = a.bolsillo_id
      WHERE c.activa = 1 AND m.ref_tabla = 'aportes_ahorro'
        AND m.tipo = 'TRANSFER_OUT' AND substr(m.fecha, 1, 7) = ?
      ORDER BY m.fecha DESC, m.id DESC''', [mes]);
    final aportes = [
      for (final a in aportesRows)
        {
          'nombre': (a['descripcion'] as String?)?.isNotEmpty == true
              ? a['descripcion']
              : 'Aporte ahorro · ${a['bolsillo_nombre']}',
          'monto': a['monto'],
          'detalle': 'Día ${'${a['fecha']}'.length >= 10 ? '${a['fecha']}'.substring(8, 10) : a['fecha']}',
        },
    ];
    final balance = await BalanceMes.cargar(mes);
    if (balance != null) {
      if (balance.antes <= -1) {
        sinNombre.add({
          'nombre': 'Antes de empezar a registrar',
          'monto': -balance.antes,
          'detalle': 'Lo que faltaba cuando anotaste el saldo de tus cuentas',
        });
      }
      if (balance.porClasificar.abs() >= 1) {
        sinNombre.add({
          'nombre': balance.porClasificar < 0 ? 'Por aclarar en tus cuentas' : 'Anotado sin elegir cuenta',
          'monto': -balance.porClasificar,
          'detalle': balance.porClasificar < 0 ? 'Toca para decir qué fue' : 'Todavía no se descuenta de tus saldos',
          'por_aclarar': true,
        });
      }
    }
    final conTarjeta = [for (final g in todos) if (!fuera.contains(g['id'])) fila(g)];
    return (
      grupos: {
        'Gastos habituales': identificados.habituales.map(fila).toList(),
        if (identificados.extraordinarios.isNotEmpty) 'Extraordinarios': identificados.extraordinarios.map(fila).toList(),
        if (sinNombre.isNotEmpty) sinIdentificar: sinNombre,
        'Pagos de tarjeta': pagos,
        if (aportes.isNotEmpty) 'Aportes a ahorros': aportes,
      },
      aparte: {
        if (fijos.isNotEmpty || pendientes.isNotEmpty) 'Por pagar': [...fijos.map(fila), ...pendientes.map(cuota)],
        if (conTarjeta.isNotEmpty) 'Comprado con tarjeta': conTarjeta,
      },
    );
  }

  static double _num(Object? v) => (v as num?)?.toDouble() ?? 0.0;
}
