import 'database_service.dart';
import 'nomina_prevista.dart';
import 'reglas_extracto.dart';
import 'reglas_mes.dart';

/// Nombre de lo que crea una corrección de saldo hasta que el usuario lo aclara.
const sinIdentificar = 'Sin identificar';

double _num(Object? v) => (v as num?)?.toDouble() ?? 0;

/// De dónde sale el dinero disponible: [apertura] + [entradas] − [salidas] es
/// siempre [disponible], el saldo real de las cuentas.
///
/// Solo cuenta lo que ya entró o salió. Un gasto fijo sin pagar o una cuota
/// pendiente van en [porPagar]; una compra con tarjeta se resta al pagar la tarjeta.
class BalanceMes {
  final double disponible;

  /// Saldo de las cuentas al terminar el mes anterior.
  final double inicioMes;

  /// Saldos con que se abrieron cuentas este mes, menos lo que se registró sin
  /// cuenta antes de empezar a usarlas (esos saldos ya lo incluían).
  final double antes;
  final bool empezoEsteMes;
  final double ingresos;

  /// Gastos ya pagados, sin los de tarjeta ni los «Sin identificar».
  final double gastos;
  final double gastosSinIdentificar;
  final double pagosTarjeta;

  /// Aportes a metas de ahorro salidos de cuentas activas este mes.
  final double aportesAhorro;

  /// Cobros de cuentas por cobrar recibidos en cuentas activas este mes.
  final double cobrosRecibidos;

  /// Correcciones sin clasificar y registros sin cuenta: lo que falta para cuadrar.
  final double porClasificar;
  final double porPagar;

  /// Parte de [porPagar] que son cuotas de tarjeta; el resto son gastos.
  final double tarjetaPorPagar;

  /// Quincenas que faltan por llegar este mes.
  final double nominaPendiente;

  const BalanceMes({
    required this.disponible,
    required this.inicioMes,
    required this.antes,
    required this.empezoEsteMes,
    required this.ingresos,
    required this.gastos,
    required this.gastosSinIdentificar,
    required this.pagosTarjeta,
    this.aportesAhorro = 0.0,
    this.cobrosRecibidos = 0.0,
    required this.porClasificar,
    required this.porPagar,
    this.tarjetaPorPagar = 0.0,
    this.nominaPendiente = 0.0,
  });

  /// Lo que había al empezar el mes, más las cuentas que se abrieron con saldo.
  double get apertura => inicioMes + (antes > 0 ? antes : 0);

  /// Todo lo que salió sin ser pago de tarjeta ni aporte de ahorro, esté identificado
  /// o no. Un gasto anotado sin cuenta deja [porClasificar] en positivo: aún no ha salido.
  double get _gastosNetos => gastos + gastosSinIdentificar - porClasificar - (antes < 0 ? antes : 0);

  double get otrasSalidas => _gastosNetos > 0 ? _gastosNetos : 0;
  double get entradas => ingresos + cobrosRecibidos + (_gastosNetos < 0 ? -_gastosNetos : 0);
  double get salidas => otrasSalidas + pagosTarjeta + aportesAhorro;

  /// Cómo cerraría el mes: lo que ya pasó más lo que falta.
  double get entradasPrevistas => entradas + nominaPendiente;
  double get salidasPrevistas => salidas + porPagar;
  double get gastosPrevistos => otrasSalidas + porPagar - tarjetaPorPagar;
  double get pagosTarjetaPrevistos => pagosTarjeta + tarjetaPorPagar;

  /// Fecha ('yyyy-MM-dd') desde la que las cuentas llevan registro; null si no se usan.
  static Future<String?> inicioRegistro() async {
    final f = (await DatabaseService.instance.query('''
      SELECT MIN(f) AS f FROM (
        SELECT MIN(fecha) AS f FROM movimientos_cuenta
        UNION ALL
        SELECT MIN(replace(datetime(creado_en, 'localtime'), ' ', 'T')) FROM cuentas WHERE saldo_inicial <> 0)'''))
        .first['f'] as String?;
    return f?.substring(0, 10);
  }

  /// Gastos del mes que ya se pagaron. Un gasto fijo cuenta si se pagó ese mes,
  /// por lo que salió de la cuenta.
  static Future<List<Map<String, dynamic>>> gastosPagados(String mes) async => [
        for (final g in await _gastosPagados(mes)) {...g, 'monto': g['de_cuenta'] ?? g['monto']},
      ];

  static Future<List<Map<String, dynamic>>> _gastosPagados(String mes) => DatabaseService.instance.query('''
      SELECT g.*, COALESCE(c.nombre, 'Otros') AS categoria_nombre, m.monto AS de_cuenta
      FROM gastos_fijos g
      LEFT JOIN categorias_gasto c ON c.id = g.categoria_id
      LEFT JOIN (SELECT ref_id, SUM(monto) AS monto FROM movimientos_cuenta
                 WHERE ref_tabla = 'gastos_fijos' AND substr(fecha, 1, 7) = ? GROUP BY ref_id) m ON m.ref_id = g.id
      WHERE ${ReglasMes.gastos('g.')} AND NOT ${ReglasMes.conTarjeta('g.')}
        AND (g.es_fijo = 0 OR m.monto IS NOT NULL OR substr(g.fecha_ultimo_pago, 1, 7) = ?)
      ORDER BY g.fecha_ultimo_pago DESC, g.id DESC''', [mes, mes, mes, mes]);

  /// Gastos fijos del mes que aún no se han pagado.
  static Future<List<Map<String, dynamic>>> fijosPorPagar(String mes) => DatabaseService.instance.query('''
      SELECT g.*, COALESCE(c.nombre, 'Otros') AS categoria_nombre
      FROM gastos_fijos g LEFT JOIN categorias_gasto c ON c.id = g.categoria_id
      WHERE ${ReglasMes.gastos('g.')} AND NOT ${ReglasMes.conTarjeta('g.')} AND g.es_fijo = 1
        AND COALESCE(substr(g.fecha_ultimo_pago, 1, 7), '') <> ?
        AND NOT EXISTS (SELECT 1 FROM movimientos_cuenta m WHERE m.ref_tabla = 'gastos_fijos'
                        AND m.ref_id = g.id AND substr(m.fecha, 1, 7) = ?)
      ORDER BY g.dia_pago''', [mes, mes, mes, mes]);

  /// Balance de [mes], que debe ser el actual: [disponible] es el saldo de hoy.
  /// Null si las cuentas no se usan todavía.
  static Future<BalanceMes?> cargar(String mes) async {
    final db = DatabaseService.instance;
    final desde = await inicioRegistro();
    if (desde == null) return null;
    Future<double> suma(String sql, [List<Object?>? args]) async => _num((await db.query(sql, args)).first.values.first);

    const conSigno = "CASE WHEN m.tipo IN ('INGRESO','TRANSFER_IN','AJUSTE') THEN m.monto ELSE -m.monto END";
    const creada = "strftime('%Y-%m', c.creado_en, 'localtime')";
    const deActivas = 'FROM movimientos_cuenta m JOIN cuentas c ON c.id = m.cuenta_id WHERE c.activa = 1';

    final disponible = await suma('SELECT COALESCE(SUM(c.saldo_inicial), 0) FROM cuentas c WHERE c.activa = 1') +
        await suma('SELECT COALESCE(SUM($conSigno), 0) $deActivas');
    final inicioMes =
        await suma('SELECT COALESCE(SUM(c.saldo_inicial), 0) FROM cuentas c WHERE c.activa = 1 AND $creada < ?', [mes]) +
            await suma('SELECT COALESCE(SUM($conSigno), 0) $deActivas AND substr(m.fecha, 1, 7) < ?', [mes]);
    final aperturas =
        await suma('SELECT COALESCE(SUM(c.saldo_inicial), 0) FROM cuentas c WHERE c.activa = 1 AND $creada >= ?', [mes]) +
            await suma(
                "SELECT COALESCE(SUM(m.monto), 0) $deActivas AND m.tipo = 'AJUSTE' "
                "AND m.descripcion = 'Saldo inicial' AND substr(m.fecha, 1, 7) = ?",
                [mes]);

    // Un ingreso fijo solo entra a la cuenta en su mes; los siguientes son previstos.
    const mesIngreso = "COALESCE(NULLIF(i.mes_referencia, ''), substr(i.fecha, 1, 7)) = ?";
    final ingresos = await suma('SELECT COALESCE(SUM(i.monto), 0) FROM ingresos i WHERE $mesIngreso', [mes]);
    final ingresosAntes = await suma(
        'SELECT COALESCE(SUM(i.monto), 0) FROM ingresos i WHERE $mesIngreso AND substr(i.fecha, 1, 10) <= ? '
        "AND NOT EXISTS (SELECT 1 FROM movimientos_cuenta m WHERE m.ref_tabla = 'ingresos' AND m.ref_id = i.id)",
        [mes, desde]);

    var gastos = 0.0, identificar = 0.0, gastosAntes = 0.0;
    for (final g in await gastosPagados(mes)) {
      final monto = _num(g['monto']);
      if (g['nombre'] == sinIdentificar) {
        identificar += monto;
      } else {
        gastos += monto;
      }
      final dia = '${g['fecha_ultimo_pago'] ?? ''}';
      if (g['de_cuenta'] == null && dia.isNotEmpty && dia.compareTo(desde) <= 0) gastosAntes += monto;
    }

    final pagos = await suma(
        "SELECT COALESCE(SUM(monto), 0) FROM movimientos_cuenta WHERE ref_tabla = 'tarjetas_credito' "
        "AND tipo = 'GASTO' AND substr(fecha, 1, 7) = ?",
        [mes]);
    final aportesAhorro = await suma(
        "SELECT COALESCE(SUM(m.monto), 0) $deActivas AND m.ref_tabla = 'aportes_ahorro' "
        "AND m.tipo = 'TRANSFER_OUT' AND substr(m.fecha, 1, 7) = ?",
        [mes]);
    final cobrosRecibidos = await suma(
        "SELECT COALESCE(SUM(m.monto), 0) $deActivas AND m.ref_tabla = 'pagos_cuenta_cobrar' "
        "AND m.tipo = 'TRANSFER_IN' AND substr(m.fecha, 1, 7) = ?",
        [mes]);

    final gastosPorPagar = (await fijosPorPagar(mes)).fold<double>(0, (a, g) => a + _num(g['monto'])) +
        await suma(
            "SELECT COALESCE(SUM(monto), 0) FROM suscripciones WHERE activa = 1 AND tarjeta_id IS NULL "
            "AND frecuencia NOT IN ('Anual', 'Semanal') AND COALESCE(substr(fecha_ultimo_cobro, 1, 7), '') <> ?",
            [mes]);
    final tarjetaPorPagar = (await cuotasPorPagar(mes)).fold<double>(0, (a, q) => a + _num(q['monto']));
    final nomina = await nominaPorLlegar(mes);

    final antes = aperturas - ingresosAntes + gastosAntes;
    return BalanceMes(
      disponible: disponible,
      inicioMes: inicioMes,
      antes: antes,
      empezoEsteMes: desde.startsWith(mes),
      ingresos: ingresos,
      gastos: gastos,
      gastosSinIdentificar: identificar,
      pagosTarjeta: pagos,
      aportesAhorro: aportesAhorro,
      cobrosRecibidos: cobrosRecibidos,
      porClasificar:
          disponible - (inicioMes + antes + ingresos + cobrosRecibidos - gastos - identificar - pagos - aportesAhorro),
      porPagar: gastosPorPagar + tarjetaPorPagar,
      tarjetaPorPagar: tarjetaPorPagar,
      nominaPendiente: nomina.fold(0, (a, p) => a + p.monto),
    );
  }

  /// Cuotas pendientes de los extractos de [mes] y anteriores.
  static Future<List<Map<String, dynamic>>> cuotasPorPagar(String mes) async => [
        for (final q in await DatabaseService.instance.query('''
            SELECT cp.descripcion AS nombre, q.valor_cuota AS monto, q.fecha_vencimiento, t.fecha_corte, t.nombre_tarjeta
            FROM cuotas_amortizacion q JOIN compras_tarjeta cp ON cp.id = q.compra_id
            JOIN tarjetas_credito t ON t.id = q.tarjeta_id
            WHERE t.activa = 1 AND UPPER(q.estado) = 'PENDIENTE' ORDER BY q.fecha_vencimiento'''))
          if (mesDeExtracto('${q['fecha_vencimiento']}', (q['fecha_corte'] as num).toInt()).compareTo(mes) <= 0) q,
      ];
}
