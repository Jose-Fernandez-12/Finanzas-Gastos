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
import '../widgets/tarjeta_visual.dart';
import 'tarjetas/tarjeta_detalle_screen.dart';
import 'tarjetas/tarjetas_screen.dart';
import 'ahorros_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'cuentas_screen.dart';

part 'finanzas/finanzas_widgets.dart';
part 'finanzas/modal_pagar_cuotas.dart';

/// Finanzas · sistema G (tablero Open Design): resumen, carrusel de tarjetas y
/// cuentas, cuotas del mes, compras en cuotas, metas y cuentas por cobrar.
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
      backgroundColor: AppTheme.bgCanvas,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async => alVolver(),
        child: ListView(
          padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8, bottom: 32),
          children: [
            GCabecera(eyebrow: 'Tarjetas y deudas', titulo: 'Finanzas'),

            // ── Resumen y carrusel: cuentas + tarjetas de crédito ──────
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _cuentasFuture,
              builder: (context, snap) {
                final cuentas = snap.data ?? const <Map<String, dynamic>>[];
                final tarjetas = tarjetasAsync.asData?.value ?? const <TarjetaCredito>[];
                final enCuentas = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
                final deuda = tarjetas.fold<double>(0, (a, t) => a + (t.cupoTotal - t.cupoDisponible));
                final cupoTotal = tarjetas.fold<double>(0, (a, t) => a + t.cupoTotal);
                final items = <Object>[...cuentas, ...tarjetas];
                final anchoTarjeta = MediaQuery.sizeOf(context).width - 32;

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _ResumenFinanzas(
                        enCuentas: enCuentas,
                        deuda: deuda,
                        cupoTotal: cupoTotal,
                        numTarjetas: tarjetas.length,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: GSeccion(
                        titulo: 'Mis tarjetas',
                        accionLabel: '+ Agregar',
                        onAccion: () => _menuAgregar(context, cuentas, alVolver),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (items.isEmpty)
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
                          itemCount: items.length,
                          padEnds: false,
                          itemBuilder: (_, i) {
                            final it = items[i];
                            return Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              child: it is TarjetaCredito
                                  ? _tarjetaCredito(context, it, alVolver)
                                  : _cuenta(context, it as Map<String, dynamic>, alVolver),
                            );
                          },
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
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
                                  color: i == _cardIndex ? AppTheme.primary : AppTheme.borderStrong,
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
              },
            ),

            // ── Cuotas activas del mes ─────────────────────────────────
            comprasActivasAsync.when(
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

            // ── Compras en cuotas ──────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
              child: GSeccion(
                titulo: 'Compras en cuotas',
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
                    onRefresh: () => ref.refrescarDatos(),
                  );
                },
              ),
            ),

            // ── Metas de ahorro ────────────────────────────────────────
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
                loading: () => const SizedBox(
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

            // ── Cuentas por cobrar ─────────────────────────────────────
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
                loading: () => const SizedBox(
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
    return TarjetaVisual(
      color: hexToColor(t.color),
      nombre: t.nombreTarjeta,
      etiqueta: 'Crédito',
      icono: Icons.credit_card_rounded,
      cifraEtiqueta: 'Disponible',
      cifra: formatCOP(t.cupoDisponible),
      pie: 'Corte día ${t.fechaCorte}',
      pieDerecha: 'Pago día ${t.fechaPago}',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => TarjetaDetalleScreen(tarjeta: t)),
      ).then((_) => alVolver()),
    );
  }

  /// Cuenta de débito, billetera o efectivo del carrusel.
  Widget _cuenta(BuildContext context, Map<String, dynamic> c, VoidCallback alVolver) {
    final tipo = (c['tipo'] as String?) ?? 'debito';
    final saldo = (c['saldo'] as num).toDouble();
    return TarjetaVisual(
      color: hexToColor((c['color'] as String?) ?? '#1D4ED8'),
      nombre: '${c['nombre']}',
      etiqueta: tiposCuenta[tipo] ?? 'Débito',
      icono: iconoCuenta(tipo),
      cifraEtiqueta: 'Saldo disponible',
      cifra: formatCOP(saldo),
      negativa: saldo < 0,
      pie: 'Cuenta propia',
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => CuentaDetalleScreen(cuenta: c)),
      ).then((_) => alVolver()),
    );
  }
}
