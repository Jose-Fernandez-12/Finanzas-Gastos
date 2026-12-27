import '../database_service.dart';

class AnalyticsDao {
  static final AnalyticsDao instance = AnalyticsDao._();
  AnalyticsDao._();

  /// Tasa mensual en %: las compras la guardan como fracción (0,021) y las
  /// tarjetas como porcentaje (2,13).
  static double _tasaPct(double t) => (t > 0 && t < 1) ? t * 100 : t;

  /// Radar de gastos pequeños y simulador de abonos. El resto de módulos sale de
  /// `ResumenMensual` y `analiticaTableroProvider`: antes había aquí una segunda
  /// versión de cada cifra (deuda, interés, liquidez) y no coincidían.
  Future<Map<String, dynamic>> getAdvancedAnalytics({double abonoExtra = 200000.0}) async {
    // 1. Radar de Gastos Hormiga & Suscripciones menores a $45.000
    // Recurrente = gasto fijo pequeño (se repite cada mes). Lo puntual solo cuenta
    // si se repite en los últimos 90 días; un retiro o una compra suelta no es fuga.
    // Antes todo gasto <= 45.000 se trataba como mensual y se multiplicaba por 12.
    final hormigaGF = await DatabaseService.instance.query(
      "SELECT nombre as descripcion, monto as valor, es_fijo as recurrente FROM gastos_fijos "
      "WHERE activo = 1 AND monto <= 45000 AND (es_fijo = 1 OR date(creado_en) >= date('now', '-90 days')) "
      "AND lower(nombre) NOT LIKE '%retiro%' AND lower(nombre) NOT LIKE '%cajero%'"
    );
    final hormigaTC = await DatabaseService.instance.query(
      "SELECT descripcion, monto_total as valor, 0 as recurrente FROM compras_tarjeta "
      "WHERE monto_total <= 45000 AND num_cuotas <= 1 AND es_avance = 0 AND date(fecha_compra) >= date('now', '-90 days')"
    );

    final Map<String, Map<String, dynamic>> hormigaAgrupada = {};
    double totalMensualHormiga = 0.0;
    
    for (var row in [...hormigaGF, ...hormigaTC]) {
      final desc = (row['descripcion'] as String? ?? 'Varios').trim();
      final val = (row['valor'] as num?)?.toDouble() ?? 0.0;
      final rec = (row['recurrente'] as int?) == 1;
      final key = desc.toLowerCase();

      final actual = hormigaAgrupada[key] ?? {
        'nombre': desc,
        'cantidad': 0,
        'total': 0.0,
        'recurrente': rec,
      };
      actual['cantidad'] = (actual['cantidad'] as int) + 1;
      actual['total'] = (actual['total'] as double) + val;
      hormigaAgrupada[key] = actual;
    }
    // Puntuales que no se repiten no son hábito.
    hormigaAgrupada.removeWhere((_, e) => !(e['recurrente'] as bool) && (e['cantidad'] as int) < 2);
    for (final e in hormigaAgrupada.values) {
      final tot = e['total'] as double;
      // Recurrente: monto mensual. Puntual: total de 90 días / 3 = promedio mensual.
      totalMensualHormiga += (e['recurrente'] as bool) ? tot : tot / 3;
    }

    final listaHormiga = hormigaAgrupada.values.map((e) {
      final double tot = e['total'] as double;
      final bool rec = e['recurrente'] as bool;
      final double mesEq = rec ? tot : (tot / 3);
      return {
        'nombre': e['nombre'],
        'cantidad': e['cantidad'],
        'total': tot,
        'recurrente': rec,
        'anualizado': mesEq * 12,
      };
    }).toList();

    listaHormiga.sort((a, b) => (b['anualizado'] as double).compareTo(a['anualizado'] as double));
    final double totalAnualHormiga = listaHormiga.fold(0.0, (sum, item) => sum + (item['anualizado'] as double));

    final radarHormiga = {
      'lista': listaHormiga,
      'total_mensual': totalMensualHormiga,
      'total_anual': totalAnualHormiga,
    };

    // 2. Simulador Avalancha vs Bola de Nieve
    final deudasRes = await DatabaseService.instance.query(
      "SELECT c.id, c.descripcion, c.monto_total, c.saldo_capital, c.tasa_interes_mensual, c.cuota_actual, c.num_cuotas, t.banco, t.color FROM compras_tarjeta c JOIN tarjetas_credito t ON c.tarjeta_id = t.id WHERE c.saldo_capital > 0 AND c.cuota_actual <= c.num_cuotas"
    );

    final deudas = deudasRes.map((e) {
      final numC = e['num_cuotas'] as int? ?? 1;
      final actC = e['cuota_actual'] as int? ?? 1;
      final pend = (numC - actC + 1).clamp(1, 120);
      return {
        'id': e['id'],
        'nombre': e['descripcion'] ?? '',
        'banco': e['banco'] ?? '',
        'color': e['color'] ?? '#1976D2',
        'saldo_capital': (e['saldo_capital'] as num?)?.toDouble() ?? 0.0,
        'tasa_interes': _tasaPct((e['tasa_interes_mensual'] as num?)?.toDouble() ?? 0.0),
        'cuotas_pendientes': pend,
      };
    }).toList();

    Map<String, dynamic>? avalanchaOpcion;
    Map<String, dynamic>? bolaNieveOpcion;

    if (deudas.isNotEmpty) {
      // Avalancha: mayor tasa de interés primero
      final deudasAvalancha = List<Map<String, dynamic>>.from(deudas)..sort((a, b) => (b['tasa_interes'] as double).compareTo(a['tasa_interes'] as double));
      final topAvalancha = deudasAvalancha.first;
      final double tasaA = topAvalancha['tasa_interes'] as double;
      final int cuotasA = topAvalancha['cuotas_pendientes'] as int;
      final double ahorroInteres = (abonoExtra * (tasaA / 100)) * cuotasA;

      avalanchaOpcion = {
        'top_deuda': topAvalancha,
        'ahorro_estimado': ahorroInteres > 0 ? ahorroInteres : 0.0,
        'razon': 'Pagar primero la deuda con mayor tasa (${tasaA.toStringAsFixed(1)}%) ahorra el máximo interés posible al banco.'
      };

      // Bola de Nieve: menor saldo capital primero
      final deudasBola = List<Map<String, dynamic>>.from(deudas)..sort((a, b) => (a['saldo_capital'] as double).compareTo(b['saldo_capital'] as double));
      final topBola = deudasBola.first;
      final double saldoB = topBola['saldo_capital'] as double;
      final double cuotaAprox = saldoB / (topBola['cuotas_pendientes'] as int);
      final int mesesGanados = cuotaAprox > 0 ? (abonoExtra / cuotaAprox).round().clamp(1, 24) : 1;

      bolaNieveOpcion = {
        'top_deuda': topBola,
        'meses_ganados': mesesGanados,
        'razon': 'Pagar la deuda de menor saldo (${topBola['banco']} - \$${(saldoB / 1000).toStringAsFixed(0)}k) te libera una cuota mensual rápidamente y te da motivación psicológica.'
      };
    }

    final simulador = {
      'deudas': deudas,
      'avalancha': avalanchaOpcion,
      'bola_nieve': bolaNieveOpcion,
    };

    return {
      'radar_hormiga': radarHormiga,
      'simulador': simulador,
    };
  }
}
