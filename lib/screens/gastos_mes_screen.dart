import 'package:flutter/material.dart';
import '../core/resumen_mensual.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../widgets/diseno_g.dart';
import 'gastos_screen.dart';

/// Gastos del mes · sistema G: total del mes y una lista por grupo (gastos
/// fijos, cuotas de tarjeta y suscripciones).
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
      backgroundColor: Colors.transparent,
      body: FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          final data = snap.data!;
          final total = data.values.fold(0.0, (a, l) => a + _sum(l));
          return ListView(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
            children: [
              GCabeceraSecundaria(
                titulo: 'Gastos del mes',
                tooltipVolver: 'Volver',
                onVolver: () => Navigator.maybePop(context),
                accion: GIconoBoton(
                  icono: Icons.edit_note_rounded,
                  tooltip: 'Agregar o editar gastos',
                  onTap: () async {
                    await Navigator.push(context, MaterialPageRoute(builder: (_) => const GastosScreen()));
                    if (!mounted) return;
                    setState(() {
                      _future = _load();
                    });
                  },
                ),
              ),
              const SizedBox(height: 8),
              GHero(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const GEtiqueta('Total del mes'),
                    const SizedBox(height: 6),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '−${formatCOP(total)}',
                        style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 34, fontWeight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${data.values.fold(0, (a, l) => a + l.length)} movimientos en ${data.length} grupos',
                      style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                    ),
                  ],
                ),
              ),
              for (final e in data.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Row(children: [
                    Expanded(child: GSeccion(titulo: e.key)),
                    Text(formatCOP(_sum(e.value)), style: AppTheme.monoStyle(color: AppTheme.textMuted, fontSize: 14)),
                  ]),
                ),
                const SizedBox(height: 8),
                if (e.value.isEmpty)
                  GTarjeta(
                    child: Text('Sin movimientos este mes', style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                  )
                else
                  GLista(filas: [
                    for (final r in e.value)
                      GFila(
                        leading: GIcono(Icons.arrow_outward_rounded, tono: GTono.salida),
                        titulo: '${r['nombre']}',
                        meta: '${r['detalle']}',
                        trailing: GCifra('−${formatCOP((r['monto'] as num).toDouble())}', tamano: 15, peso: FontWeight.w700),
                      ),
                  ]),
              ],
            ],
          );
        },
      ),
    );
  }
}
