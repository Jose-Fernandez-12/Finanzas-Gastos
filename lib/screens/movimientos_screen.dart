import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/ingresos_provider.dart';
import '../providers/gastos_provider.dart';
import '../models/ingreso.dart';
import '../models/gasto_fijo.dart';
import '../widgets/diseno_g.dart';
import 'presupuesto_base_cero_screen.dart';
import 'ingresos_screen.dart';
import 'gastos_screen.dart';
import 'historial_movimientos_screen.dart';

part 'movimientos/movimientos_widgets.dart';

/// Movimientos · sistema G (tablero Open Design): periodo, resumen de entradas
/// y salidas, filtro por tipo y lista agrupada por día.
class MovimientosScreen extends ConsumerStatefulWidget {
  const MovimientosScreen({super.key});

  @override
  ConsumerState<MovimientosScreen> createState() => _MovimientosScreenState();
}

typedef _Periodo = ({String label, String? mes});

class _MovimientosScreenState extends ConsumerState<MovimientosScreen> {
  int _periodoIndex = 1; // 0=Semana, 1=Mes, 2=Año
  int _filtroTipo = 0; // 0=Todos, 1=Ingresos, 2=Gastos

  static final List<_Periodo> _periodos = [
    (label: 'Semana', mes: 'week:${_fechaHoy()}'),
    (label: 'Mes',    mes: _mesActual()),
    (label: 'Año',    mes: 'year:${_yearActual()}'),
  ];

  static const _meses = [
    'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
    'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
  ];

  static String _fechaHoy() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
  }

  static String _yearActual() {
    return DateTime.now().year.toString();
  }

  static String _mesActual() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final mes = _periodos[_periodoIndex].mes;
    final ingresosAsync = ref.watch(ingresosProvider(mes));
    final gastosAsync   = ref.watch(gastosProvider(mes));
    final ahora = DateTime.now();

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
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
                ),
              ),
            ),

            // ── Selector de periodo ───────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverToBoxAdapter(
                child: GSegmentado(
                  opciones: [for (final p in _periodos) p.label],
                  seleccionado: _periodoIndex,
                  onSelect: (i) => setState(() => _periodoIndex = i),
                ),
              ),
            ),

            // ── Resumen ───────────────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              sliver: SliverToBoxAdapter(
                child: _ResumenFromAsync(
                  ingresosAsync: ingresosAsync,
                  gastosAsync: gastosAsync,
                ),
              ),
            ),

            // ── Filtro por tipo ───────────────────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              sliver: SliverToBoxAdapter(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (i, texto) in const [(0, 'Todos'), (1, 'Ingresos'), (2, 'Gastos')])
                      GChip(
                        texto: texto,
                        seleccionado: _filtroTipo == i,
                        onTap: () => setState(() => _filtroTipo = i),
                      ),
                  ],
                ),
              ),
            ),

            // ── Presupuesto base cero (acceso) ────────────────────
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              sliver: SliverToBoxAdapter(
                child: GAviso(
                  icono: Icons.account_balance_wallet_outlined,
                  tono: GTono.tarjeta,
                  titulo: 'Presupuesto base cero',
                  meta: 'Asigna cada peso a un sobre',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const PresupuestoBaseCeroScreen()),
                  ).then((_) => ref.refrescarDatos()),
                ),
              ),
            ),

            // ── Movimientos agrupados por día ─────────────────────
            ...ingresosAsync.when<List<Widget>>(
              loading: () => const <Widget>[SliverToBoxAdapter(child: _Cargando())],
              error: (_, _) => const <Widget>[SliverToBoxAdapter(child: SizedBox.shrink())],
              data: (ingresos) => gastosAsync.when<List<Widget>>(
                loading: () => const <Widget>[SliverToBoxAdapter(child: _Cargando())],
                error: (_, _) => const <Widget>[SliverToBoxAdapter(child: SizedBox.shrink())],
                data: (gastos) => _slivers(context, ingresos, gastos),
              ),
            ),

            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
              sliver: SliverToBoxAdapter(
                child: GAviso(
                  icono: Icons.history_rounded,
                  titulo: 'Historial de movimientos',
                  meta: 'Busca en meses anteriores',
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const HistorialMovimientosScreen()),
                  ),
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }

  /// Lista agrupada por día: cada grupo es un título y una lista de filas.
  List<Widget> _slivers(BuildContext context, List<Ingreso> ingresos, List<GastoFijo> gastos) {
    final items = _buildMovimientos(ingresos, gastos);
    if (items.isEmpty) {
      return [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          sliver: SliverToBoxAdapter(child: _EmptyState(periodo: _periodos[_periodoIndex].label)),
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
      for (final (label, txs) in grupos)
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _TxDateHeader(label: label),
                GLista(filas: [for (final tx in txs) _TransactionRow(tx: tx)]),
              ],
            ),
          ),
        ),
    ];
  }

  /// Combina y ordena ingresos + gastos por fecha, agrupa por dia, filtra por periodo
  List<Object> _buildMovimientos(List<Ingreso> ingresos, List<GastoFijo> gastos) {
    // Unificar en una lista tipada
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
        categoria: g.categoriaNombre ?? 'Gasto',
        monto: g.monto,
        fecha: g.fechaUltimoPago ?? g.mesReferencia,
        isIngreso: false,
        color: g.categoriaColor,
        gasto: g,
      )),
    ];

    if (all.isEmpty) return [];

    // Filtrar en memoria para vistas específicas de Semana y Año
    if (_periodoIndex == 0) { // Semana
      final now = DateTime.now();
      final monday = now.subtract(Duration(days: now.weekday - 1));
      final sunday = monday.add(const Duration(days: 6));
      final start = DateTime(monday.year, monday.month, monday.day);
      final end = DateTime(sunday.year, sunday.month, sunday.day, 23, 59, 59);

      all.removeWhere((item) {
        try {
          final dt = DateTime.parse(item.fecha);
          return dt.isBefore(start) || dt.isAfter(end);
        } catch (_) {
          return true; // Excluir si la fecha no tiene formato válido de día en vista semanal (ej. '2026-08' sin pagar)
        }
      });
    } else if (_periodoIndex == 2) { // Año
      final currentYear = DateTime.now().year;
      all.removeWhere((item) {
        try {
          final dt = DateTime.parse(item.fecha);
          return dt.year != currentYear;
        } catch (_) {
          return !item.fecha.startsWith('$currentYear');
        }
      });
    }

    if (_filtroTipo == 1) { // Ingresos
      all.removeWhere((item) => !item.isIngreso);
    } else if (_filtroTipo == 2) { // Gastos
      all.removeWhere((item) => item.isIngreso);
    }

    // Ordenar por fecha DESC
    all.sort((a, b) => b.fecha.compareTo(a.fecha));

    // Agrupar por dia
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

  String _formatDayLabel(String isoDate) {
    try {
      final dt = DateTime.parse(isoDate);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final yesterday = today.subtract(const Duration(days: 1));
      final day = DateTime(dt.year, dt.month, dt.day);
      if (day == today) return 'Hoy';
      if (day == yesterday) return 'Ayer';
      return formatFecha(isoDate);
    } catch (_) {
      return isoDate;
    }
  }
}

/// Resumen del periodo a partir de los dos providers (ingresos y gastos).
class _ResumenFromAsync extends StatelessWidget {
  final AsyncValue<List<Ingreso>> ingresosAsync;
  final AsyncValue<List<GastoFijo>> gastosAsync;

  const _ResumenFromAsync({required this.ingresosAsync, required this.gastosAsync});

  @override
  Widget build(BuildContext context) {
    final ingresos = ingresosAsync.value ?? [];
    final gastos = gastosAsync.value ?? [];
    final totalInc = ingresos.fold<double>(0, (s, i) => s + i.monto);
    final totalExp = gastos.fold<double>(0, (s, g) => s + g.monto);
    return _ResumenMovimientos(entradas: totalInc, salidas: totalExp, balance: totalInc - totalExp);
  }
}

class _Cargando extends StatelessWidget {
  const _Cargando();

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.all(24),
      child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
    );
  }
}
