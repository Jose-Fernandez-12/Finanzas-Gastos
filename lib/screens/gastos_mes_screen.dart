import 'package:flutter/material.dart';
import '../core/resumen_mensual.dart';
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

  Future<Map<String, List<Map<String, dynamic>>>> _load() =>
      ResumenMensual.instance.detalleGastos(mesActual());

  double _sum(List<Map<String, dynamic>> l) =>
      l.fold(0.0, (a, e) => a + ((e['monto'] as num?)?.toDouble() ?? 0));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: Text('Gastos del mes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.textPrimary)),
        backgroundColor: AppTheme.bgCanvas,
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.textPrimary),
        actions: [
          IconButton(
            tooltip: 'Agregar o editar gastos fijos',
            icon: Icon(Icons.edit_note_rounded, color: AppTheme.textSecondary),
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
                  Text(formatCOP(_sum(e.value)), style: TextStyle(color: AppTheme.textMuted, fontWeight: FontWeight.w600)),
                ]),
                const SizedBox(height: 8),
                if (e.value.isEmpty)
                  Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Sin movimientos este mes', style: TextStyle(color: AppTheme.textMuted))),
                for (final r in e.value)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('${r['nombre']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (e.key == 'Gastos fijos')
                          Text('Día ${r['detalle']} de cada mes', style: TextStyle(color: AppTheme.textMuted, fontSize: 12))
                        else
                          Text('${r['detalle']}', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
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
