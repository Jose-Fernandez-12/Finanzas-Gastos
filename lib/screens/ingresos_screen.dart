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
import '../core/local_repository.dart';
import '../core/balance_mes.dart';
import '../core/database_service.dart';
import '../core/flujo_caja.dart' show margenNomina, soloDia;
import '../core/nomina_prevista.dart';
import '../core/reglas_mes.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/dao/reglas_comercio_dao.dart';
import '../providers/flujo_caja_provider.dart' show IngresosEsperadosDao;
import '../providers/ingresos_provider.dart';

import '../models/ingreso.dart';
import 'flujo_caja_screen.dart' show mostrarEditarNomina;

/// Ingresos · sistema G (tablero Open Design): total del mes con reparto
/// fijos/variables, alta y lista del historial.
class IngresosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  /// Mes 'yyyy-MM' que se muestra; null = el actual.
  final String? mes;

  /// Ingreso al que hay que ir al abrir (se llega tocándolo en Movimientos).
  final int? resaltarId;

  const IngresosScreen({super.key, this.abrirFormulario = false, this.mes, this.resaltarId});
  @override
  ConsumerState<IngresosScreen> createState() => _IngresosScreenState();
}

class _IngresosScreenState extends ConsumerState<IngresosScreen> {
  late final String _mes = widget.mes ?? mesActual();

  /// En un mes pasado solo se consulta y corrige: crear sería en el actual.
  late final bool _esMesActual = _mes == mesActual();

  @override
  Widget build(BuildContext context) {
    final ingresosAsync = ref.watch(ingresosProvider(_mes));
    final porLlegar = ref.watch(nominaPorLlegarProvider(_mes)).value ?? const <PagoPrevisto>[];
    final totalPorLlegar = porLlegar.fold<double>(0, (s, p) => s + p.monto);
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: ingresosAsync.when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (ingresosList) {
              final total = ingresosList.fold<double>(0, (s, i) => s + i.monto);
              final fijos = ingresosList.where((i) => i.esFijo == 1).fold<double>(0, (s, i) => s + i.monto);
              final variables = total - fijos;

              return ListView(
                // Para llegar al ingreso pedido, su fila tiene que estar construida.
                scrollCacheExtent: widget.resaltarId == null ? null : const ScrollCacheExtent.pixels(5000),
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Ingresos',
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
                        GEtiqueta('Ingresos de ${formatMes(_mes)}'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '+${formatCOP(total + totalPorLlegar)}',
                            style: AppTheme.monoStyle(color: AppTheme.posColor, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (totalPorLlegar > 0) ...[
                          const SizedBox(height: 14),
                          GReparto(partes: [
                            (total, AppTheme.posColor),
                            (totalPorLlegar, AppTheme.posColor.withAlpha(70)),
                          ]),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _Clave(color: AppTheme.posColor, texto: 'Recibido ${formatCOP(total)}'),
                              const SizedBox(width: 16),
                              _Clave(color: AppTheme.posColor.withAlpha(70), texto: 'Por llegar ${formatCOP(totalPorLlegar)}'),
                            ],
                          ),
                        ] else if (total > 0) ...[
                          const SizedBox(height: 14),
                          GReparto(partes: [
                            (fijos, AppTheme.primary),
                            (variables, AppTheme.posColor),
                          ]),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              _Clave(color: AppTheme.primary, texto: 'Fijos ${formatCOP(fijos)}'),
                              const SizedBox(width: 16),
                              _Clave(color: AppTheme.posColor, texto: 'Variables ${formatCOP(variables)}'),
                            ],
                          ),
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
                        label: const Text('Nuevo ingreso', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                        onPressed: () => _showForm(context, ref),
                      ),
                    ),
                  ],

                  // ── Nómina esperada: se reemplaza sola por el pago real ──
                  if (porLlegar.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    GSeccion(titulo: 'Por llegar'),
                    const SizedBox(height: 8),
                    GLista(filas: [
                      for (final p in porLlegar)
                        GFila(
                          leading: const GIcono(Icons.schedule_rounded, tono: GTono.neutral),
                          titulo: 'Nómina',
                          meta: 'Esperada el ${formatDiaMes(p.fecha)}',
                          trailing: GCifra('+${formatCOP(p.monto)}',
                              color: AppTheme.textSecondary, tamano: 15, peso: FontWeight.w700),
                          chevron: true,
                          onTap: () => _abrirEsperado(p),
                        ),
                    ]),
                  ],

                  // ── Historial ──────────────────────────────────────
                  if (ingresosList.isNotEmpty || porLlegar.isEmpty) ...[
                    const SizedBox(height: 20),
                    GSeccion(titulo: 'Historial reciente'),
                    const SizedBox(height: 8),
                    if (ingresosList.isEmpty)
                      EstadoVacio(
                        icono: Icons.trending_up_rounded,
                        mensaje: 'Sin ingresos registrados este mes. Registra tu salario u otros ingresos.',
                        accionLabel: 'Registrar ingreso',
                        onAccion: () => _showForm(context, ref),
                      )
                    else
                      GLista(filas: [
                        for (final i in ([...ingresosList]..sort((a, b) => b.fecha.compareTo(a.fecha))))
                          ResaltarAlLlegar(
                            activo: i.id == widget.resaltarId,
                            child: _FilaIngreso(
                              ingreso: i,
                              esExtraordinario: esIngresoExtraordinario(
                                marca: i.extraordinario,
                                esFijo: i.esFijo == 1,
                                monto: i.monto,
                                totalMes: total,
                                cantidadMes: ingresosList.length,
                              ),
                              onTap: () => _showForm(context, ref, ingreso: i),
                            ),
                          ),
                      ]),
                  ],
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// Si el pago ya pudo llegar se registra el valor real; si aún falta, se ajusta
  /// la nómina (registrarlo antes no lo cruzaría con su fecha y contaría doble).
  Future<void> _abrirEsperado(PagoPrevisto p) async {
    final hoy = soloDia(DateTime.now());
    if (!p.fecha.isAfter(DateTime(hoy.year, hoy.month, hoy.day + margenNomina))) {
      _showForm(context, ref, esperado: p);
      return;
    }
    final actual = await IngresosEsperadosDao.lista();
    if (!mounted) return;
    if (await mostrarEditarNomina(context, actual: actual) && mounted) ref.refrescarDatos();
  }

  void _showForm(BuildContext context, WidgetRef ref, {Ingreso? ingreso, PagoPrevisto? esperado}) {
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder:            (_) => FormIngreso(
        ingreso: ingreso,
        esperado: esperado,
        onSave: (monto) {
          ref.refrescarDatos();
        }
      ),
    );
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

/// Fila del historial de ingresos: icono de la categoría, descripción y monto.
class _FilaIngreso extends StatelessWidget {
  final Ingreso ingreso;
  final bool esExtraordinario;
  final VoidCallback onTap;
  const _FilaIngreso({required this.ingreso, required this.esExtraordinario, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fijo = ingreso.esFijo == 1 ? ' · Fijo mensual' : '';
    final extra = esExtraordinario ? ' · Extraordinario' : '';
    return GFila(
      leading: GIcono(
        getCategoryIcon(ingreso.categoriaIcono ?? 'trending_up'),
        tono: esExtraordinario ? GTono.alerta : GTono.entrada,
      ),
      titulo: ingreso.descripcion ?? '',
      meta: '${ingreso.categoriaNombre ?? 'General'}$fijo$extra · ${formatFecha(ingreso.fecha)}',
      trailing: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          GCifra('+${formatCOP(ingreso.monto)}', color: AppTheme.posColor, tamano: 15, peso: FontWeight.w700),
          if (esExtraordinario) ...[
            const SizedBox(height: 2),
            Text(
              'Extraordinario',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.warnColor),
            ),
          ],
        ],
      ),
      chevron: true,
      onTap: onTap,
    );
  }
}

class FormIngreso extends ConsumerStatefulWidget {
  final Ingreso? ingreso;

  /// Quincena esperada que se va a registrar: rellena el formulario.
  final PagoPrevisto? esperado;
  final Function(double) onSave;
  const FormIngreso({super.key, this.ingreso, this.esperado, required this.onSave});

  @override
  ConsumerState<FormIngreso> createState() => _FormIngresoState();
}

class _FormIngresoState extends ConsumerState<FormIngreso> {
  final _form        = GlobalKey<FormState>();
  final _desc        = TextEditingController();
  final _monto       = TextEditingController();
  final _fecha       = TextEditingController(text: DateTime.now().toIso8601String().split('T')[0]);
  List<dynamic> _categorias = [];
  int?          _categoriaId;
  List<Map<String, dynamic>> _cuentas = [];
  int?          _cuentaId; // null: no suma al saldo de ninguna cuenta
  bool          _esFijo  = true;
  int?          _extraordinario; // null = automático, 0 = no, 1 = sí
  bool          _recordarRegla = false;
  bool          _saving  = false;

  @override
  void initState() {
    super.initState();
    if (widget.ingreso?.descripcion == sinIdentificar) _recordarRegla = true;
    _loadCategorias();
  }

  @override
  void dispose() {
    _desc.dispose();
    _monto.dispose();
    _fecha.dispose();
    super.dispose();
  }

  Future<void> _loadCategorias() async {
    final r = await LocalRepository.instance.getCategoriasIngreso();
    final cuentas = [...await CuentasDao.cuentasConSaldo()];
    // Con nómina configurada un ingreso nuevo no nace «fijo»: la repetiría cada mes.
    final hayNomina = widget.ingreso == null && (await IngresosEsperadosDao.lista()).isNotEmpty;
    int? origen = widget.ingreso?.id;
    if (widget.esperado != null) {
      // La nómina suele entrar siempre a la misma cuenta.
      final ultimo = await DatabaseService.instance
          .query('SELECT id FROM ingresos WHERE categoria_id = 1 ORDER BY fecha DESC, id DESC LIMIT 1');
      origen = ultimo.firstOrNull?['id'] as int?;
    }
    final asociada = origen == null ? null : await CuentasDao.cuentaDeIngreso(origen);
    // Una cuenta archivada sigue siendo la del ingreso: debe poder verse aquí.
    if (asociada != null && !cuentas.any((c) => c['id'] == asociada['id'])) cuentas.add(asociada);
    if (!mounted) return;
    setState(() {
      _categorias = r['data'] ?? [];
      _cuentas = cuentas;
      _cuentaId = asociada?['id'] as int?;
      if (hayNomina) _esFijo = false;
    });
    if (widget.ingreso != null) {
      final i = widget.ingreso!;
      _categoriaId = i.categoriaId;
      _desc.text = i.descripcion ?? '';
      // Sin «.0»: el campo solo admite dígitos y al editar «50000.0» quedaba en 500000.
      _monto.text = i.monto == i.monto.roundToDouble() ? i.monto.toStringAsFixed(0) : i.monto.toString();
      _fecha.text = i.fecha;
      _esFijo = i.esFijo == 1;
      _extraordinario = i.extraordinario;
    } else {
      if (_categorias.isNotEmpty) _categoriaId = _categorias[0]['id'] as int;
      if (widget.esperado case final e?) {
        _categoriaId = 1; // Salario
        _desc.text = 'Nómina';
        _monto.text = e.monto.toStringAsFixed(0);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: widget.ingreso != null ? 'Editar ingreso' : 'Nuevo ingreso',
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
                    value: c['id'] as int,
                    child: Text(c['nombre'] as String),
                  )).toList(),
                  onChanged: (v) => setState(() => _categoriaId = v),
                ),
              ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Descripción',
              obligatorio: true,
              child: TextFormField(
                controller: _desc,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'Ej: Salario julio'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Monto',
              obligatorio: true,
              child: TextFormField(
                controller: _monto,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
                decoration: GEntrada.importe(hint: '3500000'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            if (_cuentas.isNotEmpty) ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: '¿A qué cuenta entró?',
                child: DropdownButtonFormField<int?>(
                  initialValue: _cuentaId,
                  isExpanded: true,
                  decoration: GEntrada.texto(),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Sin asociar')),
                    for (final c in _cuentas)
                      DropdownMenuItem(
                        value: c['id'] as int,
                        child: Text('${c['nombre']}', overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _cuentaId = v),
                ),
              ),
              const SizedBox(height: AppTheme.espacioXs + 2),
              Text(
                _cuentaId == null
                    ? 'No cambia el saldo de ninguna cuenta.'
                    : _esFijo
                        ? 'Se suma una sola vez al saldo; los próximos meses no se suman solos.'
                        : 'El monto se suma al saldo de la cuenta.',
                style: AppTheme.cuerpoSecundario,
              ),
            ],
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Fecha',
              child: TextFormField(
                controller: _fecha,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'AAAA-MM-DD'),
              ),
            ),
            const SizedBox(height: AppTheme.espacioSm),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                value: _esFijo,
                onChanged: (v) => setState(() => _esFijo = v),
                title: Text('Ingreso fijo mensual', style: AppTheme.cuerpo),
                activeThumbColor: AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: AppTheme.espacioMd),
            GCampo(
              etiqueta: 'Ingreso extraordinario',
              child: DropdownButtonFormField<int?>(
                initialValue: _extraordinario,
                isExpanded: true,
                decoration: GEntrada.texto(),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: const [
                  DropdownMenuItem<int?>(value: null, child: Text('Automático, según el monto')),
                  DropdownMenuItem<int?>(value: 0, child: Text('No, es habitual')),
                  DropdownMenuItem<int?>(value: 1, child: Text('Sí, es extraordinario')),
                ],
                onChanged: (v) => setState(() => _extraordinario = v),
              ),
            ),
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
              textoPrincipal: 'Guardar ingreso',
              onPrincipal: _save,
              cargando: _saving,
            ),
            if (widget.ingreso != null) ...[
              const SizedBox(height: AppTheme.espacioSm),
              OutlinedButton(
                onPressed: _saving ? null : _confirmDelete,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: AppTheme.negColor,
                  side: BorderSide.none,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusBtn)),
                ),
                child: const Text('Eliminar ingreso', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
            ],
          ],
        ),
      ),
    );
  }

  void _confirmDelete() async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar ingreso',
      detalle: '¿Seguro que deseas eliminar "${_desc.text.trim()}"?',
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      await LocalRepository.instance.deleteIngreso(widget.ingreso!.id);
      if (mounted) {
        Navigator.pop(context);
        widget.onSave(0.0);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final double monto = double.tryParse(_monto.text) ?? 0.0;
      if (widget.ingreso != null && monto <= 0) {
        await LocalRepository.instance.deleteIngreso(widget.ingreso!.id);
      } else {
        final reqData = {
          'categoria_id': _categoriaId,
          'descripcion':  _desc.text.trim(),
          'monto':        monto,
          'es_fijo':      _esFijo ? 1 : 0,
          'fecha':        _fecha.text,
          'extraordinario': _extraordinario,
          // Sin cuentas cargadas no se toca la asociación existente.
          if (_cuentas.isNotEmpty) 'cuenta_id': _cuentaId,
        };
        if (widget.ingreso == null) {
          if (monto > 0) {
            await LocalRepository.instance.createIngreso(reqData);

          }
        } else {
          await LocalRepository.instance.updateIngreso(widget.ingreso!.id, reqData);
        }
        final descTrim = _desc.text.trim();
        if (_recordarRegla &&
            monto > 0 &&
            descTrim.isNotEmpty &&
            ReglasComercioDao.normalizarPatron(descTrim) !=
                ReglasComercioDao.normalizarPatron(sinIdentificar)) {
          await ReglasComercioDao.instance.upsertRegla(
            patron: descTrim,
            tipo: 'ingreso',
            categoriaId: _categoriaId,
            cuentaId: _cuentas.isNotEmpty ? _cuentaId : null,
            esFijo: _esFijo ? 1 : 0,
          );
        }
      }
      if (mounted) { Navigator.pop(context); widget.onSave(monto); }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
