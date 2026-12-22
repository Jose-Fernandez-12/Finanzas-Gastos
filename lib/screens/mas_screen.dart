import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/dao/cuentas_dao.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../models/suscripcion.dart';
import '../providers/ahorros_provider.dart';
import '../providers/cuentas_cobrar_provider.dart';
import '../providers/datos_version_provider.dart';
import '../providers/gastos_provider.dart';
import '../providers/ingresos_provider.dart';
import '../providers/logros_provider.dart';
import '../providers/suscripciones_provider.dart';
import '../widgets/diseno_g.dart';
import 'ahorros_screen.dart';
import 'analytics_screen.dart';
import 'cuentas_cobrar_screen.dart';
import 'gastos_mes_screen.dart';
import 'gastos_screen.dart';
import 'historial_movimientos_screen.dart';
import 'ingresos_screen.dart';
import 'notificaciones/notification_logs_screen.dart';
import 'presupuesto_base_cero_screen.dart';
import 'reporte_detallado_screen.dart' show ReporteDetalladoView;
import 'settings_screen.dart';
import 'simulador_financiero_screen.dart';
import 'suscripciones_screen.dart';
import 'trofeos_screen.dart';

/// Más · sistema G (tablero Open Design): cuatro secciones de filas que llevan
/// a cada herramienta de la app.
class MasScreen extends ConsumerStatefulWidget {
  /// Cambia de pestaña en la barra inferior (0 Inicio, 2 Finanzas, …).
  final Function(int)? onNavigate;
  const MasScreen({super.key, this.onNavigate});

  @override
  ConsumerState<MasScreen> createState() => _MasScreenState();
}

class _MasScreenState extends ConsumerState<MasScreen> {
  late Future<List<Map<String, dynamic>>> _cuentas = CuentasDao.cuentasConSaldo();

  static String _mesActual() {
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final mes = _mesActual();
    final ingresos = ref.watch(ingresosProvider(mes));
    final gastos = ref.watch(gastosProvider(mes));
    final cobrar = ref.watch(cuentasCobrarProvider);
    final subs = ref.watch(suscripcionesProvider);
    final ahorros = ref.watch(ahorrosProvider);
    final logros = ref.watch(logrosProvider);

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async {
          ref.refrescarDatos();
          setState(() => _cuentas = CuentasDao.cuentasConSaldo());
        },
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 8, 16, 32),
          children: [
            GCabecera(titulo: 'Más'),

            // ── Dinero ──────────────────────────────────────────
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _cuentas,
              builder: (context, snap) {
                final lista = snap.data ?? const <Map<String, dynamic>>[];
                final total = lista.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
                return _Seccion(
                  titulo: 'Dinero',
                  filas: [
                    _Fila(
                      icono: Icons.account_balance_wallet_rounded,
                      titulo: 'Cuentas',
                      meta: '${formatCOP(total)} en ${lista.length} ${lista.length == 1 ? 'cuenta' : 'cuentas'}',
                      onTap: () => widget.onNavigate?.call(2),
                    ),
                    _Fila(
                      icono: Icons.trending_up_rounded,
                      tono: GTono.entrada,
                      titulo: 'Ingresos',
                      meta: _metaMontoMes(ingresos.value?.fold<double>(0, (a, i) => a + i.monto), 'este mes'),
                      onTap: () => _abrir(const IngresosScreen()),
                    ),
                    _Fila(
                      icono: Icons.trending_down_rounded,
                      titulo: 'Gastos',
                      meta: _metaMontoMes(gastos.value?.fold<double>(0, (a, g) => a + g.monto), 'este mes'),
                      onTap: () => _abrir(const GastosScreen()),
                    ),
                    _Fila(
                      icono: Icons.people_rounded,
                      titulo: 'Cuentas por cobrar',
                      meta: _metaCobrar(cobrar.value),
                      onTap: () => _abrir(const CuentasCobrarScreen()),
                    ),
                    _Fila(
                      icono: Icons.autorenew_rounded,
                      titulo: 'Suscripciones',
                      meta: _metaSuscripciones(subs.value),
                      onTap: () => _abrir(const SuscripcionesScreen()),
                    ),
                  ],
                );
              },
            ),

            // ── Planificación ───────────────────────────────────
            _Seccion(
              titulo: 'Planificación',
              filas: [
                _Fila(
                  icono: Icons.mail_outline_rounded,
                  titulo: 'Presupuesto base cero',
                  meta: 'Asigna cada peso a un sobre',
                  onTap: () => _abrir(const PresupuestoBaseCeroScreen()),
                ),
                _Fila(
                  icono: Icons.savings_rounded,
                  tono: GTono.entrada,
                  titulo: 'Ahorros y metas',
                  meta: _metaAhorros(ahorros.value),
                  onTap: () => _abrir(const AhorrosScreen()),
                ),
                _Fila(
                  icono: Icons.science_rounded,
                  titulo: 'Laboratorio financiero',
                  meta: 'Simula una compra antes de decidir',
                  onTap: () => _abrir(const SimuladorFinancieroScreen()),
                ),
              ],
            ),

            // ── Análisis ────────────────────────────────────────
            _Seccion(
              titulo: 'Análisis',
              filas: [
                _Fila(
                  icono: Icons.bar_chart_rounded,
                  tono: GTono.tarjeta,
                  titulo: 'Analíticas Pro',
                  meta: 'Proyección, categorías y tendencias',
                  onTap: () => _abrir(const AnalyticsScreen()),
                ),
                _Fila(
                  icono: Icons.description_rounded,
                  titulo: 'Reporte detallado',
                  meta: 'Resumen completo del mes',
                  onTap: () => _abrir(Scaffold(
                    appBar: AppBar(
                      title: Text('Reporte detallado', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18, color: AppTheme.textPrimary)),
                      backgroundColor: AppTheme.bgCanvas,
                      elevation: 0,
                      iconTheme: IconThemeData(color: AppTheme.textPrimary),
                    ),
                    body: const ReporteDetalladoView(),
                  )),
                ),
                _Fila(
                  icono: Icons.calendar_month_rounded,
                  titulo: 'Gastos del mes',
                  meta: 'Día a día de este mes',
                  onTap: () => _abrir(const GastosMesScreen()),
                ),
                _Fila(
                  icono: Icons.list_alt_rounded,
                  titulo: 'Historial de movimientos',
                  meta: 'Busca en meses anteriores',
                  onTap: () => _abrir(const HistorialMovimientosScreen()),
                ),
                _Fila(
                  icono: Icons.emoji_events_rounded,
                  titulo: 'Trofeos y misiones',
                  meta: _metaTrofeos(logros.value),
                  onTap: () => _abrir(const TrofeosScreen()),
                ),
              ],
            ),

            // ── Ajustes ─────────────────────────────────────────
            _Seccion(
              titulo: 'Ajustes',
              filas: [
                _Fila(
                  icono: Icons.tune_rounded,
                  titulo: 'Configuración',
                  meta: 'Notificaciones, datos y copias',
                  onTap: () => _abrir(const SettingsScreen()),
                ),
                _Fila(
                  icono: Icons.inbox_rounded,
                  titulo: 'Log de notificaciones',
                  meta: 'Lo que capturó la app',
                  onTap: () => _abrir(const NotificationLogsScreen()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _abrir(Widget pantalla) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => pantalla)).then((_) => ref.refrescarDatos());
  }

  String _metaMontoMes(double? total, String sufijo) {
    if (total == null) return 'Cargando…';
    return '${formatCOP(total)} $sufijo';
  }

  String _metaCobrar(List<dynamic>? cuentas) {
    if (cuentas == null) return 'Cargando…';
    final total = cuentas.where((c) => c.estado != 'CANCELADO').fold<double>(0, (s, c) => s + c.saldoPendiente);
    return total > 0 ? '${formatCOP(total)} pendientes' : 'Nadie te debe';
  }

  String _metaSuscripciones(List<Suscripcion>? subs) {
    if (subs == null) return 'Cargando…';
    final activas = subs.where((s) => s.activa == 1).toList();
    final total = activas.fold<double>(0, (s, x) => s + x.monto);
    return '${formatCOP(total)}/mes · ${activas.length} activas';
  }

  String _metaAhorros(List<dynamic>? metas) {
    if (metas == null) return 'Cargando…';
    final total = metas.fold<double>(0, (s, m) => s + (m.montoActual as num).toDouble());
    return '${formatCOP(total)} en ${metas.length} ${metas.length == 1 ? 'meta' : 'metas'}';
  }

  String _metaTrofeos(List<dynamic>? logros) {
    if (logros == null) return 'Cargando…';
    final hechos = logros.where((l) => l.completado == true).length;
    return '$hechos de ${logros.length} completados';
  }
}

/// Sección de Más: título opcional y lista agrupada.
class _Seccion extends StatelessWidget {
  final String? titulo;
  final List<Widget> filas;

  const _Seccion({this.titulo, required this.filas});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titulo != null) GSeccion(titulo: titulo!, padding: const EdgeInsets.fromLTRB(4, 0, 4, 8)),
          GLista(filas: filas),
        ],
      ),
    );
  }
}

/// Fila de Más: icono con tinte, título, meta y chevron.
class _Fila extends StatelessWidget {
  final IconData icono;
  final GTono tono;
  final String titulo;
  final String? meta;
  final VoidCallback onTap;

  const _Fila({
    required this.icono,
    this.tono = GTono.neutral,
    required this.titulo,
    this.meta,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GFila(
      leading: GIcono(icono, tono: tono),
      titulo: titulo,
      meta: meta,
      chevron: true,
      onTap: onTap,
    );
  }
}
