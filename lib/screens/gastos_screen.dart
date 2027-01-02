import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/resaltar_al_llegar.dart';
import '../widgets/diseno_g.dart';
import '../widgets/modal_g.dart';
import '../widgets/dialogo_g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/database_service.dart';
import '../core/local_repository.dart';
import '../providers/gastos_provider.dart';

import '../providers/presupuesto_provider.dart';
import '../models/gasto_fijo.dart';
import '../core/balance_mes.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/dao/reglas_comercio_dao.dart';
import 'cuentas/elegir_cuenta.dart';

/// Gastos · sistema G (tablero Open Design): total del mes con reparto
/// fijos/variables, pendientes por pagar e historial.
class GastosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  /// Mes 'yyyy-MM' que se muestra; null = el actual.
  final String? mes;

  /// Gasto al que hay que ir al abrir (se llega tocándolo en Movimientos).
  final int? resaltarId;

  const GastosScreen({super.key, this.abrirFormulario = false, this.mes, this.resaltarId});
  @override
  ConsumerState<GastosScreen> createState() => _GastosScreenState();
}

/// ¿El gasto ya se pagó en el mes actual? (misma regla que la fila).
bool _pagadoEsteMes(GastoFijo g) {
  final ultimo = g.fechaUltimoPago;
  final mesActualStr = DateTime.now().toString().substring(0, 7);
  return ultimo != null && ultimo.startsWith(mesActualStr);
}

/// ¿Está pagado visto desde [mes]? Un fijo solo guarda su último pago: si es
/// posterior, ese mes ya quedó atrás.
bool _pagadoEn(GastoFijo g, String mes) => (g.fechaUltimoPago ?? '').compareTo(mes) >= 0;

String _metaPendienteGasto(GastoFijo g) {
  if (!g.esEstimado) return 'Día ${g.diaPago} · ${formatCOP(g.monto)}';
  final rango = (g.montoMin != null && g.montoMax != null)
      ? ' (${formatCOP(g.montoMin!)}–${formatCOP(g.montoMax!)})'
      : '';
  return 'Día ${g.diaPago} · ~${formatCOP(g.monto)}$rango · Estimado';
}

class _GastosScreenState extends ConsumerState<GastosScreen> {
  late final String _mes = widget.mes ?? mesActual();

  /// En un mes pasado solo se consulta y corrige: pagar o crear sería en el actual.
  late final bool _esMesActual = _mes == mesActual();

  @override
  Widget build(BuildContext context) {
    final gastosAsync = ref.watch(gastosProvider(_mes));
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: gastosAsync.when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (gastosList) {
              final total = gastosList.fold<double>(0, (s, g) => s + g.monto);
              final fijos = gastosList.where((g) => g.esFijo == 1).fold<double>(0, (s, g) => s + g.monto);
              final variables = total - fijos;
              final conTarjeta = gastosList.where((g) => g.conTarjeta).fold<double>(0, (s, g) => s + g.monto);
              final pendientes = [
                if (_esMesActual) ...gastosList.where((g) => g.esFijo == 1 && !_pagadoEn(g, _mes)),
              ];
              final ordenados = [...gastosList]..sort((a, b) => b.mesReferencia.compareTo(a.mesReferencia));

              return ListView(
                // Para llegar al gasto pedido, su fila tiene que estar construida.
                scrollCacheExtent: widget.resaltarId == null ? null : const ScrollCacheExtent.pixels(5000),
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Gastos',
                    tooltipVolver: 'Volver',
                    onVolver: () => Navigator.maybePop(context),
                    accion: GIconoBoton(
                      icono: Icons.refresh_rounded,
                      tooltip: 'Actualizar',
                      onTap: () => ref.refrescarDatos(),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // ── Total del mes ──────────────────────────────────
                  GHero(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        GEtiqueta('Gastos de ${formatMes(_mes)}'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '−${formatCOP(total)}',
                            style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (total > 0) ...[
                          const SizedBox(height: 14),
                          GReparto(partes: [
                            (fijos, AppTheme.primary),
                            (variables, AppTheme.segGastos),
                          ]),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _Clave(color: AppTheme.primary, texto: 'Fijos ${formatCOP(fijos)}'),
                              const SizedBox(width: 16),
                              _Clave(color: AppTheme.segGastos, texto: 'Variables ${formatCOP(variables)}'),
                            ],
                          ),
                          if (conTarjeta > 0) ...[
                            const SizedBox(height: 8),
                            Text('Incluye ${formatCOP(conTarjeta)} comprados con tarjeta, que salen de tu cuenta al pagarla.',
                                style: TextStyle(fontSize: 13, color: AppTheme.heroMuted)),
                          ],
                        ],
                      ],
                    ),
                  ),
                  if (_esMesActual) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                        ),
                        icon: const Icon(Icons.add_rounded, size: 20),
                        label: const Text('Nuevo gasto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        onPressed: () => _showForm(context, ref),
                      ),
                    ),
                  ],

                  // ── Pendientes de pago ─────────────────────────────
                  if (pendientes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    GSeccion(titulo: 'Por pagar este mes'),
                    const SizedBox(height: 8),
                    GLista(filas: [
                      for (final g in pendientes)
                        ResaltarAlLlegar(
                          activo: g.id == widget.resaltarId,
                          child: GFila(
                            leading: GIcono(getCategoryIcon(g.categoriaIcono ?? 'shopping_cart'), tono: GTono.alerta),
                            titulo: g.nombre,
                            meta: _metaPendienteGasto(g),
                            trailing: TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                                foregroundColor: AppTheme.posColor,
                              ),
                              onPressed: () async {
                                if (await pagarGastoEligiendoCuenta(context, g) && context.mounted) ref.refrescarDatos();
                              },
                              child: const Text('Marcar pagado', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                            ),
                            onTap: () => _showForm(context, ref, gasto: g),
                          ),
                        ),
                    ]),
                  ],

                  // ── Historial ──────────────────────────────────────
                  const SizedBox(height: 20),
                  GSeccion(titulo: 'Historial de gastos'),
                  const SizedBox(height: 8),
                  if (gastosList.isEmpty)
                    GTarjeta(
                      child: Text(
                        'Sin gastos registrados en ${formatMes(_mes)}.',
                        style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    GLista(filas: [
                      for (final g in ordenados)
                        ResaltarAlLlegar(
                          // Si está por pagar, se va a su fila de arriba.
                          activo: g.id == widget.resaltarId && !pendientes.contains(g),
                          child: _FilaGasto(
                            gasto: g,
                            pagado: _pagadoEn(g, _mes),
                            sePuedePagar: _esMesActual,
                            onEdit: () => _showForm(context, ref, gasto: g),
                            onDelete: () => _confirmDelete(context, ref, g),
                          ),
                        ),
                    ]),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  void _showForm(BuildContext context, WidgetRef ref, {GastoFijo? gasto}) {
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder:            (_) => FormGasto(
        gastoExistente: gasto,
        onSave: (monto) {
          ref.refrescarDatos();
        },
      ),
    );
  }

  Future<void> _confirmDelete(BuildContext context, WidgetRef ref, GastoFijo gasto) async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar gasto',
      detalle: '¿Seguro que deseas eliminar "${gasto.nombre}"?',
    );
    if (ok != true) return;
    await LocalRepository.instance.deleteGastoFijo(gasto.id);
    if (context.mounted) ref.refrescarDatos();
  }
}

/// Clave de color del reparto (punto + texto).
class _Clave extends StatelessWidget {
  final Color color;
  final String texto;
  const _Clave({required this.color, required this.texto});

  @override
  Widget build(BuildContext context) {
    return Flexible(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 6),
          Flexible(
            child: Text(texto,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
          ),
        ],
      ),
    );
  }
}

/// Fila del historial: monto, marcar pagado si aplica, editar o eliminar.
class _FilaGasto extends ConsumerWidget {
  final GastoFijo gasto;
  final bool pagado;
  final bool sePuedePagar;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _FilaGasto({
    required this.gasto,
    required this.pagado,
    required this.sePuedePagar,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final esFijo = gasto.esFijo == 1;
    final mesRef = gasto.mesReferencia.isNotEmpty ? gasto.mesReferencia : DateTime.now().toString().substring(0, 7);
    final estimadoTag = gasto.esEstimado ? ' · Estimado' : '';

    return GFila(
      leading: GIcono(
        pagado ? Icons.check_circle_rounded : getCategoryIcon(gasto.categoriaIcono ?? 'shopping_cart'),
        tono: pagado ? GTono.entrada : GTono.neutral,
      ),
      titulo: gasto.nombre,
      meta: esFijo
          ? '${gasto.categoriaNombre ?? 'Fijo'} · Fijo mensual · Día ${gasto.diaPago}$estimadoTag'
          : '${gasto.categoriaNombre ?? 'Variable'} · ${formatMes(mesRef)}$estimadoTag',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GCifra('−${gasto.esEstimado ? '~' : ''}${formatCOP(gasto.monto)}', tamano: 15, peso: FontWeight.w700),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            icon: Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
            color: AppTheme.bgCard,
            onSelected: (val) async {
              if (val == 'pay') {
                try {
                  if (await pagarGastoEligiendoCuenta(context, gasto) && context.mounted) ref.refrescarDatos();
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al pagar: $e')));
                }
              }
              if (val == 'edit') onEdit();
              if (val == 'delete') onDelete();
            },
            itemBuilder: (ctx) => [
              if (!pagado && sePuedePagar)
                PopupMenuItem(value: 'pay', child: Text('Marcar pagado', style: TextStyle(color: AppTheme.posColor, fontWeight: FontWeight.bold))),
              const PopupMenuItem(value: 'edit', child: Text('Editar')),
              PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: AppTheme.negColor))),
            ],
          ),
        ],
      ),
      onTap: onEdit,
    );
  }
}

class FormGasto extends ConsumerStatefulWidget {
  final GastoFijo? gastoExistente;
  final Function(double) onSave;
  const FormGasto({super.key, this.gastoExistente, required this.onSave});

  @override
  ConsumerState<FormGasto> createState() => _FormGastoState();
}

class _FormGastoState extends ConsumerState<FormGasto> {
  final _form   = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _monto  = TextEditingController();
  final _dia    = TextEditingController();
  final _montoMin = TextEditingController();
  final _montoMax = TextEditingController();
  List<dynamic> _categorias = [];
  List<Sobre>   _sobres = [];
  int?  _categoriaId;
  int?  _sobreId;
  bool  _esFijo = true;
  bool  _montoEstimado = false;
  int?  _extraordinario; // null = automático
  bool  _saving = false;
  List<Map<String, dynamic>> _cuentas = [];
  int?  _cuentaId; // 0: ninguna; null: sin elegir todavía
  bool  _recordarRegla = false;

  @override
  void initState() {
    super.initState();
    if (widget.gastoExistente != null) {
      final g = widget.gastoExistente!;
      _nombre.text = g.nombre;
      // El campo solo admite dígitos: con «50000.0» editar añadía un cero de más.
      _monto.text  = g.monto.toStringAsFixed(0);
      _extraordinario = g.extraordinario;
      _dia.text    = g.diaPago.toString();
      _categoriaId = g.categoriaId;
      _sobreId     = g.sobreId;
      _esFijo      = g.esFijo == 1;
      _montoEstimado = g.esEstimado;
      if (g.montoMin != null) _montoMin.text = g.montoMin!.toStringAsFixed(0);
      if (g.montoMax != null) _montoMax.text = g.montoMax!.toStringAsFixed(0);
      if (g.nombre == sinIdentificar) _recordarRegla = true;
    }
    LocalRepository.instance.getCategoriasGasto().then((r) {
      setState(() {
        _categorias  = r['data'] ?? [];
        if (_categorias.isNotEmpty && _categoriaId == null) {
          _categoriaId = _categorias[0]['id'] as int;
        }
      });
    });
    if (_preguntaCuenta) _cargarCuentas();
    SobresRepository.obtenerSobresDelMes(mesActual()).then((list) {
      if (mounted) setState(() => _sobres = list);
    });
  }

  @override
  void dispose() {
    _nombre.dispose();
    _monto.dispose();
    _dia.dispose();
    _montoMin.dispose();
    _montoMax.dispose();
    super.dispose();
  }

  /// Una compra con tarjeta sale de la cuenta al pagar la tarjeta, y un gasto
  /// fijo sin pagar pregunta la cuenta al marcarlo pagado.
  bool get _preguntaCuenta {
    final g = widget.gastoExistente;
    return g == null || (!g.conTarjeta && (g.esFijo == 0 || _pagadoEsteMes(g)));
  }

  Future<void> _cargarCuentas() async {
    final cuentas = [...await CuentasDao.cuentasConSaldo()];
    final g = widget.gastoExistente;
    Map<String, dynamic>? asociada;
    if (g != null && g.fechaUltimoPago != null) {
      asociada = await CuentasDao.cuentaDeGasto(g.id, g.fechaUltimoPago!.substring(0, 7));
      // Una cuenta archivada sigue siendo la del gasto: debe poder verse aquí.
      if (asociada != null && !cuentas.any((c) => c['id'] == asociada!['id'])) cuentas.add(asociada);
    }
    if (!mounted) return;
    setState(() {
      _cuentas = cuentas;
      _cuentaId = asociada?['id'] as int? ?? (g == null ? null : 0);
    });
  }

  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: widget.gastoExistente != null ? 'Editar gasto' : 'Nuevo gasto',
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_categorias.isNotEmpty)
              GCampo(
                etiqueta: 'Categoría',
                obligatorio: true,
                child: DropdownButtonFormField<int>(
                  initialValue: _categoriaId,
                  decoration: GEntrada.texto(),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: _categorias.map<DropdownMenuItem<int>>((c) => DropdownMenuItem(
                    value: c['id'] as int, child: Text(c['nombre'] as String),
                  )).toList(),
                  onChanged: (v) => setState(() => _categoriaId = v),
                ),
              ),
            if (_sobres.isNotEmpty) ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: 'Sobre virtual',
                child: DropdownButtonFormField<int?>(
                  // Si el sobre guardado es de otro mes, cuenta como automático.
                  key: ValueKey(_sobres.length),
                  isExpanded: true,
                  initialValue: _sobreId == 0 || _sobres.any((s) => s.id == _sobreId) ? _sobreId : null,
                  decoration: GEntrada.texto(),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Automático, según la categoría')),
                    const DropdownMenuItem<int?>(value: 0, child: Text('Ningún sobre')),
                    ..._sobres.map((s) => DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text('${s.nombre} (Disp: ${formatCOP(s.disponible)})'),
                    )),
                  ],
                  onChanged: (v) => setState(() => _sobreId = v),
                ),
              ),
            ],
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Nombre',
              obligatorio: true,
              child: TextFormField(
                controller: _nombre,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'Ej: Arriendo o Cena'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            Row(children: [
              Expanded(
                flex: 2,
                child: GCampo(
                  etiqueta: 'Monto',
                  obligatorio: true,
                  child: TextFormField(
                    controller: _monto,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
                    decoration: GEntrada.importe(hint: '1200000'),
                    validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.espacioMd),
              Expanded(
                child: GCampo(
                  etiqueta: 'Día de pago',
                  child: TextFormField(
                    controller: _dia,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: AppTheme.textPrimary),
                    decoration: GEntrada.texto(hint: '5'),
                  ),
                ),
              ),
            ]),
            if (_cuentas.isNotEmpty) ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: '¿De qué cuenta salió?',
                obligatorio: true,
                child: DropdownButtonFormField<int>(
                  key: ValueKey('cuenta-${_cuentas.length}'),
                  initialValue: _cuentaId,
                  isExpanded: true,
                  decoration: GEntrada.texto(hint: 'Elige una cuenta'),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    for (final c in _cuentas)
                      DropdownMenuItem<int>(value: c['id'] as int, child: Text('${c['nombre']}')),
                    const DropdownMenuItem<int>(value: 0, child: Text('Ninguna, no cambiar saldos')),
                  ],
                  validator: (v) => v == null ? 'Elige una cuenta o «Ninguna»' : null,
                  onChanged: (v) => setState(() => _cuentaId = v),
                ),
              ),
            ],
            const SizedBox(height: AppTheme.espacioLg),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: _montoEstimado,
                onChanged: (v) => setState(() => _montoEstimado = v),
                title: Text('Monto estimado / variable', style: AppTheme.cuerpo),
                subtitle: Text(
                  'Útil para servicios que varían cada mes; confirmarás el valor real al pagar.',
                  style: AppTheme.cuerpoSecundario,
                ),
                activeThumbColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (_montoEstimado) ...[
              const SizedBox(height: AppTheme.espacioMd),
              Row(children: [
                Expanded(
                  child: GCampo(
                    etiqueta: 'Mínimo (opcional)',
                    child: TextFormField(
                      controller: _montoMin,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 16),
                      decoration: GEntrada.importe(hint: '80000'),
                    ),
                  ),
                ),
                const SizedBox(width: AppTheme.espacioMd),
                Expanded(
                  child: GCampo(
                    etiqueta: 'Máximo (opcional)',
                    child: TextFormField(
                      controller: _montoMax,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 16),
                      decoration: GEntrada.importe(hint: '140000'),
                      validator: (v) {
                        final minV = double.tryParse(_montoMin.text.trim());
                        final maxV = double.tryParse((v ?? '').trim());
                        if (minV != null && maxV != null && maxV < minV) {
                          return 'Debe ser ≥ mínimo';
                        }
                        return null;
                      },
                    ),
                  ),
                ),
              ]),
            ],
            const SizedBox(height: AppTheme.espacioMd),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: _esFijo,
                onChanged: (v) => setState(() => _esFijo = v),
                title: Text('¿Es gasto fijo mensual?', style: AppTheme.cuerpo),
                subtitle: Text(
                  'Si está activo, se repetirá cada mes. Si se apaga, solo existirá en el mes actual.',
                  style: AppTheme.cuerpoSecundario,
                ),
                activeThumbColor: AppTheme.colorGastos,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            if (!_esFijo) ...[
              const SizedBox(height: AppTheme.espacioMd),
              GCampo(
                etiqueta: 'Gasto extraordinario',
                child: DropdownButtonFormField<int?>(
                  initialValue: _extraordinario,
                  isExpanded: true,
                  decoration: GEntrada.texto(),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: const [
                    DropdownMenuItem<int?>(value: null, child: Text('Automático, según el monto')),
                    DropdownMenuItem<int?>(value: 1, child: Text('Sí, mostrarlo aparte')),
                    DropdownMenuItem<int?>(value: 0, child: Text('No, es habitual')),
                  ],
                  onChanged: (v) => setState(() => _extraordinario = v),
                ),
              ),
            ],
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                dense: true,
                visualDensity: VisualDensity.compact,
                value: _recordarRegla,
                onChanged: (v) => setState(() => _recordarRegla = v),
                title: Text('Recordar esta categoría para futuros avisos', style: AppTheme.cuerpoSecundario),
                activeThumbColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: AppTheme.espacioSm),
            GAcciones(
              textoSecundario: 'Cancelar',
              onSecundario: () => Navigator.of(context).maybePop(),
              textoPrincipal: 'Guardar gasto',
              onPrincipal: _save,
              cargando: _saving,
            ),
            if (widget.gastoExistente?.esFijo == 0) ...[
              const SizedBox(height: AppTheme.espacioSm),
              TextButton(
                onPressed: _saving ? null : _convertirEnPagoTarjeta,
                child: const Text('Era el pago de una tarjeta'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Un pago de tarjeta guardado como gasto cuenta doble: se cambia por el pago.
  Future<void> _convertirEnPagoTarjeta() async {
    final gasto = widget.gastoExistente!;
    final tarjetas = await DatabaseService.instance
        .query('SELECT id, banco, nombre_tarjeta FROM tarjetas_credito WHERE activa = 1 ORDER BY banco');
    if (!mounted) return;
    final tarjetaId = await showModalBottomSheet<int>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => GHoja(
        titulo: '¿Qué tarjeta pagaste?',
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                tarjetas.isEmpty
                    ? 'No tienes tarjetas de crédito registradas.'
                    : 'Se quitará el gasto de ${formatCOP(gasto.monto)} y se marcarán pagadas las cuotas. El saldo de tu cuenta no cambia.',
                style: AppTheme.cuerpoSecundario,
              ),
              for (final t in tarjetas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.credit_card_rounded),
                  title: Text('${t['nombre_tarjeta']}', style: AppTheme.cuerpo),
                  onTap: () => Navigator.pop(ctx, t['id'] as int),
                ),
            ],
          ),
        ),
      ),
    );
    if (tarjetaId == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final res = await LocalRepository.instance
          .registrarPagoTarjeta(tarjetaId: tarjetaId, monto: gasto.monto, reemplazaGastoId: gasto.id);
      if (!mounted) return;
      if (res['ok'] != true) throw '${res['error']}';
      Navigator.pop(context);
      widget.onSave(gasto.monto);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e'), backgroundColor: AppTheme.colorGastos));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final montoMin = _montoEstimado && _montoMin.text.trim().isNotEmpty
          ? double.tryParse(_montoMin.text.trim())
          : null;
      final montoMax = _montoEstimado && _montoMax.text.trim().isNotEmpty
          ? double.tryParse(_montoMax.text.trim())
          : null;
      final data = {
        'categoria_id': _categoriaId,
        'sobre_id':     _sobreId,
        'nombre':       _nombre.text.trim(),
        'monto':        double.parse(_monto.text),
        'dia_pago':     _dia.text.isEmpty ? null : int.parse(_dia.text),
        'es_fijo':      _esFijo ? 1 : 0,
        'extraordinario': _esFijo ? null : _extraordinario,
        'monto_estimado': _montoEstimado ? 1 : 0,
        'monto_min':    montoMin,
        'monto_max':    montoMax,
        if (widget.gastoExistente == null) 'mes_referencia': mesActual(),
        // Sin cuentas cargadas no se toca la asociación existente.
        if (_cuentas.isNotEmpty) 'cuenta_id': _cuentaId == 0 ? null : _cuentaId,
      };

      if (widget.gastoExistente != null) {
        await LocalRepository.instance.updateGastoFijo(widget.gastoExistente!.id, data);
      } else {
        await LocalRepository.instance.createGastoFijo(data);

      }
      final nombreTrim = _nombre.text.trim();
      if (_recordarRegla &&
          nombreTrim.isNotEmpty &&
          ReglasComercioDao.normalizarPatron(nombreTrim) !=
              ReglasComercioDao.normalizarPatron(sinIdentificar)) {
        await ReglasComercioDao.instance.upsertRegla(
          patron: nombreTrim,
          tipo: 'gasto',
          categoriaId: _categoriaId,
          cuentaId: (_cuentas.isNotEmpty && _cuentaId != null && _cuentaId != 0)
              ? _cuentaId
              : null,
          esFijo: _esFijo ? 1 : 0,
        );
      }
      if (mounted) { Navigator.pop(context); widget.onSave(double.parse(_monto.text)); }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
