import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/resaltar_al_llegar.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/modal_g.dart';
import '../widgets/forma_g.dart';
import '../widgets/g_donut.dart';
import '../widgets/dialogo_g.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/flujo_caja.dart' show diaDelMes;
import '../core/formatters.dart';
import '../core/dao/ahorros_dao.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/local_repository.dart';
import '../core/plan_meta.dart';
import '../providers/ahorros_provider.dart';

import '../models/bolsillo_ahorro.dart';

final _cuentasNombreProvider = FutureProvider.autoDispose<Map<int, String>>((ref) async {
  ref.watch(datosVersionProvider);
  final cuentas = await CuentasDao.cuentasConSaldo();
  return {
    for (final c in cuentas) (c['id'] as num).toInt(): '${c['nombre']}',
  };
});

/// Ahorros y metas · sistema G (tablero Open Design): total ahorrado frente a
/// las metas, tarjeta por meta con su avance y aporte.
class AhorrosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  /// Meta a la que hay que ir al abrir (se llega tocándola en Inicio).
  final int? resaltarId;

  const AhorrosScreen({super.key, this.abrirFormulario = false, this.resaltarId});
  @override
  ConsumerState<AhorrosScreen> createState() => _AhorrosScreenState();
}

class _AhorrosScreenState extends ConsumerState<AhorrosScreen> {
  @override
  Widget build(BuildContext context) {
    final ahorrosAsync = ref.watch(ahorrosProvider);
    final nombresCuentas = ref.watch(_cuentasNombreProvider).value ?? const <int, String>{};
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: ahorrosAsync.when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (ahorrosList) {
              final totalAcumulado = ahorrosList.fold<double>(0, (s, b) => s + b.montoActual);
              final totalMeta = ahorrosList.fold<double>(0, (s, b) => s + b.metaMonto);

              return ListView(
                // Para llegar a la meta pedida, su tarjeta tiene que estar construida.
                scrollCacheExtent: widget.resaltarId == null ? null : const ScrollCacheExtent.pixels(5000),
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Ahorros y metas',
                    tooltipVolver: 'Volver',
                    onVolver: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(height: 8),

                  _BannerAhorros(total: totalAcumulado, meta: totalMeta),

                  if (totalAcumulado > 0) ...[
                    const SizedBox(height: 16),
                    _ReparteAhorro(bolsillos: ahorrosList),
                  ],

                  const SizedBox(height: 20),
                  GSeccion(
                    titulo: 'Metas',
                    accionLabel: 'Nueva meta',
                    onAccion: () => _showForm(context, ref),
                  ),
                  const SizedBox(height: 8),
                  if (ahorrosList.isEmpty)
                    GTarjeta(
                      child: Text(
                        'Sin metas de ahorro. Crea una, por ejemplo un fondo de emergencia o un viaje.',
                        style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    for (final b in ahorrosList) ...[
                      ResaltarAlLlegar(
                        activo: b.id == widget.resaltarId,
                        radioTarjeta: AppTheme.radiusLg,
                        child: _BolsilloCard(
                          bolsillo: b,
                          nombreCuenta: b.cuentaId != null ? nombresCuentas[b.cuentaId!] : null,
                          onAporte: () => _showMovimientoDialog(context, ref, b, esRetiro: false),
                          onRetiro: () => _showMovimientoDialog(context, ref, b, esRetiro: true),
                          onHistorial: () => _showHistorialDialog(context, ref, b),
                          onEdit: () => _showForm(context, ref, bolsillo: b),
                          onDelete: () => _confirmDelete(context, ref, b),
                          onAjustar: (cuota) async {
                            await LocalRepository.instance.ajustarCuotaAhorro(b.id, cuota);
                            ref.refrescarDatos();
                          },
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showForm(BuildContext context, WidgetRef ref, {BolsilloAhorro? bolsillo}) {
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder:            (_) => FormaCaja(
        clave: 'sheet',
        fondo: AppTheme.bgCard,
        radio: AppTheme.radiusSheet,
        superiorSolo: true,
        child: _FormAhorro(
          existente: bolsillo,
          onSave: () {
            ref.refrescarDatos();
          },
        ),
      ),
    );
  }

  Future<void> _showMovimientoDialog(
    BuildContext context,
    WidgetRef ref,
    BolsilloAhorro bolsillo, {
    required bool esRetiro,
  }) async {
    final cuentas = await CuentasDao.cuentasConSaldo();
    if (!context.mounted) return;
    String? nombreVinculada;
    if (bolsillo.cuentaId != null) {
      final match = cuentas.where((c) => (c['id'] as num).toInt() == bolsillo.cuentaId).firstOrNull;
      nombreVinculada = match?['nombre']?.toString();
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => _HojaMovimientoAhorro(
        bolsillo: bolsillo,
        cuentas: cuentas,
        esRetiro: esRetiro,
        nombreCuentaVinculada: nombreVinculada,
        onGuardado: () {
          if (context.mounted) ref.refrescarDatos();
        },
      ),
    );
  }

  Future<void> _showHistorialDialog(
    BuildContext context,
    WidgetRef ref,
    BolsilloAhorro bolsillo,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => _HojaHistorialAportes(
        bolsillo: bolsillo,
        onCambio: () {
          if (context.mounted) ref.refrescarDatos();
        },
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, BolsilloAhorro b) async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar bolsillo',
      detalle: '¿Seguro que deseas eliminar "${b.nombre}"?',
    );
    if (ok != true) return;
    await LocalRepository.instance.deleteAhorro(b.id);
    if (context.mounted) ref.refrescarDatos();
  }
}

class _HojaMovimientoAhorro extends StatefulWidget {
  final BolsilloAhorro bolsillo;
  final List<Map<String, dynamic>> cuentas;
  final bool esRetiro;
  final String? nombreCuentaVinculada;
  final VoidCallback onGuardado;

  const _HojaMovimientoAhorro({
    required this.bolsillo,
    required this.cuentas,
    required this.esRetiro,
    this.nombreCuentaVinculada,
    required this.onGuardado,
  });

  @override
  State<_HojaMovimientoAhorro> createState() => _HojaMovimientoAhorroState();
}

class _HojaMovimientoAhorroState extends State<_HojaMovimientoAhorro> {
  static const _sinCuenta = 0;

  final _montoCtrl = TextEditingController();

  /// Null = aún no elige. Hay que elegir, aunque sea [_sinCuenta]: si no, el
  /// aporte se guardaba sin mover el saldo y no aparecía en Inicio.
  int? _cuentaSeleccionadaId;
  bool _guardando = false;

  bool get _esCajita => widget.bolsillo.cuentaId != null;
  bool get _faltaCuenta => !_esCajita && widget.cuentas.isNotEmpty && _cuentaSeleccionadaId == null;

  @override
  void dispose() {
    _montoCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    final monto = double.tryParse(_montoCtrl.text) ?? 0;
    if (monto <= 0 || _guardando || _faltaCuenta) return;
    if (widget.esRetiro && monto > widget.bolsillo.montoActual + 0.005) return;
    setState(() => _guardando = true);
    try {
      await LocalRepository.instance.createAporte(widget.bolsillo.id, {
        'monto': widget.esRetiro ? -monto : monto,
        'fecha': DateTime.now().toIso8601String().split('T')[0],
        'descripcion': widget.esRetiro ? 'Retiro manual' : 'Aporte manual',
        'cuenta_id': _esCajita || _cuentaSeleccionadaId == _sinCuenta ? null : _cuentaSeleccionadaId,
      });
      if (mounted) Navigator.pop(context);
      widget.onGuardado();
    } catch (e) {
      if (mounted) {
        setState(() => _guardando = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final monto = double.tryParse(_montoCtrl.text) ?? 0;
    final excedeDisponible = widget.esRetiro && monto > widget.bolsillo.montoActual + 0.005;
    final montoValido = monto > 0 && !excedeDisponible;
    final titulo = widget.esRetiro
        ? 'Retirar de ${widget.bolsillo.nombre}'
        : 'Aportar a ${widget.bolsillo.nombre}';

    return GHoja(
      titulo: titulo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.esRetiro) ...[
            Text(
              'Disponible en bolsillo: ${formatCOP(widget.bolsillo.montoActual)}',
              style: TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: AppTheme.espacioMd),
          ],
          GCampo(
            etiqueta: widget.esRetiro ? 'Monto a retirar' : 'Monto del aporte',
            obligatorio: true,
            child: TextField(
              controller: _montoCtrl,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              style: AppTheme.monoStyle(fontSize: 20, fontWeight: FontWeight.w700),
              decoration: GEntrada.importe(
                hint: widget.esRetiro ? widget.bolsillo.montoActual.toStringAsFixed(0) : '100000',
              ).copyWith(
                errorText: excedeDisponible
                    ? 'Supera el saldo disponible (${formatCOP(widget.bolsillo.montoActual)})'
                    : null,
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
          if (_esCajita) ...[
            const SizedBox(height: AppTheme.espacioLg),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.accentSoft,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.primaryTexto),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.nombreCuentaVinculada != null
                          ? 'Cajita vinculada a ${widget.nombreCuentaVinculada}. El dinero sigue en tu cuenta; solo se actualiza el apartado.'
                          : 'Cajita vinculada a tu cuenta. El dinero sigue en tu cuenta; solo se actualiza el apartado.',
                      style: TextStyle(fontSize: 13, color: AppTheme.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (widget.cuentas.isNotEmpty) ...[
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: widget.esRetiro ? '¿A qué cuenta vuelve?' : '¿De qué cuenta sale?',
              child: DropdownButtonFormField<int?>(
                initialValue: _cuentaSeleccionadaId,
                hint: Text('Elige una cuenta', style: TextStyle(color: AppTheme.textMuted)),
                isExpanded: true,
                decoration: GEntrada.texto(),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: [
                  for (final c in widget.cuentas)
                    DropdownMenuItem<int?>(
                      value: c['id'] as int,
                      child: Text(
                        '${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  const DropdownMenuItem<int?>(
                    value: _sinCuenta,
                    child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis),
                  ),
                ],
                onChanged: (v) => setState(() => _cuentaSeleccionadaId = v),
              ),
            ),
          ],
          const SizedBox(height: AppTheme.espacioLg),
          GAcciones(
            textoSecundario: 'Cancelar',
            onSecundario: () => Navigator.pop(context),
            textoPrincipal: widget.esRetiro ? 'Retirar' : 'Abonar',
            onPrincipal: montoValido && !_faltaCuenta && !_guardando ? _guardar : null,
            cargando: _guardando,
          ),
        ],
      ),
    );
  }
}

class _HojaHistorialAportes extends StatefulWidget {
  final BolsilloAhorro bolsillo;
  final VoidCallback onCambio;

  const _HojaHistorialAportes({
    required this.bolsillo,
    required this.onCambio,
  });

  @override
  State<_HojaHistorialAportes> createState() => _HojaHistorialAportesState();
}

class _HojaHistorialAportesState extends State<_HojaHistorialAportes> {
  late Future<List<Map<String, dynamic>>> _historial;

  @override
  void initState() {
    super.initState();
    _historial = AhorrosDao.instance.historialAportes(widget.bolsillo.id);
  }

  void _recargar() {
    setState(() {
      _historial = AhorrosDao.instance.historialAportes(widget.bolsillo.id);
    });
  }

  Future<void> _eliminar(Map<String, dynamic> row) async {
    final id = (row['id'] as num).toInt();
    final monto = (row['monto'] as num?)?.toDouble() ?? 0.0;
    final esRetiro = monto < 0;
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: esRetiro ? 'Deshacer retiro' : 'Eliminar aporte',
      detalle: widget.bolsillo.cuentaId != null
          ? 'Se revertirá este movimiento de ${formatCOP(monto.abs())} en la cajita.'
          : 'Se revertirá ${formatCOP(monto.abs())} en el bolsillo y en la cuenta vinculada si existe.',
    );
    if (ok != true || !mounted) return;
    try {
      await AhorrosDao.instance.deleteAporte(id);
      if (!mounted) return;
      _recargar();
      widget.onCambio();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final esCajita = widget.bolsillo.cuentaId != null;
    return GHoja(
      titulo: 'Historial · ${widget.bolsillo.nombre}',
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _historial,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
            );
          }
          if (snap.hasError) {
            return Text('Error al cargar historial: ${snap.error}', style: TextStyle(color: AppTheme.negColor));
          }
          final rows = snap.data ?? const [];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                esCajita
                    ? 'Cajita vinculada: estos movimientos solo ajustan tu apartado dentro de la cuenta.'
                    : 'Si el movimiento movió una cuenta, al eliminarlo también se revierte en ella.',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              const SizedBox(height: AppTheme.espacioMd),
              if (rows.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'Sin aportes ni retiros todavía.',
                    style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                  ),
                )
              else
                GLista(
                  filas: [
                    for (final r in rows)
                      Builder(builder: (_) {
                        final monto = (r['monto'] as num?)?.toDouble() ?? 0.0;
                        final esRetiro = monto < 0;
                        final desc = '${r['descripcion'] ?? ''}'.trim();
                        final titulo = desc.isNotEmpty ? desc : (esRetiro ? 'Retiro' : 'Aporte');
                        final fecha = formatFecha(r['fecha'] as String?);
                        return GFila(
                          leading: GIcono(
                            esRetiro ? Icons.remove_circle_outline_rounded : Icons.add_circle_outline_rounded,
                            tono: esRetiro ? GTono.salida : GTono.entrada,
                          ),
                          titulo: titulo,
                          meta: fecha,
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              GCifra(
                                '${esRetiro ? '−' : '+'}${formatCOP(monto.abs())}',
                                color: esRetiro ? AppTheme.negColor : AppTheme.posColor,
                                tamano: 14,
                                peso: FontWeight.w700,
                              ),
                              IconButton(
                                tooltip: 'Eliminar movimiento',
                                icon: Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.textMuted),
                                onPressed: () => _eliminar(r),
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
            ],
          );
        },
      ),
    );
  }
}

// ─── Héroe: total ahorrado frente a las metas ───────────────────────────────

class _BannerAhorros extends StatelessWidget {
  final double total;
  final double meta;

  const _BannerAhorros({required this.total, required this.meta});

  @override
  Widget build(BuildContext context) {
    final pct = meta > 0 ? (total / meta).clamp(0.0, 1.0) : 0.0;
    return GHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GEtiqueta('Total ahorrado'),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatCOP(total),
              style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 34, fontWeight: FontWeight.w700),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            meta > 0 ? '${(pct * 100).round()}% de tus metas (${formatCOP(meta)})' : 'Crea tu primera meta',
            style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
          ),
          if (meta > 0) ...[
            const SizedBox(height: 14),
            GBarra(valor: pct, color: AppTheme.posColor, semantica: 'Avance del total de metas'),
          ],
        ],
      ),
    );
  }
}

// ─── Reparto del ahorro por meta (donut, como `donutBlock()` del tablero) ──────

class _ReparteAhorro extends StatelessWidget {
  final List<BolsilloAhorro> bolsillos;
  const _ReparteAhorro({required this.bolsillos});

  @override
  Widget build(BuildContext context) {
    final items = [for (final b in bolsillos) if (b.montoActual > 0) b];
    final total = items.fold<double>(0, (s, b) => s + b.montoActual);
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GEtiqueta('Reparto del ahorro'),
          const SizedBox(height: AppTheme.espacioMd),
          GDonut(
            centro: formatCOP(total),
            etiquetaCentro: 'ahorrado',
            items: [
              for (var i = 0; i < items.length; i++)
                (items[i].nombre, items[i].montoActual, AppTheme.chart(i + 1)),
            ],
          ),
        ],
      ),
    );
  }
}

// ─── Tarjeta por meta ───────────────────────────────────────────────────────

class _BolsilloCard extends StatelessWidget {
  final BolsilloAhorro bolsillo;
  final String? nombreCuenta;
  final VoidCallback onAporte;
  final VoidCallback onRetiro;
  final VoidCallback onHistorial;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final ValueChanged<double> onAjustar;

  const _BolsilloCard({
    required this.bolsillo,
    this.nombreCuenta,
    required this.onAporte,
    required this.onRetiro,
    required this.onHistorial,
    required this.onEdit,
    required this.onDelete,
    required this.onAjustar,
  });

  @override
  Widget build(BuildContext context) {
    final b = bolsillo;
    final ratio = b.metaMonto > 0 ? b.montoActual / b.metaMonto : 0.0;
    final pct = (ratio * 100).round();
    final cumplida = b.montoActual >= b.metaMonto;
    final faltan = b.metaMonto - b.montoActual;
    final fecha = cumplida ? null : DateTime.tryParse(b.fechaMeta ?? '');
    final necesaria = fecha == null
        ? 0.0
        : PlanMeta.cuotaNecesaria(faltan: faltan, fechaMeta: fecha, frecuencia: b.frecuenciaCuota, hoy: DateTime.now());
    // Solo se propone el cambio si la cuota guardada se aleja más de un 10 %.
    final desajuste = necesaria > 0 && b.cuotaMonto > 0 && (b.cuotaMonto - necesaria).abs() > necesaria * 0.1;

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      b.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                    ),
                    if (b.cuentaId != null) ...[
                      const SizedBox(height: 6),
                      GPildora(
                        nombreCuenta != null ? 'Cajita · $nombreCuenta' : 'Cajita vinculada',
                        tono: GTono.tarjeta,
                        icono: Icons.account_balance_wallet_outlined,
                      ),
                    ],
                  ],
                ),
              ),
              Text('$pct%', style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              PopupMenuButton<String>(
                tooltip: 'Opciones',
                icon: Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
                color: AppTheme.bgCard,
                onSelected: (v) {
                  if (v == 'edit') onEdit();
                  if (v == 'delete') onDelete();
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'edit', child: Text('Editar')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: AppTheme.negColor))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          GBarra(valor: ratio, color: cumplida ? AppTheme.posColor : AppTheme.primary, semantica: 'Avance de ${b.nombre}'),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${formatCOP(b.montoActual)} de ${formatCOP(b.metaMonto)}',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                    ),
                    Text(
                      cumplida ? 'Meta cumplida' : 'Faltan ${formatCOP(faltan)}',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                          color: cumplida ? AppTheme.posColor : AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: onAporte,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textPrimary,
                  minimumSize: const Size(44, 44),
                  side: BorderSide(color: AppTheme.borderStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                ),
                child: const Text('Aportar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              OutlinedButton(
                onPressed: b.montoActual > 0 ? onRetiro : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.textPrimary,
                  minimumSize: const Size(44, 44),
                  side: BorderSide(color: AppTheme.borderStrong),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                ),
                child: const Text('Retirar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
              TextButton.icon(
                onPressed: onHistorial,
                style: TextButton.styleFrom(
                  foregroundColor: AppTheme.textSecondary,
                  minimumSize: const Size(44, 44),
                ),
                icon: const Icon(Icons.history_rounded, size: 18),
                label: const Text('Historial', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ),
            ],
          ),
          if (necesaria > 0) ...[
            const SizedBox(height: 10),
            Container(height: 1, color: AppTheme.borderSoft),
            const SizedBox(height: 10),
            Text(
              fecha!.isAfter(DateTime.now())
                  ? 'Para llegar el ${formatFecha(b.fechaMeta)}: ${formatCOP(necesaria)} ${PlanMeta.cada(b.frecuenciaCuota)}'
                  : 'La fecha (${formatFecha(b.fechaMeta)}) ya pasó. Edita la meta para poner otra.',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
            ),
            if (desajuste && fecha.isAfter(DateTime.now())) ...[
              const SizedBox(height: 2),
              Text(
                b.cuotaMonto > necesaria
                    ? 'Tienes puesta una cuota de ${formatCOP(b.cuotaMonto)}, más de lo que hace falta.'
                    : 'Con tu cuota de ${formatCOP(b.cuotaMonto)} no llegas a tiempo.',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(44, 44)),
                  onPressed: () => onAjustar(necesaria),
                  child: Text('Ajustar cuota a ${formatCOP(necesaria)}'),
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }
}

class _FormAhorro extends StatefulWidget {
  final BolsilloAhorro? existente;
  final VoidCallback onSave;
  const _FormAhorro({this.existente, required this.onSave});

  @override
  State<_FormAhorro> createState() => _FormAhorroState();
}

class _FormAhorroState extends State<_FormAhorro> {
  final _form         = GlobalKey<FormState>();
  final _nombreCtrl   = TextEditingController();
  final _metaCtrl     = TextEditingController();
  final _cuotaCtrl    = TextEditingController();
  final _mesesCtrl    = TextEditingController();
  String _frecuencia  = 'Mensual';
  String _modo        = 'cuota'; // 'cuota' | 'meses'
  int?   _cuentaId;
  List<Map<String, dynamic>> _cuentas = const [];
  bool   _cuentasCargadas = false;
  bool   _saving      = false;

  // Calculo dinamico
  double get _metaVal => double.tryParse(_metaCtrl.text) ?? 0;

  /// Lo ya ahorrado no hay que volver a reunirlo.
  double get _faltan => (_metaVal - (widget.existente?.montoActual ?? 0)).clamp(0, double.infinity).toDouble();
  double get _cuotaVal => double.tryParse(_cuotaCtrl.text) ?? 0;
  int    get _mesesVal => int.tryParse(_mesesCtrl.text) ?? 0;

  double get _cuotaPorMeses =>
      PlanMeta.redondear(_faltan / (_mesesVal * PlanMeta.periodosPorMes(_frecuencia)));

  String get _calculoLabel {
    if (_faltan <= 0) return '';
    if (_modo == 'cuota' && _cuotaVal > 0) {
      final meses = PlanMeta.meses(faltan: _faltan, cuota: _cuotaVal, frecuencia: _frecuencia);
      final fin = DateTime(DateTime.now().year, DateTime.now().month + meses);
      const m = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
      return 'Con ${_fmtMoney(_cuotaVal)} ${PlanMeta.cada(_frecuencia)} llegarías en ${m[fin.month-1]} ${fin.year} ($meses ${meses == 1 ? 'mes' : 'meses'})';
    }
    if (_modo == 'meses' && _mesesVal > 0) {
      return 'Necesitas ${_fmtMoney(_cuotaPorMeses)} ${PlanMeta.cada(_frecuencia)} para lograrlo en $_mesesVal ${_mesesVal == 1 ? 'mes' : 'meses'}';
    }
    return '';
  }

  @override
  void initState() {
    super.initState();
    final s = widget.existente;
    if (s != null) {
      _nombreCtrl.text = s.nombre;
      _metaCtrl.text   = s.metaMonto.toStringAsFixed(0);
      if (s.cuotaMonto > 0) _cuotaCtrl.text = s.cuotaMonto.toStringAsFixed(0);
      if (s.mesesMeta != null) _mesesCtrl.text = s.mesesMeta.toString();
      _frecuencia = s.frecuenciaCuota;
      _cuentaId   = s.cuentaId;
    }
    _cargarCuentas();
  }

  Future<void> _cargarCuentas() async {
    final cuentas = await CuentasDao.cuentasConSaldo();
    if (!mounted) return;
    setState(() {
      _cuentas = cuentas;
      _cuentasCargadas = true;
    });
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _metaCtrl.dispose();
    _cuotaCtrl.dispose();
    _mesesCtrl.dispose();
    super.dispose();
  }

  /// Mismo día dentro de [meses]; el último del mes si ese día no existe.
  String _fechaMeta(int meses) {
    final hoy = DateTime.now();
    return diaDelMes(hoy.year, hoy.month + meses, hoy.day).toIso8601String().split('T')[0];
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      double cuotaFinal = 0;
      int?   mesesFinal;
      if (_modo == 'cuota' && _cuotaVal > 0) {
        cuotaFinal = _cuotaVal;
        mesesFinal = PlanMeta.meses(faltan: _faltan, cuota: _cuotaVal, frecuencia: _frecuencia);
      } else if (_modo == 'meses' && _mesesVal > 0) {
        cuotaFinal = _cuotaPorMeses;
        mesesFinal = _mesesVal;
      }

      final data = {
        'nombre':           _nombreCtrl.text.trim(),
        'meta_monto':       _metaVal,
        'fecha_meta':       mesesFinal != null
            ? _fechaMeta(mesesFinal)
            : widget.existente?.fechaMeta,
        'cuota_monto':      cuotaFinal,
        'frecuencia_cuota': _frecuencia,
        'meses_meta':       mesesFinal,
        'color':            widget.existente?.color ?? '#3B82F6',
        'cuenta_id':        _cuentaId,
      };

      if (widget.existente != null) {
        await LocalRepository.instance.updateAhorro(widget.existente!.id, data);
      } else {
        await LocalRepository.instance.createAhorro(data);
      }
      if (mounted) { Navigator.pop(context); widget.onSave(); }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos),
      );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existente != null;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(child: Container(width: 36, height: 4, decoration: BoxDecoration(color: AppTheme.borderLight, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 16),
              Text(isEdit ? 'Editar meta de ahorro' : 'Nueva meta de ahorro',
                  style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 20),

              TextFormField(
                controller: _nombreCtrl,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: const InputDecoration(labelText: 'Nombre de la meta', hintText: 'Ej: Vacaciones, MacBook'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 12),

              TextFormField(
                controller: _metaCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: const InputDecoration(labelText: 'Meta (\$)', hintText: '5000000'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),

              // Vinculación opcional a cuenta (Cajita virtual)
              if (_cuentasCargadas) ...[
                DropdownButtonFormField<int?>(
                  key: ValueKey('cajita-cuenta-${_cuentas.length}-$_cuentaId'),
                  initialValue: _cuentaId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Vinculada a cuenta (Cajita virtual)',
                  ),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Ninguna (ahorro aparte)', overflow: TextOverflow.ellipsis),
                    ),
                    for (final c in _cuentas)
                      DropdownMenuItem<int?>(
                        value: (c['id'] as num).toInt(),
                        child: Text(
                          '${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    if (_cuentaId != null && !_cuentas.any((c) => (c['id'] as num).toInt() == _cuentaId))
                      DropdownMenuItem<int?>(
                        value: _cuentaId,
                        child: Text('Cuenta vinculada (#$_cuentaId)', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _cuentaId = v),
                ),
                const SizedBox(height: 6),
                Text(
                  'El dinero sigue dentro de tu cuenta; se separa como apartado sin descontarlo dos veces.',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
                const SizedBox(height: 16),
              ],

              // Frecuencia
              DropdownButtonFormField<String>(
                initialValue: _frecuencia,
                decoration: const InputDecoration(labelText: 'Frecuencia de ahorro'),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: ['Mensual', 'Quincenal', 'Semanal'].map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                onChanged: (v) => setState(() => _frecuencia = v!),
              ),
              const SizedBox(height: 16),

              // Tabs Por cuota / Por meses
              Container(
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Row(
                  children: [
                    _TabOption(label: 'Por cuota', selected: _modo == 'cuota', onTap: () => setState(() { _modo = 'cuota'; _mesesCtrl.clear(); })),
                    _TabOption(label: 'Por meses', selected: _modo == 'meses', onTap: () => setState(() { _modo = 'meses'; _cuotaCtrl.clear(); })),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (_modo == 'cuota')
                TextFormField(
                  controller: _cuotaCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(color: AppTheme.textPrimary),
                  decoration: InputDecoration(labelText: 'Cuota ${_frecuencia.toLowerCase()} (\$)', hintText: '200000'),
                  onChanged: (_) => setState(() {}),
                )
              else
                TextFormField(
                  controller: _mesesCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(color: AppTheme.textPrimary),
                  decoration: const InputDecoration(labelText: 'Numero de meses', hintText: '12'),
                  onChanged: (_) => setState(() {}),
                ),

              // Calculo dinamico
              if (_calculoLabel.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.posSoft,
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.lightbulb_rounded, size: 16, color: AppTheme.posColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(_calculoLabel,
                            style: TextStyle(color: AppTheme.posColor, fontSize: 13, fontWeight: FontWeight.w600)),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: AppTheme.onPrimary),
                  child: _saving
                      ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary))
                      : Text(isEdit ? 'Guardar cambios' : 'Crear meta'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Tab option ───────────────────────────────────────────────────────────────
class _TabOption extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _TabOption({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          margin: const EdgeInsets.all(4),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: selected ? AppTheme.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: selected ? AppTheme.onPrimary : AppTheme.textSecondary,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

String _fmtMoney(double v) {
  final n = v.abs();
  if (n >= 1000000) return '\$${(n / 1000000).toStringAsFixed(1)}M';
  if (n >= 1000) {
    final str = n.toStringAsFixed(0);
    final result = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if ((str.length - i) % 3 == 0 && i != 0) result.write('.');
      result.write(str[i]);
    }
    return '\$$result';
  }
  return '\$${n.toStringAsFixed(0)}';
}
