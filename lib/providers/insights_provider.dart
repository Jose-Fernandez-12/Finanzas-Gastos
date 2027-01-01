import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/conciliacion_service.dart';
import '../core/database_service.dart';
import '../core/insights_accionables.dart';
import 'datos_version_provider.dart';

const insightsDescartadosPrefsKey = 'insights_descartados_v1';

/// IDs de insights descartados por el usuario, persistidos en [SharedPreferences].
class InsightsDescartados extends AsyncNotifier<Set<String>> {
  @override
  Future<Set<String>> build() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getStringList(insightsDescartadosPrefsKey) ?? const []).toSet();
  }

  Future<void> descartar(String id) async {
    final actual = Set<String>.from(state.value ?? const {});
    if (!actual.add(id)) return;
    state = AsyncData(actual);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(insightsDescartadosPrefsKey, actual.toList()..sort());
  }

  Future<void> restaurarTodos() async {
    state = const AsyncData({});
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(insightsDescartadosPrefsKey);
  }
}

final insightsDescartadosProvider =
    AsyncNotifierProvider<InsightsDescartados, Set<String>>(InsightsDescartados.new);

double _numVal(Object? v) => (v as num?)?.toDouble() ?? 0.0;

/// Calcula los hallazgos accionables vigentes desde SQLite (SOLO LECTURA).
final insightsProvider = FutureProvider.autoDispose<List<InsightAccionable>>((ref) async {
  ref.watch(datosVersionProvider);
  final descartados = await ref.watch(insightsDescartadosProvider.future);
  final db = DatabaseService.instance;

  final tarjetas = await db.query(
    'SELECT * FROM tarjetas_credito WHERE activa = 1 ORDER BY id',
  );

  // Misma fuente que BandejaAclararScreen (excluye saldo inicial y centavos absorbidos).
  final pendientes = await ConciliacionService.instance.obtenerPendientes();
  final cantidadPorAclarar = pendientes.length;
  final totalPorAclarar =
      pendientes.fold<double>(0.0, (a, p) => a + p.monto.abs());

  final suscripciones = await db.query(
    'SELECT * FROM suscripciones WHERE activa = 1 ORDER BY dia_cobro ASC',
  );
  final ahorros = await db.query(
    'SELECT * FROM bolsillos_ahorro WHERE activo = 1 ORDER BY id',
  );
  final nominaRow = await db.query(
    'SELECT COALESCE(SUM(monto), 0) AS total FROM ingresos_esperados',
  );
  final nominaMensual = nominaRow.isEmpty ? 0.0 : _numVal(nominaRow.first['total']);

  final facturasRows = await db.query('''
    SELECT t.id AS tarjeta_id, t.nombre_tarjeta, t.banco,
           strftime('%Y-%m', q.fecha_vencimiento) AS mes,
           SUM(q.valor_cuota) AS total
    FROM cuotas_amortizacion q
    JOIN tarjetas_credito t ON t.id = q.tarjeta_id
    WHERE t.activa = 1 AND UPPER(q.estado) <> 'PAGADA'
    GROUP BY t.id, strftime('%Y-%m', q.fecha_vencimiento)
    ORDER BY t.id, mes ASC
  ''');

  // Tomar únicamente la próxima factura pendiente por cada tarjeta.
  final vistas = <int>{};
  final proximasFacturas = <FacturaTarjetaProxima>[];
  for (final r in facturasRows) {
    final tId = (r['tarjeta_id'] as num?)?.toInt() ?? 0;
    if (!vistas.add(tId)) continue;
    final nombre = (r['nombre_tarjeta'] ?? r['banco'] ?? 'Tarjeta').toString().trim();
    proximasFacturas.add((
      tarjetaId: tId,
      nombreTarjeta: nombre,
      mes: '${r['mes'] ?? ''}',
      total: _numVal(r['total']),
    ));
  }

  return calcularInsightsAccionables(
    tarjetas: tarjetas,
    cantidadPorAclarar: cantidadPorAclarar,
    totalPorAclarar: totalPorAclarar,
    suscripciones: suscripciones,
    ahorros: ahorros,
    proximasFacturas: proximasFacturas,
    nominaMensual: nominaMensual,
    hoy: DateTime.now(),
    descartados: descartados,
  );
});
