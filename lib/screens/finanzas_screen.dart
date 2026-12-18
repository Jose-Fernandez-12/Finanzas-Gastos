import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../core/dao/tarjetas_dao.dart';
import '../providers/tarjetas_provider.dart';
import '../providers/ahorros_provider.dart';
import '../providers/cuentas_cobrar_provider.dart';
import '../providers/presupuesto_provider.dart';
import '../providers/dashboard_provider.dart';
import '../models/tarjeta_credito.dart';
import '../models/bolsillo_ahorro.dart';
import '../models/cuenta_cobrar.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';
import 'tarjetas/tarjetas_screen.dart';
import 'ahorros_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'cuentas_screen.dart';
import '../core/dao/cuentas_dao.dart';

/// Pantalla unificada: Tarjetas + Ahorros + Cuentas por Cobrar
class FinanzasScreen extends ConsumerStatefulWidget {
  const FinanzasScreen({super.key});

  @override
  ConsumerState<FinanzasScreen> createState() => _FinanzasScreenState();
}

class _FinanzasScreenState extends ConsumerState<FinanzasScreen> {
  int _cardIndex = 0;
  bool _verPagadas = false;
  final _pageController = PageController();
  late Future<List<Map<String, dynamic>>> _cuentasFuture = CuentasDao.cuentasConSaldo();

  void _refrescarCuentas() => setState(() => _cuentasFuture = CuentasDao.cuentasConSaldo());

  void _menuAgregar(BuildContext context, List<Map<String, dynamic>> cuentas, VoidCallback alVolver) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.account_balance_rounded),
            title: const Text('Nueva cuenta'),
            subtitle: const Text('Débito, billetera (Nequi) o efectivo'),
            onTap: () async {
              Navigator.pop(ctx);
              if (await mostrarNuevaCuenta(context)) alVolver();
            },
          ),
          ListTile(
            leading: const Icon(Icons.credit_card_rounded),
            title: const Text('Tarjeta de crédito'),
            subtitle: const Text('Agregar o gestionar tarjetas de crédito'),
            onTap: () {
              Navigator.pop(ctx);
              Navigator.push(context, MaterialPageRoute(builder: (_) => const TarjetasScreen())).then((_) => alVolver());
            },
          ),
          if (cuentas.length >= 2)
            ListTile(
              leading: const Icon(Icons.swap_horiz_rounded),
              title: const Text('Transferir entre mis cuentas'),
              onTap: () async {
                Navigator.pop(ctx);
                if (await mostrarTransferencia(context, cuentas)) alVolver();
              },
            ),
        ]),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tarjetasAsync       = ref.watch(tarjetasProvider);
    final comprasActivasAsync = ref.watch(comprasActivasProvider);
    final todasLasComprasAsync = ref.watch(todasLasComprasProvider);
    final ahorrosAsync        = ref.watch(ahorrosProvider);
    final cuentasAsync        = ref.watch(cuentasCobrarProvider);

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async {
          ref.invalidate(tarjetasProvider);
          ref.invalidate(comprasActivasProvider);
          ref.invalidate(todasLasComprasProvider);
          ref.invalidate(ahorrosProvider);
          ref.invalidate(cuentasCobrarProvider);
          _refrescarCuentas();
        },
        child: CustomScrollView(
          slivers: [
            // ── Header ─────────────────────────────────────────
            SliverToBoxAdapter(
              child: _FinanzasHeader(),
            ),

            // ── Todas mis tarjetas: débito/billeteras/efectivo + crédito ──
            SliverToBoxAdapter(
              child: FutureBuilder<List<Map<String, dynamic>>>(
                future: _cuentasFuture,
                builder: (context, snap) {
                  final cuentas = snap.data ?? const <Map<String, dynamic>>[];
                  final tarjetas = tarjetasAsync.asData?.value ?? const <TarjetaCredito>[];
                  final enCuentas = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
                  final deuda = tarjetas.fold<double>(0, (a, t) => a + (t.cupoTotal - t.cupoDisponible));
                  final items = <Object>[...cuentas, ...tarjetas];
                  void alVolver() {
                    ref.invalidate(tarjetasProvider);
                    ref.invalidate(comprasActivasProvider);
                    ref.invalidate(todasLasComprasProvider);
                    _refrescarCuentas();
                  }
                  return Column(children: [
                    _SectionHeader(
                      title: 'Mis tarjetas',
                      actionLabel: '+ Agregar',
                      onAction: () => _menuAgregar(context, cuentas, alVolver),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                      child: Row(children: [
                        Expanded(child: _ResumenChip(label: 'En cuentas', value: formatCOP(enCuentas), color: AppTheme.colorAlDia)),
                        const SizedBox(width: 10),
                        Expanded(child: _ResumenChip(label: 'Deuda en tarjetas', value: formatCOP(deuda), color: AppTheme.colorGastos)),
                      ]),
                    ),
                    if (items.isEmpty)
                      _EmptyTarjetas()
                    else ...[
                      SizedBox(
                        height: 190,
                        child: PageView.builder(
                          controller: _pageController,
                          onPageChanged: (i) => setState(() => _cardIndex = i),
                          itemCount: items.length,
                          padEnds: false,
                          itemBuilder: (_, i) {
                            final it = items[i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: it is TarjetaCredito
                                  ? _TarjetaCard(
                                      tarjeta: it,
                                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => TarjetaDetalleScreen(tarjeta: it))).then((_) => alVolver()),
                                    )
                                  : CuentaCard(
                                      cuenta: it as Map<String, dynamic>,
                                      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => CuentaDetalleScreen(cuenta: it))).then((_) => alVolver()),
                                    ),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            for (var i = 0; i < items.length; i++)
                              AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                margin: const EdgeInsets.symmetric(horizontal: 3),
                                width: i == _cardIndex ? 20 : 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: i == _cardIndex ? AppTheme.primary : AppTheme.borderLight,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ]);
                },
              ),
            ),

            // ── Cuotas activas resumen ──────────────────────────
            SliverToBoxAdapter(
              child: comprasActivasAsync.when(
                loading: () => const SizedBox.shrink(),
                error: (_, __) => const SizedBox.shrink(),
                data: (compras) {
                  if (compras.isEmpty) return const SizedBox.shrink();
                  final totalCuotas = compras.fold<double>(
                    0,
                    (s, c) => s + ((c['valor_cuota'] as num?)?.toDouble() ?? 0),
                  );
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _CuotasResumenCard(
                      totalCuotas: totalCuotas,
                      count: compras.length,
                      onPagarCuotas: () => _mostrarModalPagarCuotasMes(context, ref, compras),
                    ),
                  );
                },
              ),
            ),

            // ── Compras en cuotas ───────────────────────────────
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Compras en cuotas',
                actionLabel: '+ Registrar',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TarjetasScreen()),
                ).then((_) {
                  ref.invalidate(comprasActivasProvider);
                  ref.invalidate(todasLasComprasProvider);
                }),
              ),
            ),
            SliverToBoxAdapter(
              child: _SubTabBar(
                selected: _verPagadas ? 1 : 0,
                onSelect: (i) => setState(() => _verPagadas = i == 1),
              ),
            ),
            SliverToBoxAdapter(
              child: todasLasComprasAsync.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, __) => const SizedBox.shrink(),
                data: (compras) {
                  final filtradas = compras.where((c) => (c['pagada'] == true) == _verPagadas).toList();
                  if (filtradas.isEmpty) {
                    return _EmptySection(
                      icon: Icons.credit_card_rounded,
                      message: _verPagadas ? 'Sin compras pagadas' : 'Sin compras en cuotas activas',
                    );
                  }
                  return _ComprasList(
                    compras: filtradas,
                    isPagadas: _verPagadas,
                    onRefresh: () {
                      ref.invalidate(tarjetasProvider);
                      ref.invalidate(comprasActivasProvider);
                      ref.invalidate(todasLasComprasProvider);
                    },
                  );
                },
              ),
            ),

            // ── Metas de ahorro ─────────────────────────────────
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Metas de Ahorro',
                actionLabel: 'Ver todas',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AhorrosScreen()),
                ).then((_) => ref.invalidate(ahorrosProvider)),
              ),
            ),
            SliverToBoxAdapter(
              child: ahorrosAsync.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, __) => const SizedBox.shrink(),
                data: (ahorros) => ahorros.isEmpty
                    ? const _EmptySection(
                        icon: Icons.savings_rounded,
                        message: 'Sin metas de ahorro. Crea una desde "+"',
                      )
                    : _MetasList(ahorros: ahorros),
              ),
            ),

            // ── Cuentas por cobrar ──────────────────────────────
            SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Cuentas por Cobrar',
                actionLabel: 'Ver todas',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()),
                ).then((_) => ref.invalidate(cuentasCobrarProvider)),
              ),
            ),
            SliverToBoxAdapter(
              child: cuentasAsync.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, __) => const SizedBox.shrink(),
                data: (cuentas) {
                  final activas = cuentas.where((c) => c.estado != 'CANCELADO').toList();
                  if (activas.isEmpty) {
                    return const _EmptySection(
                      icon: Icons.people_rounded,
                      message: 'Sin deudores activos',
                    );
                  }
                  final total = activas.fold<double>(
                    0,
                    (s, c) => s + c.saldoPendiente,
                  );
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()),
                      ).then((_) => ref.invalidate(cuentasCobrarProvider)),
                      child: _CuentasCobrarCard(total: total, count: activas.length),
                    ),
                  );
                },
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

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
      child: const Text(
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

// ── Tarjetas Carousel ─────────────────────────────────────────────────────

class _TarjetasCarrusel extends StatelessWidget {
  final List<TarjetaCredito> tarjetas;
  final int currentIndex;
  final PageController pageController;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<TarjetaCredito> onTap;

  const _TarjetasCarrusel({
    required this.tarjetas,
    required this.currentIndex,
    required this.pageController,
    required this.onPageChanged,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SizedBox(
          height: 220,
          child: PageView.builder(
            controller: pageController,
            onPageChanged: onPageChanged,
            itemCount: tarjetas.length,
            padEnds: false,
            itemBuilder: (_, i) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _TarjetaCard(
                tarjeta: tarjetas[i],
                onTap: () => onTap(tarjetas[i]),
              ),
            ),
          ),
        ),
        // Dots
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: List.generate(tarjetas.length, (i) {
              final active = i == currentIndex;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                margin: const EdgeInsets.symmetric(horizontal: 3),
                width: active ? 20 : 8,
                height: 8,
                decoration: BoxDecoration(
                  color: active ? AppTheme.primary : AppTheme.borderLight,
                  borderRadius: BorderRadius.circular(4),
                ),
              );
            }),
          ),
        ),
      ],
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
        (base.red * 0.6).round(),
        (base.green * 0.6).round(),
        (base.blue * 0.6).round(),
      );
      return LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [dark, base],
      );
    } catch (_) {
      return AppTheme.cardNuGradient;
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
                    child: const Text('CRÉDITO', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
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
        Text(label, style: const TextStyle(color: AppTheme.textMuted, fontSize: 11, fontWeight: FontWeight.w600)),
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
                const Text('Cuotas Activas', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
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
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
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
    super.key,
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
      separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.borderLight),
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
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$tarjetaNombre · $numCuotas cuotas · $tasaStr% interés · Cuota $cuotaActual',
                        style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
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
            const Expanded(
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
              style: const TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 14),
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
                  const Text('Monto a pagar:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                  Text(
                    formatCOP(montoCuota),
                    style: AppTheme.monoStyle(color: AppTheme.colorIngresos, fontWeight: FontWeight.w800, fontSize: 16),
                  ),
                ],
              ),
            ),
            if (sobres.isNotEmpty) ...[
              const SizedBox(height: 14),
              const Text('Descontar de un sobre:', style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600)),
              const SizedBox(height: 6),
              DropdownButtonFormField<int?>(
                value: sobreSeleccionadoId,
                dropdownColor: AppTheme.bgCard,
                style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppTheme.borderLight)),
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
                ref.invalidate(presupuestoProvider(mes));
              }
              ref.invalidate(tarjetasProvider);
              ref.invalidate(comprasActivasProvider);
              ref.invalidate(todasLasComprasProvider);
              ref.invalidate(dashboardProvider);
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

// ── Modal para pagar todas las cuotas del mes ─────────────────────────────

void _mostrarModalPagarCuotasMes(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> compras) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ModalPagarCuotasMes(compras: compras),
  );
}

class _ModalPagarCuotasMes extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> compras;
  final VoidCallback? onDone;

  const _ModalPagarCuotasMes({required this.compras, this.onDone});

  @override
  ConsumerState<_ModalPagarCuotasMes> createState() => _ModalPagarCuotasMesState();
}

class _ModalPagarCuotasMesState extends ConsumerState<_ModalPagarCuotasMes> {
  late Set<int> _selectedCompraIds;
  int? _sobreSeleccionadoId;
  List<Sobre> _sobres = [];
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _selectedCompraIds = widget.compras.map((c) => (c['id'] as num).toInt()).toSet();
    _cargarSobres();
  }

  Future<void> _cargarSobres() async {
    final mes = mesActual();
    final list = await SobresRepository.obtenerSobresDelMes(mes);
    int? defaultSobre;
    for (var s in list) {
      if (s.nombre.toLowerCase().contains('deuda') || s.nombre.toLowerCase().contains('tarjeta')) {
        defaultSobre = s.id;
        break;
      }
    }
    if (mounted) {
      setState(() {
        _sobres = list;
        _sobreSeleccionadoId = defaultSobre;
      });
    }
  }

  double get _totalSeleccionado {
    double total = 0.0;
    for (var c in widget.compras) {
      final id = (c['id'] as num).toInt();
      if (_selectedCompraIds.contains(id)) {
        total += ((c['valor_cuota'] as num?)?.toDouble() ?? 0.0);
      }
    }
    return total;
  }

  Future<void> _pagarCuotasSeleccionadas() async {
    if (_selectedCompraIds.isEmpty) return;
    setState(() => _isProcessing = true);

    try {
      final mes = mesActual();
      final comprasAPagar = widget.compras.where((c) => _selectedCompraIds.contains((c['id'] as num).toInt())).toList();
      
      for (var c in comprasAPagar) {
        final tarjetaId = (c['tarjeta_id'] as num?)?.toInt() ?? 0;
        final compraId = (c['id'] as num?)?.toInt() ?? 0;
        var cuotaId = (c['cuota_id'] as num?)?.toInt();
        final montoCuota = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;
        final desc = c['descripcion']?.toString() ?? 'Compra';

        if (cuotaId == null || cuotaId <= 0) {
          final comprasTarjeta = await TarjetasDao.instance.getComprasTarjeta(tarjetaId);
          final compraOb = comprasTarjeta.firstWhere((x) => x.id == compraId, orElse: () => comprasTarjeta.first);
          final cuotas = compraOb.cuotas ?? [];
          final pendiente = cuotas.firstWhere((q) => q.estado == 'PENDIENTE', orElse: () => cuotas.first);
          cuotaId = pendiente.id;
        }

        await LocalRepository.instance.pagarCuota(tarjetaId, compraId, cuotaId);

        if (_sobreSeleccionadoId != null) {
          await SobresRepository.registrarGastoDirecto(
            _sobreSeleccionadoId!,
            montoCuota,
            'Pago Cuota Tarjeta - $desc',
          );
        }
      }

      if (_sobreSeleccionadoId != null) {
        ref.invalidate(presupuestoProvider(mes));
      }

      ref.invalidate(tarjetasProvider);
      ref.invalidate(comprasActivasProvider);
      ref.invalidate(todasLasComprasProvider);
      ref.invalidate(dashboardProvider);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${comprasAPagar.length} cuotas pagadas exitosamente (${formatCOP(_totalSeleccionado)}).'),
            backgroundColor: AppTheme.success,
          ),
        );
        if (widget.onDone != null) widget.onDone!();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al pagar cuotas: $e'), backgroundColor: AppTheme.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _selectedCompraIds.length;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      decoration: const BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).padding.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Pagar Cuotas del Mes',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_selectedCompraIds.length == widget.compras.length) {
                      _selectedCompraIds.clear();
                    } else {
                      _selectedCompraIds = widget.compras.map((c) => (c['id'] as num).toInt()).toSet();
                    }
                  });
                },
                child: Text(
                  _selectedCompraIds.length == widget.compras.length ? 'Deseleccionar todas' : 'Seleccionar todas',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.primary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Selecciona las cuotas que deseas liquidar este mes:',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          // Lista de cuotas
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.compras.length,
              separatorBuilder: (_, __) => const Divider(height: 1, color: AppTheme.borderLight),
              itemBuilder: (ctx, i) {
                final c = widget.compras[i];
                final id = (c['id'] as num).toInt();
                final isSelected = _selectedCompraIds.contains(id);
                final desc = c['descripcion']?.toString() ?? 'Compra';
                final tarjeta = c['nombre_tarjeta']?.toString() ?? '';
                final cuotaActual = (c['cuota_actual'] as num?)?.toInt() ?? 1;
                final numCuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
                final monto = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;

                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.primary,
                  value: isSelected,
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedCompraIds.add(id);
                      } else {
                        _selectedCompraIds.remove(id);
                      }
                    });
                  },
                  title: Text(desc, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textPrimary)),
                  subtitle: Text('$tarjeta · Cuota $cuotaActual de $numCuotas', style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  secondary: Text(
                    formatCOP(monto),
                    style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          // Selector de sobre opcional
          if (_sobres.isNotEmpty) ...[
            const Text('Descontar de un sobre (opcional):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(height: 6),
            DropdownButtonFormField<int?>(
              value: _sobreSeleccionadoId,
              dropdownColor: AppTheme.bgCard,
              style: const TextStyle(color: AppTheme.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: AppTheme.borderLight)),
              ),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('No descontar de ningún sobre')),
                ..._sobres.map((s) => DropdownMenuItem<int?>(
                  value: s.id,
                  child: Text('${s.nombre} (${formatCOP(s.disponible)})'),
                )),
              ],
              onChanged: (v) => setState(() => _sobreSeleccionadoId = v),
            ),
            const SizedBox(height: 16),
          ],
          // Botón pagar total
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.colorIngresos,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: _isProcessing || _selectedCompraIds.isEmpty ? null : _pagarCuotasSeleccionadas,
              child: _isProcessing
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          count == 0 ? 'Selecciona al menos una cuota' : 'Pagar $count cuotas (${formatCOP(_totalSeleccionado)})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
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
      separatorBuilder: (_, __) => const SizedBox(height: 8),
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
                        style: const TextStyle(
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
                        style: const TextStyle(fontSize: 11, color: AppTheme.textMuted),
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
                const Text('Total Pendiente', style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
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
                  style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
        ],
      ),
    );
  }
}

// ── Section Header ────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeader({required this.title, this.actionLabel, this.onAction});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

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
                style: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
