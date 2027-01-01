import 'package:flutter/material.dart';
import '../core/resumen_mensual.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../widgets/diseno_g.dart';
import 'cuentas/bandeja_aclarar_screen.dart';
import 'gastos_screen.dart';

typedef _Detalle = ({Map<String, List<Map<String, dynamic>>> grupos, Map<String, List<Map<String, dynamic>>> aparte});

/// Salidas del mes · sistema G: lo que salió de las cuentas, por grupo. El total
/// es el mismo de Inicio; lo que aún no ha salido va aparte y no suma.
class GastosMesScreen extends StatefulWidget {
  const GastosMesScreen({super.key});
  @override
  State<GastosMesScreen> createState() => _GastosMesScreenState();
}

class _GastosMesScreenState extends State<GastosMesScreen> {
  late Future<_Detalle> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<_Detalle> _load() => ResumenMensual.instance.detalleSalidas(mesActual());

  Future<void> _aclarar() async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => const BandejaAclararScreen()));
    if (!mounted) return;
    setState(() {
      _future = _load();
    });
  }

  double _sum(List<Map<String, dynamic>> l) =>
      l.fold(0.0, (a, e) => a + ((e['monto'] as num?)?.toDouble() ?? 0));

  List<Widget> _grupo(MapEntry<String, List<Map<String, dynamic>>> e) => [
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
                        trailing: GCifra('${(r['monto'] as num) < 0 ? '+' : '−'}${formatCOP((r['monto'] as num).toDouble().abs())}',
                            tamano: 15, peso: FontWeight.w700),
                        onTap: r['por_aclarar'] == true ? _aclarar : null,
                      ),
                  ]),
      ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: FutureBuilder<_Detalle>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) {
            return Center(child: CircularProgressIndicator(color: AppTheme.primary));
          }
          final data = snap.data!.grupos;
          final aparte = snap.data!.aparte;
          final total = data.values.fold(0.0, (a, l) => a + _sum(l));
          return ListView(
            padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
            children: [
              GCabeceraSecundaria(
                titulo: 'Salidas del mes',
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
                    const GEtiqueta('Salió de tus cuentas'),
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
              for (final e in data.entries) ..._grupo(e),
              if (aparte.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text('Todavía no ha salido de tus cuentas y no suma arriba:', style: AppTheme.cuerpoSecundario),
                for (final e in aparte.entries) ..._grupo(e),
              ],
            ],
          );
        },
      ),
    );
  }
}
