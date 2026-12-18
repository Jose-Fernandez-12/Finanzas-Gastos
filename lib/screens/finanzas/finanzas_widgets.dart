part of '../finanzas_screen.dart';

// ── Header ────────────────────────────────────────────────────────────────

class _FinanzasHeader extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        left: 16,
        right: 16,
        bottom: 8,
      ),
      child: Text(
        'Finanzas',
        style: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          color: AppTheme.textPrimary,
        ),
      ),
    );
  }
}

class _TarjetaCard extends StatelessWidget {
  final TarjetaCredito tarjeta;
  final VoidCallback onTap;

  const _TarjetaCard({required this.tarjeta, required this.onTap});

  LinearGradient _gradient() {
    final hex = tarjeta.color.replaceAll('#', '');
    try {
      final base = Color(int.parse('FF$hex', radix: 16));
      final dark = Color.fromARGB(
        255,
        (base.r * 255.0 * 0.6).round(),
        (base.g * 255.0 * 0.6).round(),
        (base.b * 255.0 * 0.6).round(),
      );
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [dark, base],
      );
    } catch (_) {
      return AppTheme.cardDefaultGradient;
    }
  }

  @override
  Widget build(BuildContext context) {
    final deuda = tarjeta.cupoTotal - tarjeta.cupoDisponible;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: _gradient(),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(40),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        padding: const EdgeInsets.all(0),
        child: Stack(
          children: [
            // Decorative background blob
            Positioned(
              top: -40,
              right: -30,
              child: Container(
                width: 140,
                height: 140,
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(15),
                  shape: BoxShape.circle,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        tarjeta.nombreTarjeta.isNotEmpty ? tarjeta.nombreTarjeta : tarjeta.banco,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Icon(Icons.credit_card_rounded, color: Colors.white70, size: 22),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(8)),
                    child: const Text('CRÉDITO', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                  ),
                  const Spacer(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Disponible', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(
                      formatCOP(tarjeta.cupoDisponible),
                      style: AppTheme.monoStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text('Deuda', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(
                      formatCOP(deuda),
                      style: AppTheme.monoStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    ],
  ),
),
);
  }
}

class _ResumenChip extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _ResumenChip({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSoft),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600)),
        const SizedBox(height: 2),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, style: AppTheme.monoStyle(color: color, fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

class _EmptyTarjetas extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const _EmptySection(
    icon: Icons.credit_card_off_rounded,
    message: 'Sin tarjetas registradas. Agrégalas desde "+"',
  );
}

// ── Cuotas resumen ────────────────────────────────────────────────────────

// ── Cuotas resumen ────────────────────────────────────────────────────────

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
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.borderSoft),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            child: const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Cuotas Activas', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                FittedBox(
                  child: Text(
                    '${formatCOP(totalCuotas)} / mes',
                    style: AppTheme.monoStyle(
                      color: AppTheme.danger,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '$count compra${count != 1 ? 's' : ''} activa${count != 1 ? 's' : ''}',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          if (count > 0 && onPagarCuotas != null) ...[
            const SizedBox(width: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              icon: const Icon(Icons.flash_on_rounded, size: 14, color: Colors.white),
              label: const Text(
                'Pagar cuotas',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
              onPressed: onPagarCuotas,
            ),
          ],
        ],
      ),
    );
  }
}

// ── SubTabBar ────────────────────────────────────────────────────────────

class _SubTabBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  static const _labels = ['Activas', 'Pagadas'];

  const _SubTabBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: List.generate(_labels.length, (i) {
          final active = i == selected;
          return Padding(
            padding: EdgeInsets.only(right: i < _labels.length - 1 ? 8 : 0),
            child: GestureDetector(
              onTap: () => onSelect(i),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: active ? AppTheme.primary : AppTheme.bgCard,
                  borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                  border: Border.all(
                    color: active ? AppTheme.primary : AppTheme.borderLight,
                  ),
                ),
                child: Text(
                  _labels[i],
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: active ? Colors.white : AppTheme.textMuted,
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Compras list ──────────────────────────────────────────────────────────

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
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: compras.length,
      separatorBuilder: (_, _) => Divider(height: 1, color: AppTheme.borderLight),
      itemBuilder: (_, i) {
        final c = compras[i];
        final cuotaActual = (c['cuota_actual'] as num?)?.toInt() ?? 1;
        final numCuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
        final pct = (cuotaActual / numCuotas).clamp(0.0, 1.0);
        final valorCuota = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;
        final tarjetaNombre = c['nombre_tarjeta']?.toString() ?? '';
        final color = _parseColor(c['tarjeta_color']?.toString());
        final tasaMensual = (c['tasa_interes_mensual'] as num?)?.toDouble() ?? 0.0;
        final tasaStr = (tasaMensual * 100).toStringAsFixed(0);

        return GestureDetector(
          onTap: () {
            if (c['tarjeta_obj'] != null) {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => TarjetaDetalleScreen(
                    tarjeta: c['tarjeta_obj'],
                    initialCompraId: c['id'],
                  ),
                ),
              ).then((_) {
                if (onRefresh != null) onRefresh!();
              });
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            decoration: const BoxDecoration(color: Colors.transparent),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: color.withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(Icons.credit_card_rounded, color: color, size: 22),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        c['descripcion']?.toString() ?? '',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$tarjetaNombre · $numCuotas cuotas · $tasaStr% interés · Cuota $cuotaActual',
                        style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '\$${formatCOP(valorCuota).replaceAll('\$', '').trim()}',
                      style: AppTheme.monoStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    SizedBox(
                      width: 50,
                      height: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(2),
                        child: LinearProgressIndicator(
                          value: pct,
                          backgroundColor: AppTheme.borderSoft,
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ),
                    if (!isPagadas) ...[
                      const SizedBox(height: 8),
                      ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.colorIngresos,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                          elevation: 0,
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: () => _promptPagoCuotaDirecta(context, ref, c, onRefresh),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.check_circle_outline_rounded, size: 12, color: Colors.white),
                            SizedBox(width: 4),
                            Text('Pagar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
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
  int? sobreSeleccionadoId;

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
      builder: (ctx, setDialogState) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: AppTheme.primary.withAlpha(25),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.payment_rounded, color: AppTheme.primary, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Confirmar pago de cuota',
                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$desc (Cuota $cuotaActual de $numCuotas)',
              style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.bgCanvas,
                borderRadius: BorderRadius.circular(10),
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
            if (sobres.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text('Descontar de un sobre:', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<int?>(
                initialValue: sobreSeleccionadoId,
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: AppTheme.borderLight)),
                ),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('No descontar de ningún sobre')),
                  ...sobres.map((s) => DropdownMenuItem<int?>(
                    value: s.id,
                    child: Text('${s.nombre} (${formatCOP(s.disponible)})'),
                  )),
                ],
                onChanged: (v) => setDialogState(() => sobreSeleccionadoId = v),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.colorIngresos,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              await LocalRepository.instance.pagarCuota(tarjetaId, compraId, cuotaId!);
              if (sobreSeleccionadoId != null) {
                await SobresRepository.registrarGastoDirecto(
                  sobreSeleccionadoId!,
                  montoCuota,
                  'Pago Cuota Tarjeta - $desc',
                );
                ref.refrescarDatos();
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
            child: const Text('Confirmar Pago', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ),
  );
}


// ── Metas list ────────────────────────────────────────────────────────────

class _MetasList extends StatelessWidget {
  final List<BolsilloAhorro> ahorros;
  const _MetasList({required this.ahorros});

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 16),
      itemCount: ahorros.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (_, i) {
        final a = ahorros[i];
        final pct = a.metaMonto > 0
            ? (a.montoActual / a.metaMonto).clamp(0.0, 1.0)
            : 0.0;
        return GestureDetector(
          onTap: () {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AhorrosScreen()),
            );
          },
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppTheme.bgCard,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.borderSoft),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppTheme.warn.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.savings_rounded, color: AppTheme.warn, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        a.nombre,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(3),
                              child: LinearProgressIndicator(
                                value: pct,
                                minHeight: 6,
                                backgroundColor: AppTheme.borderSoft,
                                valueColor: const AlwaysStoppedAnimation<Color>(AppTheme.warn),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '${(pct * 100).toStringAsFixed(0)}%',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${formatCOP(a.montoActual)} / ${formatCOP(a.metaMonto)}',
                        style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

// ── Cuentas por cobrar card ────────────────────────────────────────────────

class _CuentasCobrarCard extends StatelessWidget {
  final double total;
  final int count;
  const _CuentasCobrarCard({required this.total, required this.count});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        border: Border.all(color: AppTheme.borderSoft),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppTheme.success.withAlpha(25),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            ),
            child: const Icon(Icons.people_rounded, color: AppTheme.success, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Total Pendiente', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                FittedBox(
                  child: Text(
                    formatCOP(total),
                    style: AppTheme.monoStyle(
                      color: AppTheme.success,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Text(
                  '$count deudor${count != 1 ? 'es' : ''} activo${count != 1 ? 's' : ''}',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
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

// ── Section Header ────────────────────────────────────────────────────────


// ── Empty Section ─────────────────────────────────────────────────────────

class _EmptySection extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptySection({required this.icon, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: AppTheme.bgCardWarm,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.borderSoft),
        ),
        child: Row(
          children: [
            Icon(icon, color: AppTheme.primary, size: 24),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                message,
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
