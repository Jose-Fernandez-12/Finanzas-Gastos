import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/datos_version_provider.dart';
import '../../core/theme.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/dao/cuentas_dao.dart';
import '../../core/radiografia_tarjetas.dart';
import '../../models/compra_tarjeta.dart' show avanceCuotas;
import '../../providers/tarjetas_provider.dart';
import '../../providers/radiografia_tarjetas_provider.dart';

import '../../providers/presupuesto_provider.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/dialogo_g.dart';
import '../../widgets/tarjeta_visual.dart';
import '../../widgets/forma_g.dart';
import 'forms.dart';
import 'modal_anticipar_cuotas.dart';
import 'modal_adelantar_pago_tarjeta.dart';

/// Detalle de tarjeta · sistema G (tablero Open Design): tarjeta, uso del cupo,
/// acciones y compras a cuotas.
class TarjetaDetalleScreen extends ConsumerStatefulWidget {
  final dynamic tarjeta;
  final int? initialCompraId;
  const TarjetaDetalleScreen({super.key, required this.tarjeta, this.initialCompraId});

  @override
  ConsumerState<TarjetaDetalleScreen> createState() => _TarjetaDetalleScreenState();
}

class _TarjetaDetalleScreenState extends ConsumerState<TarjetaDetalleScreen> {
  late dynamic _tarjeta = widget.tarjeta;
  List<dynamic> _compras = [];
  List<Map<String, dynamic>> _pagadas = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _recargarTodo();
  }

  Future<void> _recargarTodo() async {
    setState(() => _loading = true);
    try {
      final tId = _tarjeta.id;
      final data = await LocalRepository.instance.getComprasTarjeta(tId); // Reemplazar con DAO
      final pagadas = await LocalRepository.instance.getCuotasPagadas(tId);
      if (!mounted) return;
      ref.refrescarDatos();

      final lista = await ref.read(tarjetasProvider.future);
      final index = lista.indexWhere((t) => t.id == tId);
      if (index != -1 && mounted) {
        _tarjeta = lista[index];
      }

      final activas = (data['data'] as List<dynamic>).where((c) {
        final cuotas = (c['cuotas'] as List?) ?? [];
        if (cuotas.isNotEmpty && cuotas.every((cuota) => cuota['estado'] == 'PAGADA')) {
          return false;
        }
        final saldo = (c['saldo_capital'] as num?)?.toDouble() ?? 0;
        return saldo > 1;
      }).toList();

      if (mounted) {
        setState(() { _compras = activas; _pagadas = pagadas; _loading = false; });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _deshacerPago(BuildContext context, Map<String, dynamic> q) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.undo_rounded,
          titulo: '¿Dejarla pendiente otra vez?',
          detalle: '${q['descripcion']} · ${formatCOP((q['valor_cuota'] as num).toDouble())}. '
              'Úsalo si la marcaste por error: el saldo de tus cuentas no cambia.',
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Dejar pendiente',
          onSecundario: () => Navigator.pop(ctx, false),
          onPrincipal: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (ok != true) return;
    final res = await LocalRepository.instance.deshacerPagoCuota(q['id'] as int);
    if (!context.mounted) return;
    if (res['ok'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${res['error']}')));
      return;
    }
    await _recargarTodo();
  }

  /// Paga la próxima cuota pendiente de la tarjeta (acción «Pagar cuota» del tablero).
  void _pagarProximaCuota(BuildContext context) {
    for (final c in _compras) {
      final cuotas = ((c['cuotas'] as List?) ?? const []).cast<Map>();
      final pendientes = cuotas.where((q) => q['estado'] != 'PAGADA').toList();
      if (pendientes.isEmpty) continue;
      final q = pendientes.first;
      _promptPagoCuotaConSobre(
        context,
        ref,
        _tarjeta.id as int,
        c['id'] as int,
        q['id'] as int,
        (q['valor_cuota'] as num).toDouble(),
        _recargarTodo,
      );
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('No hay cuotas pendientes en esta tarjeta')),
    );
  }

  /// «Anticipar cuotas» a nivel tarjeta: usa la primera compra activa.
  void _abrirAnticipar(BuildContext context, Color color) {
    if (_compras.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No hay compras a cuotas para anticipar')),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ModalAnticiparCuotas(
        compra: _compras.first as Map<String, dynamic>,
        tarjetaId: _tarjeta.id as int,
        nombreTarjeta: _tarjeta.nombreTarjeta as String,
        tarjetaColor: color,
        onCompletado: _recargarTodo,
      ),
    );
  }

  void _abrirModalAdelantarPago(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ModalAdelantarPagoTarjeta(
        tarjeta: _tarjeta,
        onCompletado: _recargarTodo,
      ),
    );
  }

  void _abrirEditarTarjeta(BuildContext context) {
    final t = _tarjeta;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormTarjeta(
        tarjeta: t.toMap(),
        onSave: () {
          _recargarTodo();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = _tarjeta;
    final tMap = t.toMap();
    final color = getTarjetaColor(tMap);
    final cupoTotal = (t.cupoTotal as num).toDouble();
    final cupoDispo = (t.cupoDisponible as num).toDouble();
    final deuda = cupoTotal - cupoDispo;
    final usoPct = cupoTotal > 0 ? (deuda / cupoTotal * 100).clamp(0.0, 100.0) : 0.0;
    final cupoAvances = ((t.cupoAvancesDisponible as num?)?.toDouble() ?? 0.0).clamp(0.0, cupoDispo);
    final radiografiaAsync = ref.watch(radiografiaTarjetaProvider(t.id as int));

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : ListView(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
              children: [
                GCabeceraSecundaria(
                  titulo: t.nombreTarjeta.isNotEmpty ? t.nombreTarjeta : t.banco,
                  tooltipVolver: 'Volver a Finanzas',
                  onVolver: () => Navigator.maybePop(context),
                  accion: GIconoBoton(
                    icono: Icons.edit_rounded,
                    tooltip: 'Editar tarjeta',
                    onTap: () => _abrirEditarTarjeta(context),
                  ),
                ),
                const SizedBox(height: 4),

                // ── Tarjeta ───────────────────────────────────────
                TarjetaVisual(
                  color: color,
                  nombre: t.nombreTarjeta,
                  etiqueta: 'Crédito',
                  icono: Icons.credit_card_rounded,
                  cifraEtiqueta: 'Disponible',
                  cifra: formatCOP(cupoDispo),
                  pie: 'Corte día ${t.fechaCorte}',
                  pieDerecha: 'Pago día ${t.fechaPago}',
                ),
                const SizedBox(height: 16),

                // ── Uso del cupo ──────────────────────────────────
                GTarjeta(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Expanded(child: GEtiqueta('Uso del cupo')),
                          Text('${usoPct.round()}%', style: AppTheme.monoStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 10),
                      GBarra(
                        valor: usoPct / 100,
                        color: usoPct > 50 ? AppTheme.warnColor : AppTheme.primary,
                        semantica: 'Uso del cupo',
                      ),
                      const SizedBox(height: 8),
                      _Kv(etiqueta: 'Cupo total', valor: formatCOP(cupoTotal)),
                      _Kv(etiqueta: 'Deuda', valor: formatCOP(deuda)),
                      _Kv(etiqueta: 'Disponible', valor: formatCOP(cupoDispo)),
                      _Kv(etiqueta: 'Avances disponibles', valor: formatCOP(cupoAvances)),
                    ],
                  ),
                ),
                radiografiaAsync.when(
                  skipLoadingOnReload: true,
                  loading: () => const SizedBox.shrink(),
                  error: (_, _) => const SizedBox.shrink(),
                  data: (radio) => radio == null
                      ? const SizedBox.shrink()
                      : Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: _RadiografiaAnualCard(radio: radio),
                        ),
                ),
                const SizedBox(height: 12),

                // ── Acciones a nivel tarjeta (tablero: rejilla 2×2) ─────────
                Row(
                  children: [
                    Expanded(
                      child: _Accion(
                        icono: Icons.check_rounded,
                        texto: 'Pagar cuota',
                        principal: true,
                        onTap: () => _pagarProximaCuota(context),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Accion(
                        icono: Icons.bolt_rounded,
                        texto: 'Adelantar pago',
                        onTap: () => _abrirModalAdelantarPago(context),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _Accion(
                        icono: Icons.event_rounded,
                        texto: 'Anticipar cuotas',
                        onTap: () => _abrirAnticipar(context, color),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _Accion(
                        icono: Icons.shopping_bag_outlined,
                        texto: 'Nueva compra',
                        onTap: () => _showFormCompra(context),
                      ),
                    ),
                  ],
                ),

                // ── Compras a cuotas ──────────────────────────────
                const SizedBox(height: 20),
                GSeccion(titulo: 'Compras a cuotas', padding: const EdgeInsets.fromLTRB(4, 0, 4, 8)),
                if (_compras.isEmpty)
                  GTarjeta(
                    child: Text(
                      'Sin compras registradas. Registra una con «Nueva compra» para ver su tabla de cuotas.',
                      style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                    ),
                  )
                else
                  ..._compras.map((c) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _CompraCard(
                          compra: c,
                          tarjetaId: t.id,
                          nombreTarjeta: t.nombreTarjeta.isNotEmpty ? t.nombreTarjeta : t.banco,
                          tarjetaColor: color,
                          initialExpand: widget.initialCompraId != null && c['id'] == widget.initialCompraId,
                          onPagoCuota: _recargarTodo,
                          onEdit: (compraToEdit) => _showFormCompra(context, compra: compraToEdit),
                          onTapCuota: (cuota) {},
                        ),
                      )),
                if (_pagadas.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  GSeccion(titulo: 'Pagadas hace poco', padding: const EdgeInsets.fromLTRB(4, 0, 4, 8)),
                  GLista(filas: [
                    for (final q in _pagadas)
                      GFila(
                        leading: const GIcono(Icons.check_rounded, tono: GTono.entrada),
                        titulo: '${q['descripcion']}',
                        meta: '${formatCOP((q['valor_cuota'] as num).toDouble())} · cuota ${q['numero_cuota']} de ${q['num_cuotas']} · ${q['fecha_pago_real']}',
                        trailing: TextButton(
                          style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                          onPressed: () => _deshacerPago(context, q),
                          child: const Text('Deshacer'),
                        ),
                      ),
                  ]),
                  const SizedBox(height: 12),
                ],
                // Tablero: fechas de corte y pago al pie de la sección.
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                  child: Text(
                    'Fecha de corte: día ${t.fechaCorte} · Fecha de pago: día ${t.fechaPago}',
                    style: AppTheme.cuerpoSecundario,
                  ),
                ),
              ],
            ),
    );
  }

  void _showFormCompra(BuildContext context, {Map<String, dynamic>? compra}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormCompra(
        tarjetaId: _tarjeta.id,
        compra: compra,
        tasaDefecto: _tarjeta.tasaInteresMensual ?? 0,
        onSave: _recargarTodo,
      ),
    );
  }
}

/// Línea clave-valor de la tarjeta de uso del cupo.
class _Kv extends StatelessWidget {
  final String etiqueta;
  final String valor;

  const _Kv({required this.etiqueta, required this.valor});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(etiqueta, style: TextStyle(fontSize: 15, color: AppTheme.textSecondary))),
          Text(valor, style: AppTheme.monoStyle(fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Radiografía anualizada de costo de la tarjeta (manejo, intereses y avances).
class _RadiografiaAnualCard extends StatelessWidget {
  final RadiografiaTarjeta radio;
  const _RadiografiaAnualCard({required this.radio});

  @override
  Widget build(BuildContext context) {
    final avisos = radio.advertencias;
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const Expanded(child: GEtiqueta('Radiografía de costo anual')),
              GCifra(
                formatCOP(radio.costoAnualEstimado),
                color: radio.costoAnualEstimado > 0 ? AppTheme.negColor : AppTheme.posColor,
                tamano: 15,
                peso: FontWeight.w700,
              ),
            ],
          ),
          const SizedBox(height: 4),
          _Kv(etiqueta: 'Cuota de manejo (×12)', valor: formatCOP(radio.cuotaManejoAnual)),
          _Kv(etiqueta: 'Intereses pagados', valor: formatCOP(radio.interesPagado)),
          _Kv(etiqueta: 'Intereses pendientes', valor: formatCOP(radio.interesPendiente)),
          _Kv(
            etiqueta: 'Avances registrados (${radio.numAvances})',
            valor: formatCOP(radio.montoAvances),
          ),
          if (avisos.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final aviso in avisos)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.warnColor.withAlpha(24),
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.warnColor),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          aviso,
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppTheme.textPrimary),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// Botón de acción en cuadrícula: icono arriba, texto abajo.
class _Accion extends StatelessWidget {
  final IconData icono;
  final String texto;
  final VoidCallback onTap;
  final bool principal;

  const _Accion({required this.icono, required this.texto, required this.onTap, this.principal = false});

  @override
  Widget build(BuildContext context) {
    final fg = principal ? AppTheme.onPrimary : AppTheme.textPrimary;
    // Forma del sistema (override `act` del tablero). El primario usa la clave
    // `act-primary` (sin override): su relleno es el acento y no lo sustituye la
    // superficie translúcida de `act` en Vidrio (`.act.primary` del tablero).
    return FormaCaja(
      clave: principal ? 'act-primary' : 'act',
      fondo: principal ? AppTheme.primary : AppTheme.bgCard,
      radio: AppTheme.radiusMd,
      bordeAncho: 1,
      bordeColor: principal ? AppTheme.primary : AppTheme.borderLight,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 76),
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icono, size: 22, color: fg),
              const SizedBox(height: 6),
              Text(texto, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: fg)),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompraCard extends ConsumerStatefulWidget {
  final Map<String, dynamic> compra;
  final int tarjetaId;
  final String nombreTarjeta;
  final Color tarjetaColor;
  final VoidCallback onPagoCuota;
  final Function(Map<String, dynamic>) onEdit;
  final Function(Map<String, dynamic>) onTapCuota;
  final bool initialExpand;

  const _CompraCard({
    required this.compra,
    required this.tarjetaId,
    required this.nombreTarjeta,
    required this.tarjetaColor,
    required this.onPagoCuota,
    required this.onEdit,
    required this.onTapCuota,
    this.initialExpand = false,
  });

  @override
  ConsumerState<_CompraCard> createState() => _CompraCardState();
}

class _CompraCardState extends ConsumerState<_CompraCard> {
  late bool _expandida;

  @override
  void initState() {
    super.initState();
    _expandida = widget.initialExpand;
  }

  void _abrirModalAnticipar(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ModalAnticiparCuotas(
        compra: widget.compra,
        tarjetaId: widget.tarjetaId,
        nombreTarjeta: widget.nombreTarjeta,
        tarjetaColor: widget.tarjetaColor,
        onCompletado: widget.onPagoCuota,
      ),
    );
  }

  Future<void> _eliminar(BuildContext context) async {
    final c = widget.compra;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.delete_outline_rounded,
          titulo: '¿Eliminar esta compra?',
          detalle: '${c['descripcion']} · ${formatCOP((c['monto_total'] as num).toDouble())}. '
              'Se borra con sus cuotas y el cupo vuelve a quedar disponible.',
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Eliminar',
          onSecundario: () => Navigator.pop(ctx, false),
          onPrincipal: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (ok != true) return;
    final res = await LocalRepository.instance.eliminarCompra(c['id'] as int);
    if (!context.mounted) return;
    if (res['ok'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${res['error']}')));
      return;
    }
    widget.onPagoCuota();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.compra;
    final cuotas = (c['cuotas'] as List<dynamic>?) ?? [];
    final cuotaAct = (c['cuota_actual'] as int?) ?? 1;
    final numCuotas = (c['num_cuotas'] as int?) ?? 1;
    final tasa = (c['tasa_interes_mensual'] as num?)?.toDouble() ?? 0;
    final saldo = (c['saldo_capital'] as num?)?.toDouble() ?? 0;

    final cuotasPendientes = cuotas.where((q) => (q['estado'] as String?)?.toUpperCase() == 'PENDIENTE').toList();
    final todasPagadas = cuotas.isNotEmpty && cuotasPendientes.isEmpty;
    final avance = avanceCuotas(cuotaAct, numCuotas);

    return GTarjeta(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          InkWell(
            onTap: () => setState(() => _expandida = !_expandida),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    c['descripcion'] as String? ?? '',
                                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 16),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (todasPagadas) ...[
                                  const SizedBox(width: 8),
                                  GPildora('Pagada', tono: GTono.entrada, icono: Icons.check_circle_rounded),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              todasPagadas
                                  ? 'Completada · $numCuotas cuotas pagadas'
                                  : 'Cuota $cuotaAct de $numCuotas · tasa ${tasa.toStringAsFixed(1)}% mensual',
                              style: TextStyle(color: AppTheme.textMuted, fontSize: 13),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          GCifra(formatCOP((c['monto_total'] as num).toDouble()), tamano: 15, peso: FontWeight.w700),
                          const SizedBox(height: 2),
                          Text(
                            todasPagadas ? 'Saldada' : 'Saldo ${formatCOP(saldo)}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: todasPagadas ? AppTheme.posColor : AppTheme.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      IconButton(
                        tooltip: 'Editar compra',
                        icon: Icon(Icons.edit_rounded, color: AppTheme.primaryTexto, size: 20),
                        onPressed: () => widget.onEdit(c),
                      ),
                      AnimatedRotation(
                        turns: _expandida ? 0.5 : 0.0,
                        duration: const Duration(milliseconds: 200),
                        child: Icon(Icons.expand_more_rounded, color: AppTheme.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: GBarra(
                      valor: todasPagadas ? 1.0 : avance,
                      color: todasPagadas ? AppTheme.posColor : widget.tarjetaColor,
                      semantica: 'Cuotas pagadas',
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 250),
            firstChild: const SizedBox.shrink(),
            secondChild: Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 1, color: AppTheme.borderSoft),
                  const SizedBox(height: 12),

                  // Banner de acción: Anticipar cuotas
                  if (!todasPagadas && cuotasPendientes.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.posSoft,
                        borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.flash_on_rounded, color: AppTheme.posColor, size: 20),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Anticipar cuotas',
                                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 14)),
                                Text('${cuotasPendientes.length} cuotas pendientes · ahorra intereses',
                                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppTheme.primary,
                              foregroundColor: AppTheme.onPrimary,
                              minimumSize: const Size(44, 44),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                            ),
                            onPressed: () => _abrirModalAnticipar(context),
                            child: const Text('Anticipar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],

                  Row(
                    children: [
                      Expanded(child: GEtiqueta('Tabla de amortización')),
                      if (!todasPagadas && cuotasPendientes.length > 1)
                        TextButton(
                          onPressed: () => _abrirModalAnticipar(context),
                          child: Text('Adelantar varias',
                              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primaryTexto)),
                        ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...cuotas.map((cuota) {
                    final montoCuota = (cuota['valor_cuota'] as num?)?.toDouble() ?? 0.0;
                    return CuotaRow(
                      cuota: cuota,
                      onTapCuota: () => widget.onTapCuota(cuota),
                      onPagar: cuota['estado'] == 'PENDIENTE' ? () async {
                        await _promptPagoCuotaConSobre(
                          context,
                          ref,
                          widget.tarjetaId,
                          c['id'] as int,
                          cuota['id'] as int,
                          montoCuota,
                          widget.onPagoCuota,
                        );
                      } : null,
                    );
                  }),
                  if (cuotasPendientes.length == cuotas.length)
                    TextButton.icon(
                      style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: AppTheme.negColor),
                      onPressed: () => _eliminar(context),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20),
                      label: const Text('Eliminar compra'),
                    ),
                ],
              ),
            ),
            crossFadeState: _expandida ? CrossFadeState.showSecond : CrossFadeState.showFirst,
          ),
        ],
      ),
    );
  }
}

Future<void> _promptPagoCuotaConSobre(
  BuildContext context,
  WidgetRef ref,
  int tarjetaId,
  int compraId,
  int cuotaId,
  double montoCuota,
  VoidCallback onPagoCuota,
) async {
  final mes = mesActual();
  final sobres = await SobresRepository.obtenerSobresDelMes(mes);
  final cuentas = await CuentasDao.cuentasConSaldo();
  int? sobreSeleccionadoId;
  int? cuentaSeleccionadaId;

  if (sobres.isNotEmpty) {
    for (var s in sobres) {
      if (s.nombre.toLowerCase().contains('deuda') || s.nombre.toLowerCase().contains('tarjeta')) {
        sobreSeleccionadoId = s.id;
        break;
      }
    }
  }

  if (!context.mounted) return;

  if (sobres.isEmpty && cuentas.isEmpty) {
    await LocalRepository.instance.pagarCuota(tarjetaId, compraId, cuotaId);
    onPagoCuota();
    return;
  }

  await showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDialogState) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.payment_rounded,
          titulo: 'Confirmar pago de cuota',
          detalle: 'Monto a pagar: ${formatCOP(montoCuota)}',
          contenido: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (cuentas.isNotEmpty) ...[
                Text('¿De qué cuenta sale? (opcional):', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: cuentaSeleccionadaId,
                  isExpanded: true,
                  dropdownColor: AppTheme.surfaceColor,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis)),
                    ...cuentas.map((c) => DropdownMenuItem<int?>(
                      value: c['id'] as int,
                      child: Text('${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})', overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (v) => setDialogState(() => cuentaSeleccionadaId = v),
                ),
              ],
              if (sobres.isNotEmpty) ...[
                if (cuentas.isNotEmpty) const SizedBox(height: 14),
                Text('Descontar este pago de un sobre:', style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                DropdownButtonFormField<int?>(
                  initialValue: sobreSeleccionadoId,
                  isExpanded: true,
                  dropdownColor: AppTheme.surfaceColor,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('No descontar de ningún sobre', overflow: TextOverflow.ellipsis)),
                    ...sobres.map((s) => DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text('${s.nombre} (Disp: ${formatCOP(s.disponible)})', overflow: TextOverflow.ellipsis),
                    )),
                  ],
                  onChanged: (v) => setDialogState(() => sobreSeleccionadoId = v),
                ),
              ],
            ],
          ),
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Pagar',
          onSecundario: () => Navigator.pop(ctx),
          onPrincipal: () async {
            Navigator.pop(ctx);
            await LocalRepository.instance.pagarCuota(
              tarjetaId,
              compraId,
              cuotaId,
              cuentaId: cuentaSeleccionadaId,
            );
            if (sobreSeleccionadoId != null) {
              await SobresRepository.registrarGastoDirecto(
                sobreSeleccionadoId!,
                montoCuota,
                'Pago Cuota Tarjeta',
              );
            }
            ref.refrescarDatos();
            onPagoCuota();
          },
        ),
      ),
    ),
  );
}
