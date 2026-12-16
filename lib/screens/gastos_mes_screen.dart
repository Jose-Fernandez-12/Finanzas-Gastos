import 'package:flutter/material.dart';
import '../core/database_service.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import 'gastos_screen.dart';

/// Detalle de todo lo que compone "Gastos" del mes: gastos fijos, cuotas de
/// tarjeta que vencen este mes y suscripciones activas.
class GastosMesScreen extends StatefulWidget {
  const GastosMesScreen({super.key});
  @override
  State<GastosMesScreen> createState() => _GastosMesScreenState();
}

class _GastosMesScreenState extends State<GastosMesScreen> {
  late Future<Map<String, List<Map<String, dynamic>>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<Map<String, List<Map<String, dynamic>>>> _load() async {
    final now = DateTime.now();
    final mes = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final db = DatabaseService.instance;
    final fijos = await db.query(
      "SELECT nombre, monto, dia_pago AS detalle FROM gastos_fijos WHERE activo = 1 AND (es_fijo = 1 OR mes_referencia = ?) AND nombre NOT LIKE 'Cuota TC:%' ORDER BY dia_pago",
      [mes]);
    final cuotas = await db.query(
      "SELECT cp.descripcion AS nombre, c.valor_cuota AS monto, t.banco || ' · cuota ' || c.numero_cuota || '/' || cp.num_cuotas || ' · vence ' || c.fecha_vencimiento AS detalle FROM cuotas_amortizacion c JOIN compras_tarjeta cp ON c.compra_id = cp.id JOIN tarjetas_credito t ON t.id = c.tarjeta_id WHERE c.numero_cuota = cp.cuota_actual AND c.estado = 'PENDIENTE' AND strftime('%Y-%m', c.fecha_vencimiento) = ? ORDER BY c.fecha_vencimiento",
      [mes]);
    final subs = await db.query(
      "SELECT nombre, CASE frecuencia WHEN 'Anual' THEN monto / 12.0 WHEN 'Semanal' THEN monto * 52.0 / 12.0 ELSE monto END AS monto, frecuencia AS detalle FROM suscripciones WHERE activa = 1 ORDER BY dia_cobro");
    return {'Gastos fijos': fijos, 'Cuotas de tarjeta del mes': cuotas, 'Suscripciones': subs};
  }

  double _sum(List<Map<String, dynamic>> l) =>
      l.fold(0.0, (a, e) => a + ((e['monto'] as num?)?.toDouble() ?? 0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: const Text('Gastos del mes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.textPrimary)),
        backgroundColor: AppTheme.bgCanvas,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.textPrimary),
        actions: [
          IconButton(
            tooltip: 'Agregar o editar gastos fijos',
            icon: const Icon(Icons.edit_note_rounded, color: AppTheme.textSecondary),
            onPressed: () async {
              await Navigator.push(context, MaterialPageRoute(builder: (_) => const GastosScreen()));
              setState(() => _future = _load());
            },
          ),
        ],
      ),
      body: FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          final data = snap.data!;
          final total = data.values.fold(0.0, (a, l) => a + _sum(l));
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  const Text('Total del mes', style: TextStyle(fontWeight: FontWeight.w600)),
                  Text('-${formatCOP(total)}', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 18, fontWeight: FontWeight.w800)),
                ]),
              ),
              for (final e in data.entries) ...[
                const SizedBox(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(e.key, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(formatCOP(_sum(e.value)), style: const TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 8),
                if (e.value.isEmpty)
                  const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Sin movimientos este mes', style: TextStyle(color: AppTheme.textMuted))),
                for (final r in e.value)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['nombre']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (e.key == 'Gastos fijos')
                          Text('Día ${r['detalle']} de cada mes', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12))
                        else
                          Text('${r['detalle']}', style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                      ])),
                      Text('-${formatCOP((r['monto'] as num).toDouble())}', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 14, fontWeight: FontWeight.w700)),
                    ]),
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}
