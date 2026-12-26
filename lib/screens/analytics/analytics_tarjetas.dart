part of '../analytics_screen.dart';

/// Tarjetas de métricas de la pantalla de Analítica (termómetro, calendario
/// de estrés, interés quemado, endeudamiento, radar hormiga, flujo de caja).
extension _AnalyticsTarjetas on _AnalyticsScreenState {
  // ─── Termómetro ─────────────────────────────────────────────────────────────

  Widget _buildTermometroCard(Map<String, dynamic> t) {
    final double diario = (t['diario_seguro'] as num?)?.toDouble() ?? 0.0;
    final double semanal = (t['semanal_seguro'] as num?)?.toDouble() ?? 0.0;
    final double disponible = (t['disponible_real'] as num?)?.toDouble() ?? 0.0;
    final double comprometido = (t['saldo_comprometido'] as num?)?.toDouble() ?? 0.0;
    final double ingresos = (t['ingresos'] as num?)?.toDouble() ?? 0.0;
    final int dias = (t['dias_restantes'] as int?) ?? 1;
    final String estado = t['estado'] as String? ?? 'Sano';

    Color cEstado = AppTheme.secondary;
    if (estado == 'Déficit') cEstado = AppTheme.colorGastos;
    if (estado == 'Ajustado') cEstado = AppTheme.colorDeudas;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.bgCard, AppTheme.primary.withAlpha(12)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.primary.withAlpha(80), width: 1.5),
        boxShadow: [BoxShadow(color: AppTheme.primary.withAlpha(18), blurRadius: 12, offset: const Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppTheme.primary.withAlpha(30), shape: BoxShape.circle),
                  child: Icon(Icons.local_fire_department_rounded, color: AppTheme.primary, size: 20),
                ),
                const SizedBox(width: 10),
                Text('Plata Libre de Culpa', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: AppTheme.textPrimary)),
              ]),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: cEstado.withAlpha(30), borderRadius: BorderRadius.circular(AppTheme.radiusMd), border: Border.all(color: cEstado)),
                child: Text(estado.toUpperCase(), style: TextStyle(color: cEstado, fontWeight: FontWeight.bold, fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Presupuesto diario seguro de aquí a fin de mes:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(formatCOP(diario), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 26, fontWeight: FontWeight.w800)),
              const SizedBox(width: 6),
              Text('/ día', style: TextStyle(color: AppTheme.textMuted, fontSize: 13, fontWeight: FontWeight.w600)),
              const Spacer(),
              Text('${formatCOP(semanal)} / sem', style: AppTheme.monoStyle(color: AppTheme.primary, fontSize: 13, fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 16),
          Divider(color: AppTheme.borderLight, height: 1),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildMetricItem('Ingresos Mes', formatCOP(ingresos), AppTheme.textPrimary),
              _buildMetricItem('Comprometido', '-${formatCOP(comprometido)}', AppTheme.colorGastos),
              _buildMetricItem('Libre ($dias días)', formatCOP(disponible), cEstado),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMetricItem(String label, String value, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
        const SizedBox(height: 3),
        Text(value, style: AppTheme.monoStyle(color: color, fontSize: 13, fontWeight: FontWeight.w700)),
      ],
    );
  }

  // ─── Calendario de Estrés de Efectivo ──────────────────────────────────────

  Widget _buildCalendarioEstresCard(Map<String, dynamic> estres) {
    final int diaInicio = estres['dia_inicio'] as int? ?? 10;
    final int diaFin = estres['dia_fin'] as int? ?? 18;
    final int diaPico = estres['dia_pico'] as int? ?? 15;
    final double presionMonto = (estres['presion_monto'] as num?)?.toDouble() ?? 0.0;
    final double presionPct = (estres['presion_pct'] as num?)?.toDouble() ?? 0.0;
    final bool alerta = estres['alerta'] as bool? ?? false;
    final Map<String, dynamic> mapaDias = (estres['mapa_dias'] as Map<String, dynamic>?) ?? {};

    final Color mainColor = alerta ? AppTheme.colorDeudas : AppTheme.secondary;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: mainColor.withAlpha(25), shape: BoxShape.circle),
                child: Icon(Icons.bolt_rounded, color: mainColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alerta ? 'Zona de Alta Presión: Días $diaInicio - $diaFin' : 'Flujo de Pagos Equilibrado',
                        style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: mainColor)),
                    Text('Concentración: ${presionPct.toStringAsFixed(0)}% de los ingresos — ${formatCOP(presionMonto)}',
                        style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Mini-calendario visual de días 1-30
          _buildMiniCalendar(mapaDias, diaInicio, diaFin, diaPico),
          if (alerta) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.colorDeudas.withAlpha(18),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Row(
                children: [
                  Icon(Icons.tips_and_updates_rounded, size: 16, color: AppTheme.colorDeudas),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Reserva fondos antes del día $diaInicio. Día de mayor pago: día $diaPico.',
                      style: TextStyle(color: AppTheme.colorDeudas, fontSize: 11, fontWeight: FontWeight.w600))),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniCalendar(Map<String, dynamic> mapaDias, int diaInicio, int diaFin, int diaPico) {
    double maxMonto = 0.0;
    for (var v in mapaDias.values) {
      final m = (v as num?)?.toDouble() ?? 0.0;
      if (m > maxMonto) maxMonto = m;
    }

    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: List.generate(30, (i) {
        final dia = i + 1;
        final monto = (mapaDias[dia.toString()] as num?)?.toDouble() ?? 0.0;
        final bool isHot = diaInicio <= dia && dia <= diaFin;
        final bool isPico = dia == diaPico;
        final double intensity = maxMonto > 0 ? monto / maxMonto : 0.0;

        Color bgColor = AppTheme.bgCardLight;
        Color textColor = AppTheme.textMuted;
        if (monto > 0) {
          bgColor = isHot
              ? AppTheme.colorDeudas.withAlpha((80 + 100 * intensity).toInt().clamp(0, 255))
              : AppTheme.primary.withAlpha((40 + 80 * intensity).toInt().clamp(0, 255));
          textColor = isHot ? Colors.white : AppTheme.primary;
        }
        if (isPico) {
          bgColor = AppTheme.colorGastos;
          textColor = Colors.white;
        }

        return Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            border: isPico ? Border.all(color: AppTheme.colorGastos, width: 2) : null,
          ),
          child: Center(
            child: Text(
              '$dia',
              style: TextStyle(fontSize: 11, fontWeight: isPico ? FontWeight.w900 : FontWeight.w600, color: textColor),
            ),
          ),
        );
      }),
    );
  }

  // ─── Interés Quemado ────────────────────────────────────────────────────────

  Widget _buildInteresQuemadoCard(Map<String, dynamic> data) {
    final double totalMes = (data['total_mensual'] as num?)?.toDouble() ?? 0.0;
    final double totalAnual = (data['total_anual'] as num?)?.toDouble() ?? 0.0;
    final double pctIngresos = (data['pct_de_ingresos'] as num?)?.toDouble() ?? 0.0;
    final List<dynamic> porBanco = data['por_banco'] as List<dynamic>? ?? [];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.bgCard, AppTheme.colorGastos.withAlpha(8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.colorGastos.withAlpha(60)),
        boxShadow: [BoxShadow(color: AppTheme.colorGastos.withAlpha(15), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: AppTheme.colorGastos.withAlpha(25), shape: BoxShape.circle),
                child: Icon(Icons.local_fire_department_rounded, color: AppTheme.colorGastos, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('Dinero regalado al banco este mes:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(formatCOP(totalMes), style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('/ mes', style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _buildBadge('${formatCOP(totalAnual)} / año', AppTheme.colorGastos),
              const SizedBox(width: 8),
              _buildBadge('${pctIngresos.toStringAsFixed(1)}% de tus ingresos', AppTheme.colorDeudas),
            ],
          ),
          if (porBanco.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(color: AppTheme.borderLight, height: 1),
            const SizedBox(height: 14),
            ...porBanco.take(3).map((b) {
              final banco = b['banco'] as String? ?? '';
              final interesMes = (b['interes_mes'] as num?)?.toDouble() ?? 0.0;
              final saldo = (b['saldo'] as num?)?.toDouble() ?? 0.0;
              final color = hexToColor(b['color'] as String? ?? '#9CA3AF');
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(banco, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                        Text('Saldo: ${formatCOP(saldo)}', style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                      ],
                    )),
                    Text(formatCOP(interesMes), style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 13, fontWeight: FontWeight.w700)),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ─── Días de Esclavitud Financiera ─────────────────────────────────────────

  Widget _buildEsclavitudFinancieraCard(Map<String, dynamic> data) {
    final double diasComprometidos = (data['dias_comprometidos'] as num?)?.toDouble() ?? 0.0;
    final double diasLibres = (data['dias_libres'] as num?)?.toDouble() ?? 0.0;
    final double diasCuotas = (data['dias_en_cuotas_tarjeta'] as num?)?.toDouble() ?? 0.0;
    final double diasGastos = (data['dias_en_gastos_fijos'] as num?)?.toDouble() ?? 0.0;
    final double pctLibertad = (data['pct_libertad'] as num?)?.toDouble() ?? 0.0;
    final double ingresoDiario = (data['ingreso_diario'] as num?)?.toDouble() ?? 0.0;

    Color libertadColor = AppTheme.secondary;
    if (pctLibertad < 30) {
      libertadColor = AppTheme.colorGastos;
    } else if (pctLibertad < 50) {
      libertadColor = AppTheme.colorDeudas;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: libertadColor.withAlpha(25), shape: BoxShape.circle),
                child: Icon(Icons.hourglass_bottom_rounded, color: libertadColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Días de trabajo dedicados a obligaciones', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                    Text('Ingreso diario: ${formatCOP(ingresoDiario)}',
                        style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          // Visualización de los 30 días
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${diasGastos.toStringAsFixed(1)} días', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('en Gastos Fijos', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  ],
                ),
              ),
              Container(width: 1, height: 36, color: AppTheme.borderLight),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(left: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${diasCuotas.toStringAsFixed(1)} días', style: AppTheme.monoStyle(color: AppTheme.colorDeudas, fontSize: 18, fontWeight: FontWeight.w800)),
                      Text('en Cuotas TC', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // Barra visual de distribución
          _buildDiasBarra(diasGastos, diasCuotas, diasLibres),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('${diasComprometidos.toStringAsFixed(1)} días ocupados', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
              Text('${diasLibres.toStringAsFixed(1)} días LIBRES', style: TextStyle(color: libertadColor, fontSize: 11, fontWeight: FontWeight.w700)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDiasBarra(double diasGastos, double diasCuotas, double diasLibres) {
    final total = diasGastos + diasCuotas + diasLibres;
    if (total <= 0) return const SizedBox.shrink();
    final double pGastos = diasGastos / total;
    final double pCuotas = diasCuotas / total;
    final double pLibres = diasLibres / total;
    return ClipRRect(
      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
      child: SizedBox(
        height: 12,
        child: Row(
          children: [
            Flexible(flex: (pGastos * 100).toInt(), child: Container(color: AppTheme.colorGastos)),
            Flexible(flex: (pCuotas * 100).toInt(), child: Container(color: AppTheme.colorDeudas)),
            Flexible(flex: (pLibres * 100).toInt(), child: Container(color: AppTheme.secondary)),
          ],
        ),
      ),
    );
  }

  // ─── Dependencia por Tarjeta ────────────────────────────────────────────────

  Widget _buildDependenciaTarjetasCard(Map<String, dynamic> data) {
    final List<dynamic> lista = data['lista'] as List<dynamic>? ?? [];
    final double totalDeuda = (data['total_deuda'] as num?)?.toDouble() ?? 0.0;
    final double pctIngCuotas = (data['pct_ingresos_cuotas'] as num?)?.toDouble() ?? 0.0;

    Color riesgoColor = AppTheme.secondary;
    if (pctIngCuotas > 40) {
      riesgoColor = AppTheme.colorGastos;
    } else if (pctIngCuotas > 25) {
      riesgoColor = AppTheme.colorDeudas;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(color: AppTheme.colorAhorros.withAlpha(25), shape: BoxShape.circle),
                  child: Icon(Icons.credit_card_rounded, color: AppTheme.colorAhorros, size: 20),
                ),
                const SizedBox(width: 10),
                Text('Carga por Banco', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textPrimary)),
              ]),
              _buildBadge('${pctIngCuotas.toStringAsFixed(0)}% de ingresos', riesgoColor),
            ],
          ),
          const SizedBox(height: 6),
          Text('Deuda total activa: ${formatCOP(totalDeuda)}',
              style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
          if (lista.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No hay cuotas activas de tarjeta este mes.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            )
          else ...[
            const SizedBox(height: 16),
            ...lista.map((item) {
              final banco = item['banco'] as String? ?? '';
              final cuotaMes = (item['cuota_mes'] as num?)?.toDouble() ?? 0.0;
              final saldo = (item['saldo_total'] as num?)?.toDouble() ?? 0.0;
              final pctIngresos = (item['pct_ingresos'] as num?)?.toDouble() ?? 0.0;
              final pctDeuda = (item['pct_deuda_total'] as num?)?.toDouble() ?? 0.0;
              // legible(): RappiCard es #111111 y desaparecía sobre fondo oscuro.
              final color = AppTheme.legible(hexToColor(item['color'] as String? ?? '#9CA3AF'));
              final mesCuota = item['mes_cuota'] as String?;
              final etiquetaCuota = mesCuota != null ? 'Cuota ${formatMes(mesCuota).split(' ').first.substring(0, 3).toLowerCase()}' : 'Cuota';
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(banco, style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: AppTheme.textPrimary))),
                        Text('$etiquetaCuota: ${formatCOP(cuotaMes)}', style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(children: [
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: (pctDeuda / 100).clamp(0.0, 1.0),
                            minHeight: 6,
                            backgroundColor: AppTheme.borderLight,
                            valueColor: AlwaysStoppedAnimation<Color>(color),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text('${pctDeuda.toStringAsFixed(0)}%', style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                    const SizedBox(height: 2),
                    Text('Saldo: ${formatCOP(saldo)} — Cuota toma ${pctIngresos.toStringAsFixed(0)}% de tus ingresos',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // ─── Eficiencia de Ahorro ───────────────────────────────────────────────────

  Widget _buildEficienciaAhorroCard(Map<String, dynamic> data) {
    final double superavit = (data['superavit_estimado'] as num?)?.toDouble() ?? 0.0;
    final double ahorroReal = (data['ahorro_real'] as num?)?.toDouble() ?? 0.0;
    final double tasa = (data['tasa_ahorro'] as num?)?.toDouble() ?? 0.0;
    final double ingresos = (data['ingresos'] as num?)?.toDouble() ?? 0.0;

    Color tasaColor = AppTheme.secondary;
    if (tasa < 10) {
      tasaColor = AppTheme.colorGastos;
    } else if (tasa < 20) {
      tasaColor = AppTheme.colorDeudas;
    }

    final String mensaje = tasa >= 20
        ? 'Excelente disciplina financiera. Sigue así.'
        : tasa >= 10
            ? 'Ahorro moderado. Intenta reducir gastos variables.'
            : 'Tasa de ahorro baja. Revisa tus gastos este mes.';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppTheme.bgCard, tasaColor.withAlpha(8)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: tasaColor.withAlpha(60)),
        boxShadow: [BoxShadow(color: tasaColor.withAlpha(15), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: tasaColor.withAlpha(25), shape: BoxShape.circle),
                child: Icon(Icons.savings_rounded, color: tasaColor, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(child: Text('Tasa real de ahorro del mes', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12))),
              Text('${tasa.toStringAsFixed(1)}%', style: AppTheme.monoStyle(color: tasaColor, fontSize: 22, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            child: LinearProgressIndicator(
              value: (tasa / 100).clamp(0.0, 1.0),
              minHeight: 10,
              backgroundColor: AppTheme.borderLight,
              valueColor: AlwaysStoppedAnimation<Color>(tasaColor),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: _buildMetricItem('Ingresos', formatCOP(ingresos), AppTheme.textPrimary)),
              Expanded(child: _buildMetricItem('Superávit estimado', formatCOP(superavit), AppTheme.primary)),
              Expanded(child: _buildMetricItem('Ahorro real', formatCOP(ahorroReal), tasaColor)),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: tasaColor.withAlpha(15), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
            child: Row(
              children: [
                Icon(Icons.lightbulb_rounded, color: tasaColor, size: 14),
                const SizedBox(width: 8),
                Expanded(child: Text(mensaje, style: TextStyle(color: tasaColor, fontSize: 11, fontWeight: FontWeight.w600))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ─── Endeudamiento ──────────────────────────────────────────────────────────

  Widget _buildEndeudamientoCard(double pct, String nivel, Map<String, dynamic> provider) {
    final color = AppTheme.colorPorRiesgo(nivel);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Deuda vs Activos', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w500)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                child: Text(nivel == 'Bajo' ? 'Saludable' : 'Riesgo $nivel',
                    style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text('${pct.toStringAsFixed(1)}%', style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700)),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            child: LinearProgressIndicator(
              value: (pct / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: AppTheme.borderLight,
              valueColor: AlwaysStoppedAnimation<Color>(color),
            ),
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('0%', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
              Text('Riesgo ( >60% )', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
            ],
          ),
          Divider(height: 28, color: AppTheme.borderLight),
          Row(
            children: [
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.secondary)),
                    const SizedBox(width: 6),
                    Text('A Favor', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w500)),
                  ]),
                  const SizedBox(height: 4),
                  Text(formatCOP((provider['cuentas_por_cobrar'] as num?)?.toDouble() ?? 0.0),
                      style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15)),
                ],
              )),
              Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.colorGastos)),
                    const SizedBox(width: 6),
                    Text('Cuentas x Pagar', style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w500)),
                  ]),
                  const SizedBox(height: 4),
                  Text(formatCOP((provider['deuda_tarjetas'] as num?)?.toDouble() ?? 0.0),
                      style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 15)),
                ],
              )),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Resumen Cards ──────────────────────────────────────────────────────────

  Widget _buildResumenCards(double ingresos, double egresos) {
    return Row(
      children: [
        Expanded(child: _buildResumenCard('Ingresos', ingresos, Icons.arrow_upward_rounded, AppTheme.colorIngresos, '+12.5%', true)),
        const SizedBox(width: 12),
        Expanded(child: _buildResumenCard('Gastos', egresos, Icons.arrow_downward_rounded, AppTheme.colorGastos, '-2.4%', false)),
      ],
    );
  }

  Widget _buildResumenCard(String label, double monto, IconData icon, Color color, String pct, bool up) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(4), blurRadius: 4, offset: const Offset(0, 1))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32, height: 32,
            decoration: BoxDecoration(color: color.withAlpha(20), shape: BoxShape.circle),
            child: Icon(icon, color: color, size: 18),
          ),
          const SizedBox(height: 12),
          Text(label, style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          FittedBox(fit: BoxFit.scaleDown, child: Text(formatCOP(monto), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 16))),
          const SizedBox(height: 6),
          Row(children: [
            Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded, color: color, size: 12),
            const SizedBox(width: 2),
            Text(pct, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600)),
          ]),
        ],
      ),
    );
  }

  // ─── Radar Hormiga ──────────────────────────────────────────────────────────

  Widget _buildRadarHormigaCard(Map<String, dynamic> radar) {
    final double anual = (radar['total_anual'] as num?)?.toDouble() ?? 0.0;
    final List<dynamic> lista = radar['lista'] as List<dynamic>? ?? [];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(Icons.bug_report_rounded, color: AppTheme.colorGastos, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text('Fuga anual detectada: ${formatCOP(anual)} / año',
                style: TextStyle(color: AppTheme.colorGastos, fontWeight: FontWeight.w700, fontSize: 13))),
          ]),
          const SizedBox(height: 14),
          if (lista.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text('¡Excelente! No hemos detectado suscripciones ni gastos hormiga recurrentes.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: lista.length > 5 ? 5 : lista.length,
              separatorBuilder: (_, _) => Divider(color: AppTheme.borderLight, height: 16),
              itemBuilder: (context, idx) {
                final item = lista[idx] as Map<String, dynamic>;
                final nombre = item['nombre'] as String? ?? '';
                final cant = item['cantidad'] as int? ?? 1;
                final tot = (item['total'] as num?)?.toDouble() ?? 0.0;
                final an = (item['anualizado'] as num?)?.toDouble() ?? 0.0;
                return Row(
                  children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.colorDeudas)),
                    const SizedBox(width: 10),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(nombre, style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 13)),
                      Text('$cant registro${cant > 1 ? 's' : ''} en este ciclo', style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                    ])),
                    Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                      Text(formatCOP(tot), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                      Text('${formatCOP(an)} / año', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 11, fontWeight: FontWeight.w700)),
                    ]),
                  ],
                );
              },
            ),
        ],
      ),
    );
  }

  // ─── Flujo de Caja (Bar Chart) ──────────────────────────────────────────────

  Widget _buildBarChart(List<dynamic> data) {
    double maxY = 0;
    for (var d in data) {
      maxY = math.max(maxY, (d['ingresos'] as num).toDouble());
      maxY = math.max(maxY, (d['egresos'] as num).toDouble());
    }
    if (maxY == 0) maxY = 10000;

    return Container(
      height: 230,
      padding: const EdgeInsets.all(16).copyWith(bottom: 8),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: maxY * 1.2,
          barTouchData: BarTouchData(
            enabled: true,
            touchTooltipData: BarTouchTooltipData(getTooltipColor: (_) => AppTheme.textPrimary),
          ),
          titlesData: FlTitlesData(
            show: true,
            bottomTitles: AxisTitles(sideTitles: SideTitles(
              showTitles: true,
              interval: 1,
              getTitlesWidget: (value, meta) {
                if (value != value.toInt() || value.toInt() < 0 || value.toInt() >= data.length) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(data[value.toInt()]['label'], style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w500)),
                );
              },
            )),
            leftTitles: AxisTitles(sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 36,
              getTitlesWidget: (val, meta) {
                if (val == 0) return const SizedBox.shrink();
                return Text('\$${(val / 1000).toStringAsFixed(0)}k', style: TextStyle(color: AppTheme.textMuted, fontSize: 10));
              },
            )),
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          ),
          gridData: FlGridData(show: true, drawVerticalLine: false,
              getDrawingHorizontalLine: (_) => FlLine(color: AppTheme.grid, strokeWidth: 1)),
          borderData: FlBorderData(show: false),
          barGroups: List.generate(data.length, (i) {
            final double ingresos = (data[i]['ingresos'] as num).toDouble();
            final double egresos = (data[i]['egresos'] as num).toDouble();
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(toY: ingresos, color: AppTheme.colorIngresos, width: 8, borderRadius: BorderRadius.circular(4)),
                BarChartRodData(toY: egresos, color: AppTheme.colorGastos, width: 8, borderRadius: BorderRadius.circular(4)),
              ],
            );
          }),
        ),
      ),
    );
  }
}

// ─── Section Title ───────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  final String title;
  const _SectionTitle({required this.title});

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: AppTheme.textPrimary, letterSpacing: -0.2),
    );
  }
}
