import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/ingresos_provider.dart';
import '../providers/gastos_provider.dart';
import '../providers/balance_provider.dart';
import '../providers/pagos_tarjeta_provider.dart';
import '../core/balance_mes.dart';
import '../models/ingreso.dart';
import '../models/gasto_fijo.dart';
import '../widgets/diseno_g.dart';
import 'ingresos_screen.dart';
import 'gastos_screen.dart';
import 'historial_movimientos_screen.dart';

part 'movimientos/movimientos_widgets.dart';

/// Movimientos · tablero Open Design: cabecera del mes, entradas y salidas,
/// filtro por tipo y lista agrupada por día («Hoy» o fecha larga). Solo es para
/// ver: editar o eliminar se hace en Gastos o Ingresos, a donde lleva cada fila.
class MovimientosScreen extends ConsumerStatefulWidget {
  const MovimientosScreen({super.key});

  @override
  ConsumerState<MovimientosScreen> createState() => _MovimientosScreenState();
}

class _MovimientosScreenState extends ConsumerState<MovimientosScreen> {
  int _filtroTipo = 0; // 0=Todos, 1=Ingresos, 2=Gastos, 3=Tarjetas

  static const _meses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];

  static const _filtros = ['Todos', 'Ingresos', 'Gastos', 'Tarjetas'];

  static String _mesActual() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final mes = _mesActual();
    final ingresosAsync = ref.watch(ingresosProvider(mes));
    final gastosAsync   = ref.watch(gastosProvider(mes));
    final pagosTarjeta  = ref.watch(pagosTarjetaProvider(mes)).value ?? const [];
    final ahora = DateTime.now();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async => ref.refrescarDatos(),
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 8),
              sliver: SliverToBoxAdapter(
                child: GCabecera(
                  eyebrow: '${_meses[ahora.month - 1]} ${ahora.year}',
                  titulo: 'Movimientos',
                  accion: GIconoBoton(
                    icono: Icons.history_rounded,
                    tooltip: 'Ver otros meses',
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => const HistorialMovimientosScreen())),
                  ),
                ),
              ),
            ),

            // ── Entradas y salidas (dos tarjetas de estadística) ─────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
              sliver: SliverToBoxAdapter(
                child: _ResumenFromAsync(
                  ingresosAsync: ingresosAsync,
                  gastosAsync: gastosAsync,
                  balance: ref.watch(balanceProvider).value,
                ),
              ),
            ),

            // ── Filtro por tipo (carril horizontal, como .rail-wrap) ──
            SliverToBoxAdapter(
              child: SizedBox(
                height: 56,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  children: [
                    for (final (i, texto) in _filtros.indexed)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: GChip(
                          texto: texto,
                          seleccionado: _filtroTipo == i,
                          onTap: () => setState(() => _filtroTipo = i),
                        ),
                      ),
                  ],
                ),
              ),
            ),

            // ── Movimientos agrupados por día ─────────────────────
            ...ingresosAsync.when<List<Widget>>(
              skipLoadingOnReload: true,
              loading: () => const <Widget>[SliverToBoxAdapter(child: _Cargando())],
              error: (_, _) => const <Widget>[SliverToBoxAdapter(child: SizedBox.shrink())],
              data: (ingresos) => gastosAsync.when<List<Widget>>(
                skipLoadingOnReload: true,
                loading: () => const <Widget>[SliverToBoxAdapter(child: _Cargando())],
                error: (_, _) => const <Widget>[SliverToBoxAdapter(child: SizedBox.shrink())],
                data: (gastos) => _slivers(context, ingresos, gastos, pagosTarjeta),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  /// Lista agrupada por día: cada grupo es un encabezado y una lista de filas.
  List<Widget> _slivers(BuildContext context, List<Ingreso> ingresos, List<GastoFijo> gastos, List<Map<String, dynamic>> pagos) {
    final items = _buildMovimientos(ingresos, gastos, pagos);
    if (items.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: _EmptyState(filtro: _filtros[_filtroTipo], tipo: _filtroTipo)),
        ),
      ];
    }

    final grupos = <(String, List<_TxItem>)>[];
    for (final item in items) {
      if (item is _DateHeader) {
        grupos.add((item.label, <_TxItem>[]));
      } else if (item is _TxItem && grupos.isNotEmpty) {
        grupos.last.$2.add(item);
      }
    }

    return [
      for (final (i, (label, txs)) in grupos.indexed)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TxDateHeader(label: label, primero: i == 0),
                GLista(filas: [for (final tx in txs) _TransactionRow(tx: tx)]),
              ],
            ),
          ),
        ),
    ];
  }

  /// Combina ingresos y gastos, filtra por tipo, ordena por fecha y agrupa por día.
  List<Object> _buildMovimientos(List<Ingreso> ingresos, List<GastoFijo> gastos, List<Map<String, dynamic>> pagos) {
    final mes = _mesActual();
    final all = <_TxItem>[
      ...ingresos.map((i) => _TxItem(
        id: 'i${i.id}',
        nombre: i.descripcion ?? i.categoriaNombre ?? 'Ingreso',
        categoria: i.categoriaNombre ?? 'Ingreso',
        monto: i.monto,
        fecha: i.fecha,
        isIngreso: true,
        color: i.categoriaColor,
        ingreso: i,
      )),
      ...gastos.map((g) => _TxItem(
        id: 'g${g.id}',
        nombre: g.nombre,
        categoria: g.conTarjeta ? 'Con tarjeta, se resta al pagarla' : g.categoriaNombre ?? 'Gasto',
        porPagar: !g.conTarjeta && g.pendienteEn(mes),
        monto: g.monto,
        fecha: g.fechaEn(mes),
        isIngreso: false,
        color: g.categoriaColor,
        gasto: g,
      )),
      ...pagos.map((p) => _TxItem(
        id: 'p${p['tarjeta_id']}-${p['fecha']}-${p['monto']}',
        nombre: 'Pago ${p['nombre_tarjeta']}',
        categoria: [
          if (p['cuotas'] > 0) p['cuotas'] == 1 ? '1 cuota' : '${p['cuotas']} cuotas' else 'Abono',
          if (p['sin_cuenta'] == 1) 'no salió de una cuenta',
        ].join(' · '),
        monto: (p['monto'] as num).toDouble(),
        fecha: '${p['fecha']}',
        isIngreso: false,
        esPagoTarjeta: true,
      )),
    ];

    if (all.isEmpty) return [];

    if (_filtroTipo == 3) all.removeWhere((item) => !item.esPagoTarjeta);
    if (_filtroTipo == 1) all.removeWhere((item) => !item.isIngreso);
    if (_filtroTipo == 2) all.removeWhere((item) => item.isIngreso || item.esPagoTarjeta);

    all.sort((a, b) => b.fecha.compareTo(a.fecha));

    final result = <Object>[];
    String? lastDate;
    for (final item in all) {
      final dayKey = item.fecha.length >= 10 ? item.fecha.substring(0, 10) : item.fecha;
      if (dayKey != lastDate) {
        lastDate = dayKey;
        result.add(_DateHeader(label: _formatDayLabel(dayKey)));
      }
      result.add(item);
    }
    return result;
  }

  /// «Hoy», «Ayer» o fecha larga («Viernes, 18 de diciembre»), como el tablero.
  String _formatDayLabel(String isoDate) {
    try {
      final dt = DateTime.parse(isoDate);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final day = DateTime(dt.year, dt.month, dt.day);
      if (day == today) return 'Hoy';
      if (day == yesterday) return 'Ayer';
      return fechaLarga(day);
    } catch (_) {
      return isoDate;
    }
  }
}

/// Resumen del mes a partir de los dos providers (ingresos y gastos).
class _ResumenFromAsync extends StatelessWidget {
  final AsyncValue<List<Ingreso>> ingresosAsync;
  final AsyncValue<List<GastoFijo>> gastosAsync;

  /// Con cuentas en uso, las cifras son las mismas de Inicio.
  final BalanceMes? balance;

  const _ResumenFromAsync({required this.ingresosAsync, required this.gastosAsync, this.balance});

  @override
  Widget build(BuildContext context) {
    final b = balance;
    if (b != null) return _ResumenMovimientos(entradas: b.entradas, salidas: b.salidas);
    final ingresos = ingresosAsync.value ?? [];
    final gastos = gastosAsync.value ?? [];
    final totalInc = ingresos.fold<double>(0, (s, i) => s + i.monto);
    final totalExp = gastos.fold<double>(0, (s, g) => s + g.monto);
    return _ResumenMovimientos(entradas: totalInc, salidas: totalExp);
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
    );
  }
}
