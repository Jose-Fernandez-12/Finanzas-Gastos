import 'package:flutter/material.dart';
import '../widgets/section_header.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../core/dao/tarjetas_dao.dart';
import '../providers/tarjetas_provider.dart';
import '../providers/ahorros_provider.dart';
import '../providers/cuentas_cobrar_provider.dart';
import '../providers/presupuesto_provider.dart';
import '../models/tarjeta_credito.dart';
import '../models/bolsillo_ahorro.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';
import 'tarjetas/tarjetas_screen.dart';
import 'ahorros_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'cuentas_screen.dart';
import '../core/dao/cuentas_dao.dart';

part 'finanzas/finanzas_widgets.dart';
part 'finanzas/modal_pagar_cuotas.dart';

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
          ref.refrescarDatos();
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
                    ref.refrescarDatos();
                    _refrescarCuentas();
                  }
                  return Column(children: [
                    SectionHeader(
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
                error: (_, _) => const SizedBox.shrink(),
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
              child: SectionHeader(
                title: 'Compras en cuotas',
                actionLabel: '+ Registrar',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TarjetasScreen()),
                ).then((_) {
                  ref.refrescarDatos();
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
                error: (_, _) => const SizedBox.shrink(),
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
                      ref.refrescarDatos();
                    },
                  );
                },
              ),
            ),

            // ── Metas de ahorro ─────────────────────────────────
            SliverToBoxAdapter(
              child: SectionHeader(
                title: 'Metas de Ahorro',
                actionLabel: 'Ver todas',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AhorrosScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
            SliverToBoxAdapter(
              child: ahorrosAsync.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, _) => const SizedBox.shrink(),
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
              child: SectionHeader(
                title: 'Cuentas por Cobrar',
                actionLabel: 'Ver todas',
                onAction: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
            SliverToBoxAdapter(
              child: cuentasAsync.when(
                loading: () => const SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, _) => const SizedBox.shrink(),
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
                      ).then((_) => ref.refrescarDatos()),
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
