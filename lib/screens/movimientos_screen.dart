import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/ingresos_provider.dart';
import '../providers/gastos_provider.dart';
import '../providers/presupuesto_provider.dart';
import '../models/ingreso.dart';
import '../models/gasto_fijo.dart';
import 'presupuesto_base_cero_screen.dart';
import 'ingresos_screen.dart';
import 'gastos_screen.dart';
import 'historial_movimientos_screen.dart';

part 'movimientos/movimientos_widgets.dart';

/// Pantalla unificada: Ingresos + Gastos + Presupuesto base cero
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
    final sobresAsync   = ref.watch(presupuestoProvider(_mesActual()));

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: CustomScrollView(
        slivers: [
          // ── Header ───────────────────────────────────────────
          SliverToBoxAdapter(
            child: _MovHeader(
              onFilter: () => _mostrarFiltros(context),
            ),
          ),

          // ── Selector de periodo ───────────────────────────────
          SliverToBoxAdapter(
            child: _PeriodSelector(
              selected: _periodoIndex,
              onSelect: (i) => setState(() => _periodoIndex = i),
            ),
          ),

          // ── Resumen ───────────────────────────────────────────
          SliverToBoxAdapter(
            child: _ResumenCard(
              ingresosAsync: ingresosAsync,
              gastosAsync: gastosAsync,
            ),
          ),

          // ── Sobres de presupuesto ─────────────────────────────
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: 'Presupuesto Base Cero',
              actionLabel: '+ Sobre',
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const PresupuestoBaseCeroScreen()),
              ).then((_) => ref.refrescarDatos()),
            ),
          ),
          SliverToBoxAdapter(
            child: sobresAsync.when(
              loading: () => const SizedBox(
                height: 120,
                child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
              ),
              error: (_, _) => const SizedBox.shrink(),
              data: (state) => _SobresCarrusel(
                sobres: state.sobres,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const PresupuestoBaseCeroScreen()),
                ).then((_) => ref.refrescarDatos()),
              ),
            ),
          ),

          // ── Ultimos movimientos ───────────────────────────────
          SliverToBoxAdapter(
            child: _SectionHeader(
              title: 'Últimos movimientos',
              actionLabel: 'Ver todo',
              onAction: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const HistorialMovimientosScreen()),
              ),
            ),
          ),

          // Combina ingresos y gastos en una lista ordenada por fecha
          ingresosAsync.when(
            loading: () => const SliverToBoxAdapter(
              child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
            ),
            error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
            data: (ingresos) => gastosAsync.when(
              loading: () => const SliverToBoxAdapter(
                child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
              ),
              error: (_, _) => const SliverToBoxAdapter(child: SizedBox.shrink()),
              data: (gastos) {
                final items = _buildMovimientos(ingresos, gastos);
                if (items.isEmpty) {
                  return SliverToBoxAdapter(
                    child: _EmptyState(periodo: _periodos[_periodoIndex].label),
                  );
                }
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) {
                      final item = items[i];
                      if (item is _DateHeader) {
                        return _TxDateHeader(label: item.label);
                      } else if (item is _TxItem) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: _TransactionRow(tx: item),
                        );
                      }
                      return const SizedBox.shrink();
                    },
                    childCount: items.length,
                  ),
                );
              },
            ),
          ),

          const SliverToBoxAdapter(child: SizedBox(height: 32)),
        ],
      ),
    );
  }

  void _mostrarFiltros(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.bgCanvas,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Filtrar Movimientos', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppTheme.textPrimary)),
              const SizedBox(height: 16),
              ListTile(
                title: Text('Todos', style: TextStyle(color: AppTheme.textPrimary)),
                trailing: _filtroTipo == 0 ? const Icon(Icons.check, color: AppTheme.primary) : null,
                onTap: () {
                  setState(() => _filtroTipo = 0);
                  Navigator.pop(context);
                },
              ),
              ListTile(
                title: Text('Solo Ingresos', style: TextStyle(color: AppTheme.textPrimary)),
                trailing: _filtroTipo == 1 ? const Icon(Icons.check, color: AppTheme.primary) : null,
                onTap: () {
                  setState(() => _filtroTipo = 1);
                  Navigator.pop(context);
                },
              ),
              ListTile(
                title: Text('Solo Gastos', style: TextStyle(color: AppTheme.textPrimary)),
                trailing: _filtroTipo == 2 ? const Icon(Icons.check, color: AppTheme.primary) : null,
                onTap: () {
                  setState(() => _filtroTipo = 2);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        );
      },
    );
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
