import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/dao/ingresos_dao.dart';
import '../core/dao/gastos_dao.dart';
import '../models/ingreso.dart';
import '../models/gasto_fijo.dart';
import 'ingresos_screen.dart';
import 'gastos_screen.dart';

final allIngresosProvider = FutureProvider<List<Ingreso>>((ref) async {
  ref.watch(datosVersionProvider);
  return await IngresosDao.instance.getIngresos(mes: 'all');
});

final allGastosProvider = FutureProvider<List<GastoFijo>>((ref) async {
  ref.watch(datosVersionProvider);
  return await GastosDao.instance.getGastosFijos(mes: 'all');
});

const _mesesLargos = [
  'Enero', 'Febrero', 'Marzo', 'Abril', 'Mayo', 'Junio',
  'Julio', 'Agosto', 'Septiembre', 'Octubre', 'Noviembre', 'Diciembre',
];

/// Historial de movimientos · sistema G: buscador, filtro por mes, resumen del
/// resultado y filas agrupadas por día.
class HistorialMovimientosScreen extends ConsumerStatefulWidget {
  const HistorialMovimientosScreen({super.key});

  @override
  ConsumerState<HistorialMovimientosScreen> createState() => _HistorialMovimientosScreenState();
}

class _HistorialMovimientosScreenState extends ConsumerState<HistorialMovimientosScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String? _mesSel; // 'yyyy-MM' o null = todos

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(() {
      setState(() {
        _searchQuery = _searchCtrl.text.trim().toLowerCase();
      });
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ingresosAsync = ref.watch(allIngresosProvider);
    final gastosAsync = ref.watch(allGastosProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ingresosAsync.when(
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(error: err),
        data: (ingresos) => gastosAsync.when(
          loading: () => const EstadoCargando(),
          error: (err, _) => EstadoError(error: err),
          data: (gastos) {
            final meses = _mesesDisponibles(ingresos, gastos);
            final items = _buildAndFilterMovimientos(ingresos, gastos);
            final txs = items.whereType<_TxItem>().toList();
            final entradas = txs.where((t) => t.isIngreso).fold<double>(0, (s, t) => s + t.monto);
            final salidas = txs.where((t) => !t.isIngreso).fold<double>(0, (s, t) => s + t.monto);

            return ListView(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
              children: [
                GCabeceraSecundaria(
                  titulo: 'Historial de movimientos',
                  tooltipVolver: 'Volver',
                  onVolver: () => Navigator.maybePop(context),
                ),
                const SizedBox(height: 8),

                // ── Buscador ───────────────────────────────────────
                TextField(
                  controller: _searchCtrl,
                  decoration: InputDecoration(
                    hintText: 'Buscar por concepto o categoría',
                    prefixIcon: Icon(Icons.search_rounded, color: AppTheme.textMuted),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            tooltip: 'Limpiar búsqueda',
                            icon: Icon(Icons.clear_rounded, color: AppTheme.textMuted),
                            onPressed: () => _searchCtrl.clear(),
                          )
                        : null,
                    filled: true,
                    fillColor: AppTheme.bgCard,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2),
                      borderSide: BorderSide(color: AppTheme.borderLight),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2),
                      borderSide: BorderSide(color: AppTheme.borderLight),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2),
                      borderSide: BorderSide(color: AppTheme.primary, width: 1.5),
                    ),
                  ),
                ),

                // ── Filtro por mes ─────────────────────────────────
                if (meses.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        GChip(texto: 'Todos', seleccionado: _mesSel == null, onTap: () => setState(() => _mesSel = null)),
                        for (final m in meses) ...[
                          const SizedBox(width: 8),
                          GChip(
                            texto: _etiquetaMes(m),
                            seleccionado: _mesSel == m,
                            onTap: () => setState(() => _mesSel = m),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],

                // ── Resumen del resultado ──────────────────────────
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(
                    '${txs.length} ${txs.length == 1 ? 'movimiento' : 'movimientos'} · '
                    '+${formatCOP(entradas)} · −${formatCOP(salidas)}',
                    style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                  ),
                ),

                // ── Lista ──────────────────────────────────────────
                if (items.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 24),
                    child: GTarjeta(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.search_off_rounded, size: 40, color: AppTheme.textMuted),
                          const SizedBox(height: 12),
                          Text('No se encontraron movimientos',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                          const SizedBox(height: 6),
                          Text(
                            _searchQuery.isNotEmpty ? 'Nada coincide con «${_searchCtrl.text.trim()}». Prueba otra palabra.' : 'Este periodo no tiene movimientos.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final grupo in _agrupar(items)) ...[
                    GSeccion(titulo: grupo.$1, padding: const EdgeInsets.fromLTRB(4, 16, 4, 8)),
                    GLista(filas: [for (final tx in grupo.$2) _TransactionRow(tx: tx)]),
                  ],
              ],
            );
          },
        ),
      ),
    );
  }

  List<String> _mesesDisponibles(List<Ingreso> ingresos, List<GastoFijo> gastos) {
    final set = <String>{};
    for (final i in ingresos) {
      if (i.fecha.length >= 7) set.add(i.fecha.substring(0, 7));
    }
    for (final g in gastos) {
      final f = g.fechaUltimoPago ?? g.mesReferencia;
      if (f.length >= 7) set.add(f.substring(0, 7));
    }
    final lista = set.toList()..sort((a, b) => b.compareTo(a));
    return lista;
  }

  String _etiquetaMes(String ym) {
    final mes = int.tryParse(ym.substring(5, 7)) ?? 1;
    return _mesesLargos[mes - 1].substring(0, 3);
  }

  /// Agrupa las filas por día manteniendo el orden (ya viene ordenado por fecha).
  List<(String, List<_TxItem>)> _agrupar(List<Object> items) {
    final grupos = <(String, List<_TxItem>)>[];
    for (final it in items) {
      if (it is _DateHeader) {
        grupos.add((it.label, <_TxItem>[]));
      } else if (it is _TxItem && grupos.isNotEmpty) {
        grupos.last.$2.add(it);
      }
    }
    return grupos;
  }

  List<Object> _buildAndFilterMovimientos(List<Ingreso> ingresos, List<GastoFijo> gastos) {
    var filteredIngresos = ingresos;
    var filteredGastos = gastos;

    if (_mesSel != null) {
      filteredIngresos = filteredIngresos.where((i) => i.fecha.startsWith(_mesSel!)).toList();
      filteredGastos = filteredGastos
          .where((g) => (g.fechaUltimoPago ?? g.mesReferencia).startsWith(_mesSel!))
          .toList();
    }

    if (_searchQuery.isNotEmpty) {
      filteredIngresos = filteredIngresos.where((i) {
        final desc = (i.descripcion ?? '').toLowerCase();
        final cat = (i.categoriaNombre ?? '').toLowerCase();
        return desc.contains(_searchQuery) || cat.contains(_searchQuery);
      }).toList();

      filteredGastos = filteredGastos.where((g) {
        final name = g.nombre.toLowerCase();
        final cat = (g.categoriaNombre ?? '').toLowerCase();
        return name.contains(_searchQuery) || cat.contains(_searchQuery);
      }).toList();
    }

    final all = <_TxItem>[
      ...filteredIngresos.map((i) => _TxItem(
            id: 'i${i.id}',
            nombre: i.descripcion ?? i.categoriaNombre ?? 'Ingreso',
            categoria: i.categoriaNombre ?? 'Ingreso',
            monto: i.monto,
            fecha: i.fecha,
            isIngreso: true,
            color: i.categoriaColor,
            ingreso: i,
          )),
      ...filteredGastos.map((g) => _TxItem(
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

class _DateHeader {
  final String label;
  const _DateHeader({required this.label});
}

class _TxItem {
  final String id;
  final String nombre;
  final String categoria;
  final double monto;
  final String fecha;
  final bool isIngreso;
  final String? color;
  final Ingreso? ingreso;
  final GastoFijo? gasto;

  const _TxItem({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.monto,
    required this.fecha,
    required this.isIngreso,
    this.color,
    this.ingreso,
    this.gasto,
  });
}

class _TransactionRow extends ConsumerWidget {
  final _TxItem tx;
  const _TransactionRow({required this.tx});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = tx.isIngreso ? AppTheme.posColor : AppTheme.textPrimary;

    return GFila(
      leading: GIcono(
        tx.isIngreso ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        tono: tx.isIngreso ? GTono.entrada : GTono.neutral,
      ),
      titulo: tx.nombre,
      meta: '${tx.isIngreso ? 'Ingreso' : 'Gasto'} · ${tx.categoria}',
      trailing: GCifra(
        '${tx.isIngreso ? '+' : '−'}${formatCOP(tx.monto)}',
        color: color,
        tamano: 14,
        peso: FontWeight.w700,
      ),
      onTap: () {
        if (tx.isIngreso && tx.ingreso != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
            builder: (_) => FormIngreso(
              ingreso: tx.ingreso,
              onSave: (_) {
                ref.refrescarDatos();
              },
            ),
          );
        } else if (!tx.isIngreso && tx.gasto != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
            builder: (_) => FormGasto(
              gastoExistente: tx.gasto,
              onSave: (_) {
                ref.refrescarDatos();
              },
            ),
          );
        }
      },
    );
  }
}
