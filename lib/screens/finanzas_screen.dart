import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../core/dao/tarjetas_dao.dart';
import '../core/dao/cuentas_dao.dart';
import '../providers/datos_version_provider.dart';
import '../providers/tarjetas_provider.dart';
import '../providers/ahorros_provider.dart';
import '../providers/cuentas_cobrar_provider.dart';
import '../providers/presupuesto_provider.dart';
import '../models/tarjeta_credito.dart';
import '../models/bolsillo_ahorro.dart';
import '../widgets/diseno_g.dart';
import '../widgets/dialogo_g.dart';
import '../widgets/forma_g.dart';
import '../widgets/tarjeta_visual.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';
import 'tarjetas/tarjetas_screen.dart';
import 'ahorros_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'cuentas_screen.dart';

part 'finanzas/finanzas_widgets.dart';
part 'finanzas/modal_pagar_cuotas.dart';

/// Finanzas · tablero Open Design (G): resumen de deuda y cupo, donut por tarjeta,
/// carrusel de tarjetas, cuotas del mes y compras activas. Se conservan las cuentas
/// de débito/billetera/efectivo, las pestañas Activas/Pagadas, metas y cuentas por cobrar.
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
      backgroundColor: Colors.transparent,
      builder: (ctx) => FormaCaja(
        clave: 'sheet',
        fondo: AppTheme.bgCard,
        radio: AppTheme.radiusSheet,
        superiorSolo: true,
        child: SafeArea(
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
    final tarjetasAsync        = ref.watch(tarjetasProvider);
    final comprasActivasAsync  = ref.watch(comprasActivasProvider);
    final todasLasComprasAsync = ref.watch(todasLasComprasProvider);
    final ahorrosAsync         = ref.watch(ahorrosProvider);
    final cuentasAsync         = ref.watch(cuentasCobrarProvider);

    void alVolver() {
      ref.refrescarDatos();
      _refrescarCuentas();
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async => alVolver(),
        child: ListView(
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, bottom: 32),
          children: [
            GCabecera(eyebrow: 'Tarjetas y deudas', titulo: 'Finanzas'),

            // ── Resumen de deuda y cupo (tablero) ──────────────────────
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _cuentasFuture,
              builder: (context, snap) {
                final cuentas = snap.data ?? const <Map<String, dynamic>>[];
                final tarjetas = tarjetasAsync.asData?.value ?? const <TarjetaCredito>[];
                final enCuentas = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
                final deuda = tarjetas.fold<double>(0, (a, t) => a + (t.cupoTotal - t.cupoDisponible));
                final cupoTotal = tarjetas.fold<double>(0, (a, t) => a + t.cupoTotal);
                final cupoDisponible = tarjetas.fold<double>(0, (a, t) => a + t.cupoDisponible);
                final anchoTarjeta = MediaQuery.sizeOf(context).width - 32;
                final tarjetasItems = tarjetas;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _ResumenDeuda(
                        enCuentas: enCuentas,
                        deuda: deuda,
                        cupoTotal: cupoTotal,
                        cupoDisponible: cupoDisponible,
                        numTarjetas: tarjetas.length,
                      ),
                    ),
                    if (deuda > 0) ...[
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _DeudaPorTarjeta(tarjetas: tarjetas, deuda: deuda),
                      ),
                    ],

                    // ── Un solo carrusel: tarjetas de crédito y después cuentas ──
                    // (débito, billetera y efectivo se conservan; cada una lleva su etiqueta).
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: GSeccion(
                        titulo: 'Tus tarjetas y cuentas',
                        accionLabel: '+ Agregar',
                        onAccion: () => _menuAgregar(context, cuentas, alVolver),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (tarjetasItems.isEmpty && cuentas.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _EmptySection(
                          icon: Icons.credit_card_off_rounded,
                          message: 'Sin tarjetas ni cuentas. Agrégalas desde «+ Agregar».',
                        ),
                      )
                    else ...[
                      SizedBox(
                        height: anchoTarjeta / 1.586 + 4,
                        child: PageView.builder(
                          controller: _pageController,
                          onPageChanged: (i) => setState(() => _cardIndex = i),
                          itemCount: tarjetasItems.length + cuentas.length,
                          padEnds: false,
                          itemBuilder: (_, i) => Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: i < tarjetasItems.length
                                ? _tarjetaCredito(context, tarjetasItems[i], alVolver)
                                : _cuenta(context, cuentas[i - tarjetasItems.length], alVolver),
                          ),
                        ),
                      ),
                      _Puntos(total: tarjetasItems.length + cuentas.length, actual: _cardIndex),
                    ],
                  ],
                );
              },
            ),

            // ── Cuotas del mes (tablero: «Cuotas de …» con «Pagar cuotas») ──
            comprasActivasAsync.when(
              skipLoadingOnReload: true,
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
              data: (compras) {
                if (compras.isEmpty) return const SizedBox.shrink();
                final totalCuotas = compras.fold<double>(
                  0,
                  (s, c) => s + ((c['valor_cuota'] as num?)?.toDouble() ?? 0),
                );
                return Padding(
                  padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                  child: _CuotasResumenCard(
                    totalCuotas: totalCuotas,
                    count: compras.length,
                    onPagarCuotas: () => _mostrarModalPagarCuotasMes(context, ref, compras),
                  ),
                );
              },
            ),

            // ── Compras activas / pagadas (tablero: «Compras activas») ──
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: GSeccion(
                titulo: _verPagadas ? 'Compras pagadas' : 'Compras activas',
                accionLabel: '+ Registrar',
                onAccion: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const TarjetasScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: _SubTabBar(
                selected: _verPagadas ? 1 : 0,
                onSelect: (i) => setState(() => _verPagadas = i == 1),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: todasLasComprasAsync.when(
                skipLoadingOnReload: true,
                loading: () => SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (compras) {
                  final filtradas = compras.where((c) => (c['pagada'] == true) == _verPagadas).toList();
                  if (filtradas.isEmpty) {
                    return _EmptySection(
                      icon: Icons.shopping_bag_outlined,
                      message: _verPagadas
                          ? 'Sin compras pagadas'
                          : 'Sin compras a cuotas. Registra una compra desde el detalle de cualquier tarjeta.',
                    );
                  }
                  return _ComprasList(
                    compras: filtradas,
                    isPagadas: _verPagadas,
                    onRefresh: () => ref.refrescarDatos(),
                  );
                },
              ),
            ),

            // ── Metas de ahorro (se conserva) ──────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: GSeccion(
                titulo: 'Metas de ahorro',
                accionLabel: 'Ver todas',
                onAccion: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AhorrosScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: ahorrosAsync.when(
                skipLoadingOnReload: true,
                loading: () => SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (ahorros) => ahorros.isEmpty
                    ? _EmptySection(
                        icon: Icons.savings_rounded,
                        message: 'Sin metas de ahorro. Crea una desde «+ Agregar».',
                      )
                    : _MetasList(ahorros: ahorros),
              ),
            ),

            // ── Cuentas por cobrar (se conserva) ───────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: GSeccion(
                titulo: 'Cuentas por cobrar',
                accionLabel: 'Ver todas',
                onAccion: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: cuentasAsync.when(
                skipLoadingOnReload: true,
                loading: () => SizedBox(
                  height: 80,
                  child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
                ),
                error: (_, _) => const SizedBox.shrink(),
                data: (cuentas) {
                  final activas = cuentas.where((c) => c.estado != 'CANCELADO').toList();
                  if (activas.isEmpty) {
                    return _EmptySection(
                      icon: Icons.people_rounded,
                      message: 'Sin deudores activos',
                    );
                  }
                  final total = activas.fold<double>(0, (s, c) => s + c.saldoPendiente);
                  return InkWell(
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CuentasCobrarScreen()),
                    ).then((_) => ref.refrescarDatos()),
                    child: _CuentasCobrarCard(total: total, count: activas.length),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Tarjeta de crédito del carrusel: color de marca de la tarjeta.
  Widget _tarjetaCredito(BuildContext context, TarjetaCredito t, VoidCallback alVolver) {
    final ultimos = RegExp(r'(\d{4})\s*$').firstMatch(t.nombreTarjeta.trim())?.group(1);
    return TarjetaVisual(
      color: hexToColor(t.color),
      nombre: t.nombreTarjeta,
      etiqueta: 'Crédito',
      icono: Icons.credit_card_rounded,
      cifraEtiqueta: 'Disponible',
      cifra: formatCOP(t.cupoDisponible),
      pie: ultimos != null ? '•••• $ultimos' : 'Corte día ${t.fechaCorte}',
      pieDerecha: 'Pago día ${t.fechaPago}',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TarjetaDetalleScreen(tarjeta: t)),
      ).then((_) => alVolver()),
    );
  }

  /// Cuenta de débito, billetera o efectivo del carrusel.
  Widget _cuenta(BuildContext context, Map<String, dynamic> c, VoidCallback alVolver) {
    return CuentaCard(
      cuenta: c,
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CuentaDetalleScreen(cuenta: c)),
      ).then((_) => alVolver()),
    );
  }
}

/// Indicador de página de un carrusel (la pastilla activa es más ancha).
class _Puntos extends StatelessWidget {
  final int total;
  final int actual;
  const _Puntos({required this.total, required this.actual});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < total; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: i == actual ? 20 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == actual ? AppTheme.primary : AppTheme.borderStrong,
                borderRadius: BorderRadius.circular(AppTheme.radiusPill),
              ),
            ),
        ],
      ),
    );
  }
}
