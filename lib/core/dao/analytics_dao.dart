import '../database_service.dart';

class AnalyticsDao {
  static final AnalyticsDao instance = AnalyticsDao._();
  AnalyticsDao._();

  /// Tasa mensual en %: las compras la guardan como fracción (0,021) y las
  /// tarjetas como porcentaje (2,13).
  static double _tasaPct(double t) => (t > 0 && t < 1) ? t * 100 : t;

  Future<Map<String, dynamic>> getAnalytics({double pctAbonoExtra = 0.0}) async {
    final tarjetasData = await DatabaseService.instance.query("SELECT SUM(cupo_total - cupo_disponible) as total FROM tarjetas_credito WHERE activa = 1");
    final deudaTarjetas = (tarjetasData.first['total'] as num?)?.toDouble() ?? 0.0;

    final cuentasCobrarData = await DatabaseService.instance.query("SELECT SUM(saldo_pendiente) as total FROM cuentas_cobrar WHERE estado IN ('AL_DIA', 'MORA')");
    final cuentasCobrar = (cuentasCobrarData.first['total'] as num?)?.toDouble() ?? 0.0;

    final now = DateTime.now();
    final mesActualStr = "${now.year}-${now.month.toString().padLeft(2, '0')}";
    
    // 1. Obtener ingresos del mes
    final ingresos = await DatabaseService.instance.query(
      "SELECT SUM(monto) as total FROM ingresos WHERE mes_referencia = ? OR es_fijo = 1",
      [mesActualStr]
    );
    final ingresosMes = (ingresos.first['total'] as num?)?.toDouble() ?? 0.0;

    // 2. Obtener gastos fijos del mes
    final gastos = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(monto), 0) as total FROM gastos_fijos WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%'",
      [mesActualStr]
    );
    final totalGastosFijos = (gastos.first['total'] as num?)?.toDouble() ?? 0.0;

    // 3. Obtener cuota básica de tarjetas (tanto pendientes como pagadas correspondientes a este mes)
    final cuotasBasicasQuery = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(valor_cuota), 0) as total FROM cuotas_amortizacion WHERE (strftime('%Y-%m', fecha_vencimiento) = ? AND ? IS NOT NULL) AND estado = 'PENDIENTE'",
      [mesActualStr, mesActualStr]
    );
    final cuotaBasicaTarjetas = (cuotasBasicasQuery.first['total'] as num?)?.toDouble() ?? 0.0;

    // 4. Calcular liquidez y abono extra
    final liquidez = (ingresosMes - totalGastosFijos - cuotaBasicaTarjetas) > 0 ? (ingresosMes - totalGastosFijos - cuotaBasicaTarjetas) : 0.0;
    final abonoExtra = liquidez * (pctAbonoExtra / 100);

    // 5. Agrupar capital programado por mes
    final pagosProgramados = await DatabaseService.instance.query(
      "SELECT strftime('%Y-%m', fecha_vencimiento) as mes, SUM(valor_capital) as total_capital FROM cuotas_amortizacion WHERE estado = 'PENDIENTE' GROUP BY mes ORDER BY mes ASC"
    );
    final Map<String, double> mapaPagos = {};
    for (var r in pagosProgramados) {
      if (r['mes'] != null) {
        mapaPagos[r['mes'].toString()] = (r['total_capital'] as num?)?.toDouble() ?? 0.0;
      }
    }

    final List<Map<String, dynamic>> proyeccion = [];
    double tempDeuda = deudaTarjetas;
    int mesLibre = 0;

    for (int i = 0; i < 60; i++) {
      final m = DateTime(now.year, now.month + i);
      final mesStr = "${m.year}-${m.month.toString().padLeft(2, '0')}";
      final label = "${m.month}/${m.year}";
      
      proyeccion.add({'label': label, 'deuda_restante': tempDeuda > 0 ? tempDeuda : 0});
      
      if (tempDeuda <= 0 && mesLibre == 0) {
        mesLibre = i;
      }
      
      final capitalProgramado = mapaPagos[mesStr] ?? 0.0;
      double decrementoFinal = capitalProgramado + abonoExtra;
      
      if (tempDeuda > 0 && decrementoFinal == 0) {
        bool hasFuture = false;
        for (var key in mapaPagos.keys) {
          if (key.compareTo(mesStr) > 0) {
            hasFuture = true; break;
          }
        }
        if (!hasFuture) {
          decrementoFinal = tempDeuda;
        }
      }
      
      tempDeuda -= decrementoFinal;
      
      if (tempDeuda <= 0 && proyeccion.length >= 6) {
        final m1 = DateTime(now.year, now.month + i + 1);
        proyeccion.add({'label': "${m1.month}/${m1.year}", 'deuda_restante': 0});
        break;
      }
    }

    String mesLibreStr = 'pronto';
    if (mesLibre > 0) {
      final mFree = DateTime(now.year, now.month + mesLibre);
      mesLibreStr = "${mFree.month}/${mFree.year}";
    } else if (tempDeuda > 0) {
      final mFree = DateTime(now.year, now.month + 60);
      mesLibreStr = "${mFree.month}/${mFree.year}";
    }

    return {
      'historical': [],
      'proyeccion': proyeccion,
      'deuda_tarjetas': deudaTarjetas,
      'cuentas_por_cobrar': cuentasCobrar,
      'mesLibreDeDeuda': mesLibreStr,
    };
  }

  Future<Map<String, dynamic>> getAdvancedAnalytics({String? mes, double abonoExtra = 200000.0}) async {
    final now = DateTime.now();
    final mesStr = mes ?? "${now.year}-${now.month.toString().padLeft(2, '0')}";

    // 1. Termómetro de "Plata Libre de Culpa"
    final ingRes = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(monto), 0) as total FROM ingresos WHERE mes_referencia = ? OR es_fijo = 1",
      [mesStr]
    );
    final double ingresos = (ingRes.first['total'] as num?)?.toDouble() ?? 0.0;

    final gfRes = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(monto), 0) as total FROM gastos_fijos WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%'",
      [mesStr]
    );
    final double gastosFijos = (gfRes.first['total'] as num?)?.toDouble() ?? 0.0;

    // Cuotas que vencen en el mes, pagadas o no: las pagadas también salieron de
    // los ingresos del mes (antes se ignoraban y el superávit salía inflado).
    final ctRes = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(valor_cuota), 0) as total FROM cuotas_amortizacion WHERE strftime('%Y-%m', fecha_vencimiento) = ?",
      [mesStr]
    );
    final double cuotasTarjetas = (ctRes.first['total'] as num?)?.toDouble() ?? 0.0;

    final morasRes = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(saldo_pendiente), 0) as total FROM cuentas_cobrar WHERE estado = 'MORA'"
    );
    final double cuentasEnMora = (morasRes.first['total'] as num?)?.toDouble() ?? 0.0;

    final subsRes = await DatabaseService.instance.query(
      // Las pagadas con tarjeta ya cuentan como cuota de la tarjeta (sin doble conteo).
      "SELECT COALESCE(SUM(CASE frecuencia WHEN 'Anual' THEN monto / 12.0 WHEN 'Semanal' THEN monto * 52.0 / 12.0 ELSE monto END), 0) AS total FROM suscripciones WHERE activa = 1 AND (tarjeta_id IS NULL OR ? > ?)",
      [mesStr, "${now.year}-${now.month.toString().padLeft(2, '0')}"]
    );
    final double suscripcionesMes = (subsRes.first['total'] as num?)?.toDouble() ?? 0.0;
    final double saldoComprometido = gastosFijos + cuotasTarjetas + suscripcionesMes;
    final double disponibleReal = ingresos - saldoComprometido;
    
    final int daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final int remainingDays = (daysInMonth - now.day + 1).clamp(1, daysInMonth);
    final double diarioSeguro = disponibleReal > 0 ? (disponibleReal / remainingDays) : 0.0;
    final double semanalSeguro = diarioSeguro * 7;

    String estadoTermometro = 'Sano';
    if (disponibleReal <= 0) {
      estadoTermometro = 'Déficit';
    } else if (disponibleReal < (ingresos * 0.15)) {
      estadoTermometro = 'Ajustado';
    }

    final termometro = {
      'ingresos': ingresos,
      'gastos_fijos': gastosFijos,
      'cuotas_tarjetas': cuotasTarjetas,
      'saldo_comprometido': saldoComprometido,
      'disponible_real': disponibleReal,
      'dias_restantes': remainingDays,
      'diario_seguro': diarioSeguro,
      'semanal_seguro': semanalSeguro,
      'cuentas_mora': cuentasEnMora,
      'estado': estadoTermometro,
    };

    // 2. Radar de Gastos Hormiga & Suscripciones menores a $45.000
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

    // 3. Simulador Avalancha vs Bola de Nieve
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

    // 4. Calendario de Estrés de Efectivo
    final gfDias = await DatabaseService.instance.query("SELECT dia_pago, COALESCE(SUM(monto), 0) as total FROM gastos_fijos WHERE activo = 1 GROUP BY dia_pago");
    final Map<int, double> mapaDiasGasto = {};
    for (var r in gfDias) {
      final d = r['dia_pago'] as int? ?? 15;
      mapaDiasGasto[d] = (r['total'] as num?)?.toDouble() ?? 0.0;
    }

    double maxPresion = 0.0;
    int diaInicioMax = 10;
    int diaFinMax = 18;

    for (int start = 1; start <= 25; start += 5) {
      double sumaBloque = 0.0;
      for (int d = start; d < start + 6; d++) {
        sumaBloque += mapaDiasGasto[d] ?? 0.0;
      }
      if (sumaBloque > maxPresion) {
        maxPresion = sumaBloque;
        diaInicioMax = start;
        diaFinMax = start + 5;
      }
    }

    int diaPico = 15;
    double montoPico = 0.0;
    for (var entry in mapaDiasGasto.entries) {
      if (entry.value > montoPico) {
        montoPico = entry.value;
        diaPico = entry.key;
      }
    }

    final double presionPct = ingresos > 0 ? (maxPresion / ingresos * 100) : 0.0;
    final bool alertaEstres = presionPct > 40;
    final estres = {
      'alerta': alertaEstres,
      'dia_inicio': diaInicioMax,
      'dia_fin': diaFinMax,
      'dia_pico': diaPico,
      'monto_pico': montoPico,
      'presion_monto': maxPresion,
      'presion_pct': presionPct,
      'mapa_dias': mapaDiasGasto.map((k, v) => MapEntry(k.toString(), v)),
      'mensaje': alertaEstres
          ? 'Alta concentración de pagos: Entre el día $diaInicioMax y $diaFinMax del mes se juntan \$${(maxPresion / 1000).toStringAsFixed(0)}k en vencimientos. Mantén reserva antes de esa fecha.'
          : 'Tu flujo de pagos en el mes está equilibrado sin cuellos de botella críticos.',
    };

    // 5. Interés Quemado (dinero puro de intereses pagado al banco este mes)
    // Interés real: el `valor_interes` de las cuotas del próximo mes con pagos
    // pendientes de cada tarjeta (sale del extracto/amortización). Antes se usaba
    // saldo × tasa / 100, pero las compras guardan la tasa como fracción (0,021),
    // así que el interés salía 100 veces menor ($799 en vez de ~$46.000).
    final comprasActivasRes = await DatabaseService.instance.query('''
      SELECT t.id, t.banco, t.color,
        (SELECT COALESCE(SUM(c.saldo_capital), 0) FROM compras_tarjeta c WHERE c.tarjeta_id = t.id AND c.saldo_capital > 0) AS saldo_capital,
        (SELECT COALESCE(SUM(q.valor_interes), 0) FROM cuotas_amortizacion q
           WHERE q.tarjeta_id = t.id AND q.estado = 'PENDIENTE'
             AND strftime('%Y-%m', q.fecha_vencimiento) = (
               SELECT MIN(strftime('%Y-%m', q2.fecha_vencimiento)) FROM cuotas_amortizacion q2
               WHERE q2.tarjeta_id = t.id AND q2.estado = 'PENDIENTE')) AS interes_mes
      FROM tarjetas_credito t WHERE t.activa = 1''');

    double totalInteresMensual = 0.0;
    final Map<String, Map<String, dynamic>> interesPorBanco = {};
    for (var r in comprasActivasRes) {
      final saldo = (r['saldo_capital'] as num?)?.toDouble() ?? 0.0;
      final banco = r['banco'] as String? ?? 'Otro';
      final color = r['color'] as String? ?? '#9CA3AF';
      final interesMes = (r['interes_mes'] as num?)?.toDouble() ?? 0.0;
      if (saldo <= 0 && interesMes <= 0) continue;
      totalInteresMensual += interesMes;
      final prev = interesPorBanco[banco] ?? {'banco': banco, 'color': color, 'interes_mes': 0.0, 'saldo': 0.0};
      prev['interes_mes'] = (prev['interes_mes'] as double) + interesMes;
      prev['saldo'] = (prev['saldo'] as double) + saldo;
      interesPorBanco[banco] = prev;
    }
    final double totalInteresAnual = totalInteresMensual * 12;
    final interesQuemado = {
      'total_mensual': totalInteresMensual,
      'total_anual': totalInteresAnual,
      'por_banco': interesPorBanco.values.toList()..sort((a, b) => (b['interes_mes'] as double).compareTo(a['interes_mes'] as double)),
      'pct_de_ingresos': ingresos > 0 ? (totalInteresMensual / ingresos * 100) : 0.0,
    };

    // 6. Relación Tiempo de Vida vs Deuda (días de esclavitud financiera)
    final double ingresoDiario = ingresos > 0 ? ingresos / 30 : 1.0;
    final double diasComprometidos = saldoComprometido > 0 ? (saldoComprometido / ingresoDiario) : 0.0;
    final double diasLibres = (30 - diasComprometidos).clamp(0, 30);
    final double diasEnCuotasTarjeta = cuotasTarjetas > 0 ? (cuotasTarjetas / ingresoDiario) : 0.0;
    final double diasEnGastosFijos = gastosFijos > 0 ? (gastosFijos / ingresoDiario) : 0.0;
    final esclavitudFinanciera = {
      'ingreso_diario': ingresoDiario,
      'dias_comprometidos': diasComprometidos,
      'dias_libres': diasLibres,
      'dias_en_cuotas_tarjeta': diasEnCuotasTarjeta,
      'dias_en_gastos_fijos': diasEnGastosFijos,
      'pct_libertad': diasLibres / 30 * 100,
    };

    // 7. Dependencia por Tarjeta (carga de cada banco sobre ingresos)
    // Cuota = lo que vence en el próximo mes con pagos pendientes de cada tarjeta
    // (antes: la cuota del mes en curso aunque ya estuviera pagada, y 0 si la
    // tarjeta no tenía cuota este mes, como Nu en diciembre).
    final cuotasPorBancoRes = await DatabaseService.instance.query('''
      SELECT t.banco, t.color,
        (SELECT MIN(strftime('%Y-%m', q2.fecha_vencimiento)) FROM cuotas_amortizacion q2
           WHERE q2.tarjeta_id = t.id AND q2.estado = 'PENDIENTE') AS mes_cuota,
        (SELECT COALESCE(SUM(q.valor_cuota), 0) FROM cuotas_amortizacion q
           WHERE q.tarjeta_id = t.id AND q.estado = 'PENDIENTE'
             AND strftime('%Y-%m', q.fecha_vencimiento) = (
               SELECT MIN(strftime('%Y-%m', q3.fecha_vencimiento)) FROM cuotas_amortizacion q3
               WHERE q3.tarjeta_id = t.id AND q3.estado = 'PENDIENTE')) AS cuota_mes,
        (SELECT COALESCE(SUM(c.saldo_capital), 0) FROM compras_tarjeta c
           WHERE c.tarjeta_id = t.id AND c.saldo_capital > 0) AS saldo_total
      FROM tarjetas_credito t WHERE t.activa = 1''');

    final List<Map<String, dynamic>> dependenciaLista = [];
    double totalDeudaGeneral = 0.0;
    for (var r in cuotasPorBancoRes) {
      final saldo = (r['saldo_total'] as num?)?.toDouble() ?? 0.0;
      totalDeudaGeneral += saldo;
    }
    for (var r in cuotasPorBancoRes) {
      final banco = r['banco'] as String? ?? 'Desconocido';
      final color = r['color'] as String? ?? '#9CA3AF';
      final cuotaMes = (r['cuota_mes'] as num?)?.toDouble() ?? 0.0;
      final saldo = (r['saldo_total'] as num?)?.toDouble() ?? 0.0;
      if (cuotaMes > 0 || saldo > 0) {
        dependenciaLista.add({
          'banco': banco,
          'color': color,
          'cuota_mes': cuotaMes,
          'mes_cuota': r['mes_cuota'],
          'saldo_total': saldo,
          'pct_ingresos': ingresos > 0 ? (cuotaMes / ingresos * 100) : 0.0,
          'pct_deuda_total': totalDeudaGeneral > 0 ? (saldo / totalDeudaGeneral * 100) : 0.0,
        });
      }
    }
    dependenciaLista.sort((a, b) => (b['pct_deuda_total'] as double).compareTo(a['pct_deuda_total'] as double));
    final dependenciaTarjetas = {
      'lista': dependenciaLista,
      'total_cuotas_mes': dependenciaLista.fold<double>(0.0, (s, e) => s + (e['cuota_mes'] as double)),
      'total_deuda': totalDeudaGeneral,
      'pct_ingresos_cuotas': ingresos > 0
          ? (dependenciaLista.fold<double>(0.0, (s, e) => s + (e['cuota_mes'] as double)) / ingresos * 100)
          : 0.0,
    };

    // 8. Eficiencia de Ahorro (Plata Libre estimada vs egresos reales registrados en el mes)
    final egresosRealesRes = await DatabaseService.instance.query(
      "SELECT COALESCE(SUM(monto), 0) as total FROM gastos_fijos WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?)",
      [mesStr]
    );
    final double egresosReales = (egresosRealesRes.first['total'] as num?)?.toDouble() ?? 0.0;
    final double ahorroReal = (ingresos - egresosReales - cuotasTarjetas - suscripcionesMes).clamp(0, double.infinity);
    final double tasaAhorro = ingresos > 0 ? (ahorroReal / ingresos * 100) : 0.0;
    final double diferenciaSuperavit = disponibleReal > 0 ? (ahorroReal - disponibleReal) : 0.0;
    final eficienciaAhorro = {
      'superavit_estimado': disponibleReal > 0 ? disponibleReal : 0.0,
      'ahorro_real': ahorroReal,
      'egresos_reales': egresosReales,
      'tasa_ahorro': tasaAhorro,
      'diferencia': diferenciaSuperavit,
      'ingresos': ingresos,
    };

    return {
      'termometro': termometro,
      'radar_hormiga': radarHormiga,
      'simulador': simulador,
      'estres': estres,
      'interes_quemado': interesQuemado,
      'esclavitud_financiera': esclavitudFinanciera,
      'dependencia_tarjetas': dependenciaTarjetas,
      'eficiencia_ahorro': eficienciaAhorro,
    };
  }
}
