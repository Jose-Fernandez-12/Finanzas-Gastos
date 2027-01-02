part of '../finanzas_screen.dart';

// ── Resumen (tablero: «Deuda total» / «Cupo disponible» + barra de uso) ──

class _ResumenDeuda extends StatelessWidget {
  final double enCuentas;
  final double deuda;
  final double cupoTotal;
  final double cupoDisponible;
  final int numTarjetas;

  const _ResumenDeuda({
    required this.enCuentas,
    required this.deuda,
    required this.cupoTotal,
    required this.cupoDisponible,
    required this.numTarjetas,
  });

  @override
  Widget build(BuildContext context) {
    final uso = cupoTotal > 0 ? (deuda / cupoTotal).clamp(0.0, 1.0) : 0.0;
    return GTarjeta(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(child: _Dato(etiqueta: 'Deuda total', valor: formatCOP(deuda), color: AppTheme.textPrimary)),
              Expanded(child: _Dato(etiqueta: 'Cupo disponible', valor: formatCOP(cupoDisponible), color: AppTheme.textPrimary)),
            ],
          ),
          if (numTarjetas > 0) ...[
            const SizedBox(height: 14),
            GBarra(valor: uso, color: AppTheme.primary, semantica: 'Uso del cupo'),
            const SizedBox(height: 8),
            Text(
              'Usas ${(uso * 100).round()}% de ${formatCOP(cupoTotal)} entre $numTarjetas ${numTarjetas == 1 ? 'tarjeta' : 'tarjetas'}',
              style: AppTheme.cuerpoSecundario,
            ),
          ],
          // Lo que no está en el tablero: saldo de cuentas de débito, billeteras y efectivo.
          const SizedBox(height: 12),
          Divider(height: 1, color: AppTheme.borderSoft),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: Text('En tus cuentas', style: AppTheme.cuerpoSecundario)),
              GCifra(formatCOP(enCuentas), color: AppTheme.posColor, tamano: 15, peso: FontWeight.w700),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Deuda por tarjeta (tablero: donut «Reparto de la deuda por tarjeta») ──

class _DeudaPorTarjeta extends StatelessWidget {
  final List<TarjetaCredito> tarjetas;
  final double deuda;

  const _DeudaPorTarjeta({required this.tarjetas, required this.deuda});

  @override
  Widget build(BuildContext context) {
    final items = <({String nombre, double valor, Color color})>[];
    for (var i = 0; i < tarjetas.length; i++) {
      final v = tarjetas[i].cupoTotal - tarjetas[i].cupoDisponible;
      if (v > 0) items.add((nombre: tarjetas[i].nombreTarjeta, valor: v, color: AppTheme.chart(i + 1)));
    }
    return GTarjeta(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GEtiqueta('Deuda por tarjeta'),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 104,
                height: 104,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 36,
                      startDegreeOffset: -90,
                      sections: [
                        for (final it in items)
                          PieChartSectionData(color: it.color, value: it.valor, radius: 14, showTitle: false),
                      ],
                    )),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // El hueco mide 72: la cifra se reduce para no pisar el anillo.
                        SizedBox(
                          width: 60,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(formatCOP(deuda), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w700)),
                          ),
                        ),
                        Text('deuda', style: AppTheme.etiqueta),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final it in items)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: it.color, borderRadius: BorderRadius.circular(3))),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(it.nombre, maxLines: 1, overflow: TextOverflow.ellipsis, style: AppTheme.cuerpoSecundario),
                                  Text(formatCOP(it.valor),
                                      style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                            Text('${deuda > 0 ? (it.valor / deuda * 100).round() : 0}%',
                                style: AppTheme.monoStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Dato extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final Color color;

  const _Dato({required this.etiqueta, required this.valor, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        GEtiqueta(etiqueta),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: GCifra(valor, color: color, tamano: 18, peso: FontWeight.w700),
        ),
      ],
    );
  }
}

// ── Cuotas del mes ────────────────────────────────────────────────────────

class _CuotasResumenCard extends StatelessWidget {
  final double totalCuotas;
  final int count;
  final VoidCallback? onPagarCuotas;

  const _CuotasResumenCard({
    required this.totalCuotas,
    required this.count,
    this.onPagarCuotas,
  });

  @override
  Widget build(BuildContext context) {
    // Tablero: `section.card` con etiqueta, cifra grande, texto y botón primario de bloque.
    return GTarjeta(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Cuotas del mes', style: AppTheme.etiqueta),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatCOP(totalCuotas),
              style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            count == 0
                ? 'No tienes cuotas pendientes este mes'
                : '$count ${count == 1 ? 'compra con cuota este mes' : 'compras con cuota este mes'}',
            style: AppTheme.cuerpoSecundario,
          ),
          if (count > 0 && onPagarCuotas != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                minimumSize: const Size.fromHeight(48),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
              ),
              icon: const Icon(Icons.check_rounded, size: 18),
              label: const Text('Pagar cuotas', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              onPressed: onPagarCuotas,
            ),
          ],
        ],
      ),
    );
  }
}

// ── Filtro Activas / Pagadas ──────────────────────────────────────────────

class _SubTabBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  static const _labels = ['Activas', 'Pagadas'];

  const _SubTabBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      children: [
        for (var i = 0; i < _labels.length; i++)
          GChip(texto: _labels[i], seleccionado: i == selected, onTap: () => onSelect(i)),
      ],
    );
  }
}

// ── Compras en cuotas ─────────────────────────────────────────────────────

class _ComprasList extends ConsumerWidget {
  final List<Map<String, dynamic>> compras;
  final bool isPagadas;
  final VoidCallback? onRefresh;

  const _ComprasList({
    required this.compras,
    this.isPagadas = false,
    this.onRefresh,
  });

  Color _parseColor(String? hexString) {
    if (hexString == null || hexString.isEmpty) return AppTheme.primary;
    final hex = hexString.replaceAll('#', '');
    try {
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return AppTheme.primary;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return GLista(
      filas: [
        for (final c in compras) _fila(context, ref, c),
      ],
    );
  }

  Widget _fila(BuildContext context, WidgetRef ref, Map<String, dynamic> c) {
    final numCuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
    // Una compra saldada llega con su última cuota como actual: ya no falta ninguna.
    final cuotaActual = isPagadas ? numCuotas + 1 : (c['cuota_actual'] as num?)?.toInt() ?? 1;
    final pct = avanceCuotas(cuotaActual, numCuotas);
    final valorCuota = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;
    final tarjetaNombre = c['nombre_tarjeta']?.toString() ?? '';
    final color = AppTheme.legible(_parseColor(c['tarjeta_color']?.toString()));
    final tasaMensual = (c['tasa_interes_mensual'] as num?)?.toDouble() ?? 0.0;
    final tasaStr = (tasaMensual * 100).toStringAsFixed(0);

    void abrir() {
      if (c['tarjeta_obj'] == null) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => TarjetaDetalleScreen(
            tarjeta: c['tarjeta_obj'],
            initialCompraId: c['id'],
          ),
        ),
      ).then((_) => onRefresh?.call());
    }

    return InkWell(
      onTap: abrir,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: color.withAlpha(36),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Icon(Icons.credit_card_rounded, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    c['descripcion']?.toString() ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: AppTheme.textPrimary),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$tarjetaNombre · ${cuotaActual - 1} de $numCuotas cuotas · ${formatCOP(valorCuota)}/mes · $tasaStr% int.',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTheme.cuerpoSecundario,
                  ),
                  const SizedBox(height: 8),
                  GBarra(valor: pct, color: color, semantica: 'Cuotas pagadas'),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // Tablero: saldo de la compra y cuotas que faltan.
                GCifra(formatCOP((c['saldo_capital'] as num?)?.toDouble() ?? valorCuota), tamano: 15, peso: FontWeight.w700),
                Text(
                  (numCuotas - cuotaActual + 1) > 0 ? 'faltan ${numCuotas - cuotaActual + 1}' : 'saldada',
                  style: AppTheme.cuerpoSecundario,
                ),
                if (!isPagadas) ...[
                  const SizedBox(height: 8),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: AppTheme.onPrimary,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      minimumSize: const Size(44, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                    ),
                    onPressed: () => _promptPagoCuotaDirecta(context, ref, c, onRefresh),
                    child: const Text('Pagar', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Helper para pago directo de una cuota ─────────────────────────────────

Future<void> _promptPagoCuotaDirecta(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> c,
  VoidCallback? onRefresh,
) async {
  final tarjetaId = (c['tarjeta_id'] as num?)?.toInt() ?? 0;
  final compraId = (c['id'] as num?)?.toInt() ?? 0;
  var cuotaId = (c['cuota_id'] as num?)?.toInt();
  final montoCuota = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;
  final desc = c['descripcion']?.toString() ?? 'Compra';
  final cuotaActual = (c['cuota_actual'] as num?)?.toInt() ?? 1;
  final numCuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;

  if (cuotaId == null || cuotaId <= 0) {
    final comprasTarjeta = await TarjetasDao.instance.getComprasTarjeta(tarjetaId);
    final compraOb = comprasTarjeta.firstWhere((x) => x.id == compraId, orElse: () => comprasTarjeta.first);
    final cuotas = compraOb.cuotas ?? [];
    final pendiente = cuotas.firstWhere((q) => q.estado == 'PENDIENTE', orElse: () => cuotas.first);
    cuotaId = pendiente.id;
  }

  final mes = mesActual();
  final sobres = await SobresRepository.obtenerSobresDelMes(mes);
  final cuentas = await CuentasDao.cuentasConSaldo();
  int? sobreSeleccionadoId;
  int? cuentaSeleccionadaId;

  if (sobres.isNotEmpty) {
    for (var s in sobres) {
      if (s.nombre.toLowerCase().contains('deuda') || s.nombre.toLowerCase().contains('tarjeta')) {
        sobreSeleccionadoId = s.id;
        break;
      }
    }
  }

  if (!context.mounted) return;

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.payment_rounded,
          titulo: 'Confirmar pago de cuota',
          detalle: '$desc (Cuota $cuotaActual de $numCuotas)',
          contenido: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.bgCanvas,
                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Monto a pagar:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                    Text(
                      formatCOP(montoCuota),
                      style: AppTheme.monoStyle(color: AppTheme.colorIngresos, fontWeight: FontWeight.w800, fontSize: 16),
                    ),
                  ],
                ),
              ),
              if (cuentas.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('¿De qué cuenta sale? (opcional):', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                DropdownButtonFormField<int?>(
                  initialValue: cuentaSeleccionadaId,
                  isExpanded: true,
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm), borderSide: BorderSide(color: AppTheme.borderLight)),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis)),
                    ...cuentas.map((c) => DropdownMenuItem<int?>(
                      value: c['id'] as int,
                      child: Text('${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})', overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (v) => setDialogState(() => cuentaSeleccionadaId = v),
                ),
              ],
              if (sobres.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text('Descontar de un sobre:', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 6),
                DropdownButtonFormField<int?>(
                  initialValue: sobreSeleccionadoId,
                  isExpanded: true,
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm), borderSide: BorderSide(color: AppTheme.borderLight)),
                  ),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('No descontar de ningún sobre', overflow: TextOverflow.ellipsis)),
                    ...sobres.map((s) => DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text('${s.nombre} (${formatCOP(s.disponible)})', overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (v) => setDialogState(() => sobreSeleccionadoId = v),
                ),
              ],
            ],
          ),
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Confirmar pago',
          colorPrincipal: AppTheme.colorIngresos,
          onSecundario: () => Navigator.pop(ctx),
          onPrincipal: () async {
            Navigator.pop(ctx);
            await LocalRepository.instance.pagarCuota(
              tarjetaId,
              compraId,
              cuotaId!,
              cuentaId: cuentaSeleccionadaId,
            );
            if (sobreSeleccionadoId != null) {
              await SobresRepository.registrarGastoDirecto(
                sobreSeleccionadoId!,
                montoCuota,
                'Pago Cuota Tarjeta - $desc',
              );
            }
            ref.refrescarDatos();
            if (onRefresh != null) onRefresh();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Cuota $cuotaActual de "$desc" pagada exitosamente.'),
                  backgroundColor: AppTheme.success,
                ),
              );
            }
          },
        ),
      ),
    ),
  );
}

// ── Metas de ahorro ───────────────────────────────────────────────────────

class _MetasList extends StatelessWidget {
  final List<BolsilloAhorro> ahorros;
  const _MetasList({required this.ahorros});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        for (final a in ahorros) ...[
          GTarjeta(
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AhorrosScreen())),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.nombre,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                      ),
                    ),
                    Text(
                      '${((a.metaMonto > 0 ? (a.montoActual / a.metaMonto).clamp(0.0, 1.0) : 0.0) * 100).round()}%',
                      style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${formatCOP(a.montoActual)} de ${formatCOP(a.metaMonto)}',
                  style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 10),
                GBarra(
                  valor: a.metaMonto > 0 ? a.montoActual / a.metaMonto : 0.0,
                  color: AppTheme.posColor,
                  semantica: 'Avance de la meta ${a.nombre}',
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

// ── Cuentas por cobrar ────────────────────────────────────────────────────

class _CuentasCobrarCard extends StatelessWidget {
  final double total;
  final int count;
  const _CuentasCobrarCard({required this.total, required this.count});

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      child: Row(
        children: [
          GIcono(Icons.people_rounded, tono: GTono.entrada),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GEtiqueta('Total pendiente'),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: GCifra(formatCOP(total), color: AppTheme.posColor, tamano: 20, peso: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count ${count == 1 ? 'deudor activo' : 'deudores activos'}',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
        ],
      ),
    );
  }
}

// ── Estado vacío de sección ───────────────────────────────────────────────

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptySection({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      child: Row(
        children: [
          Icon(icon, color: AppTheme.textMuted, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Text(message, style: TextStyle(fontSize: 14, color: AppTheme.textSecondary)),
          ),
        ],
      ),
    );
  }
}
