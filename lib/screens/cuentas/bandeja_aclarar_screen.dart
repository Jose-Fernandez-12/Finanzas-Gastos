import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/balance_mes.dart';
import '../../core/conciliacion_service.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/theme.dart';
import '../../providers/datos_version_provider.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/estados.dart';
import '../../widgets/modal_g.dart';

/// Bandeja "Por aclarar" · sistema G: agrupa gastos/ingresos `"Sin identificar"`
/// y ajustes sin clasificar para etiquetar, dividir (Split exacto), marcar como
/// 4×1000 (GMF) o absorber micro-ajustes menores a $500 sin alterar saldos.
class BandejaAclararScreen extends ConsumerStatefulWidget {
  const BandejaAclararScreen({super.key});

  @override
  ConsumerState<BandejaAclararScreen> createState() => _BandejaAclararScreenState();
}

class _BandejaAclararScreenState extends ConsumerState<BandejaAclararScreen> {
  List<ItemPorAclarar> _items = const [];
  List<Map<String, dynamic>> _categoriasGasto = const [];
  List<Map<String, dynamic>> _categoriasIngreso = const [];
  bool _cargando = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final results = await Future.wait([
        ConciliacionService.instance.obtenerPendientes(),
        LocalRepository.instance.getCategoriasGasto(),
        LocalRepository.instance.getCategoriasIngreso(),
      ]);
      if (!mounted) return;
      setState(() {
        _items = results[0] as List<ItemPorAclarar>;
        _categoriasGasto = List<Map<String, dynamic>>.from(
          (results[1] as Map<String, dynamic>)['data'] ?? const [],
        );
        _categoriasIngreso = List<Map<String, dynamic>>.from(
          (results[2] as Map<String, dynamic>)['data'] ?? const [],
        );
        _cargando = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e;
      });
    }
  }

  void _notificar(String texto, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(texto),
        backgroundColor: error ? AppTheme.negColor : AppTheme.posColor,
      ),
    );
  }

  Future<void> _abrirEtiquetar(ItemPorAclarar item) async {
    final esIngreso = item.tipo == TipoPendienteAclarar.ingreso ||
        (item.tipo == TipoPendienteAclarar.ajuste && item.monto > 0);
    final categorias = esIngreso ? _categoriasIngreso : _categoriasGasto;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _EtiquetarSheet(item: item, categorias: categorias),
    );
    if (ok == true && mounted) {
      ref.refrescarDatos();
      await _cargar();
      _notificar('Movimiento aclarado');
    }
  }

  Future<void> _abrirSplit(ItemPorAclarar item) async {
    final categorias = item.tipo == TipoPendienteAclarar.ingreso
        ? _categoriasIngreso
        : _categoriasGasto;
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SplitSheet(item: item, categorias: categorias),
    );
    if (ok == true && mounted) {
      ref.refrescarDatos();
      await _cargar();
      _notificar('Movimiento dividido manteniendo el saldo exacto');
    }
  }

  Future<void> _marcarGmf(ItemPorAclarar item) async {
    try {
      await ConciliacionService.instance.marcarComoGmf(item);
      if (!mounted) return;
      ref.refrescarDatos();
      await _cargar();
      _notificar('Marcado como impuesto 4×1000 (GMF)');
    } catch (e) {
      _notificar('$e', error: true);
    }
  }

  Future<void> _absorber(ItemPorAclarar item) async {
    try {
      await ConciliacionService.instance.absorberMicroAjuste(item);
      if (!mounted) return;
      ref.refrescarDatos();
      await _cargar();
      _notificar('Micro-ajuste absorbido sin afectar tus gastos');
    } catch (e) {
      _notificar('$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalAbs = _items.fold<double>(0.0, (s, i) => s + i.monto.abs());
    final posiblesGmf = _items.where((i) => i.posibleGmf).length;
    final microAjustes = _items.where((i) => i.esMicroAjuste).length;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.of(context).padding.top + 4,
            16,
            32,
          ),
          children: [
            GCabeceraSecundaria(
              titulo: 'Por aclarar',
              onVolver: () => Navigator.maybePop(context),
              accion: GIconoBoton(
                icono: Icons.refresh_rounded,
                tooltip: 'Actualizar',
                onTap: _cargar,
              ),
            ),
            const SizedBox(height: 8),
            GHero(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GEtiqueta('Pendientes de conciliación'),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      formatCOP(totalAbs),
                      style: AppTheme.monoStyle(
                        color: AppTheme.heroFg,
                        fontSize: 34,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    _items.isEmpty
                        ? 'Todo cuadra al centavo'
                        : '${_items.length} ${_items.length == 1 ? 'movimiento' : 'movimientos'} por revisar',
                    style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                  ),
                  if (posiblesGmf > 0 || microAjustes > 0) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (posiblesGmf > 0)
                          GPildora(
                            '$posiblesGmf posible 4×1000',
                            tono: GTono.alerta,
                            icono: Icons.percent_rounded,
                          ),
                        if (microAjustes > 0)
                          GPildora(
                            '$microAjustes micro-ajuste',
                            tono: GTono.neutral,
                            icono: Icons.tune_rounded,
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_cargando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: EstadoCargando(),
              )
            else if (_error != null)
              EstadoError(error: _error, onReintentar: _cargar)
            else if (_items.isEmpty)
              const EstadoVacio(
                icono: Icons.check_circle_outline_rounded,
                mensaje: 'No tienes movimientos pendientes por aclarar.',
              )
            else ...[
              const GSeccion(titulo: 'Movimientos por revisar'),
              const SizedBox(height: 8),
              for (final item in _items) ...[
                _TarjetaPendiente(
                  item: item,
                  onEtiquetar: () => _abrirEtiquetar(item),
                  onDividir: item.puedeDividir ? () => _abrirSplit(item) : null,
                  onMarcarGmf: item.posibleGmf ? () => _marcarGmf(item) : null,
                  onAbsorber: item.esMicroAjuste ? () => _absorber(item) : null,
                ),
                const SizedBox(height: 12),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _TarjetaPendiente extends StatelessWidget {
  final ItemPorAclarar item;
  final VoidCallback onEtiquetar;
  final VoidCallback? onDividir;
  final VoidCallback? onMarcarGmf;
  final VoidCallback? onAbsorber;

  const _TarjetaPendiente({
    required this.item,
    required this.onEtiquetar,
    this.onDividir,
    this.onMarcarGmf,
    this.onAbsorber,
  });

  @override
  Widget build(BuildContext context) {
    final esSalida = item.esSalida;
    final tono = item.posibleGmf
        ? GTono.alerta
        : esSalida
            ? GTono.salida
            : GTono.entrada;
    final signo = esSalida ? '−' : '+';
    final cuenta = item.cuentaNombre ?? 'Sin cuenta';
    final fecha = formatFecha(item.fecha);

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GIcono(
                esSalida ? Icons.arrow_outward_rounded : Icons.south_west_rounded,
                tono: tono,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.descripcion,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      '$cuenta · $fecha',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GCifra(
                '$signo${formatCOP(item.monto.abs())}',
                color: esSalida ? AppTheme.textPrimary : AppTheme.posColor,
                tamano: 16,
                peso: FontWeight.w700,
              ),
            ],
          ),
          if (item.posibleGmf || item.esMicroAjuste || item.tipo == TipoPendienteAclarar.ajuste) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (item.posibleGmf)
                  const GPildora(
                    'Posible 4×1000',
                    tono: GTono.alerta,
                    icono: Icons.percent_rounded,
                  ),
                if (item.esMicroAjuste)
                  const GPildora(
                    'Micro-ajuste < \$500',
                    tono: GTono.neutral,
                    icono: Icons.tune_rounded,
                  ),
                if (item.tipo == TipoPendienteAclarar.ajuste)
                  const GPildora(
                    'Ajuste',
                    tono: GTono.alerta,
                    icono: Icons.sync_alt_rounded,
                  ),
              ],
            ),
          ],
          if (item.posibleGmf && item.salidasRecientes > 0) ...[
            const SizedBox(height: 8),
            Text(
              'Coincide con 0,4 % de salidas recientes (${formatCOP(item.salidasRecientes)}).',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.onPrimary,
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: onEtiquetar,
                icon: const Icon(Icons.label_outline_rounded, size: 16),
                label: const Text('Etiquetar y categorizar'),
              ),
              if (onDividir != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    side: BorderSide(color: AppTheme.borderStrong),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onDividir,
                  icon: const Icon(Icons.call_split_rounded, size: 16),
                  label: const Text('Dividir (Split)'),
                ),
              if (onMarcarGmf != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.warnColor,
                    side: BorderSide(color: AppTheme.warnColor),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onMarcarGmf,
                  icon: const Icon(Icons.percent_rounded, size: 16),
                  label: const Text('Marcar 4×1000 (GMF)'),
                ),
              if (onAbsorber != null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textSecondary,
                    side: BorderSide(color: AppTheme.borderStrong),
                    visualDensity: VisualDensity.compact,
                  ),
                  onPressed: onAbsorber,
                  icon: const Icon(Icons.compress_rounded, size: 16),
                  label: const Text('Absorber centavos'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EtiquetarSheet extends StatefulWidget {
  final ItemPorAclarar item;
  final List<Map<String, dynamic>> categorias;

  const _EtiquetarSheet({required this.item, required this.categorias});

  @override
  State<_EtiquetarSheet> createState() => _EtiquetarSheetState();
}

class _EtiquetarSheetState extends State<_EtiquetarSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _nombreCtrl;
  int? _categoriaId;
  bool _guardarRegla = true;
  bool _guardando = false;

  @override
  void initState() {
    super.initState();
    final descInicial = widget.item.descripcion == sinIdentificar ||
            widget.item.descripcion == 'Ajuste sin identificar'
        ? ''
        : widget.item.descripcion;
    _nombreCtrl = TextEditingController(text: descInicial);
    if (widget.categorias.isNotEmpty) {
      final actual = widget.item.categoriaId;
      final valida = actual != null && widget.categorias.any((c) => c['id'] == actual);
      _categoriaId = valida
          ? actual
          : (widget.categorias.first['id'] as num).toInt();
    }
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_form.currentState!.validate() || _categoriaId == null) return;
    setState(() => _guardando = true);
    try {
      await ConciliacionService.instance.renombrarYCategorizar(
        item: widget.item,
        nuevoNombre: _nombreCtrl.text.trim(),
        categoriaId: _categoriaId!,
        guardarRegla: _guardarRegla,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$e'), backgroundColor: AppTheme.negColor),
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final esSalida = widget.item.esSalida;
    return GHoja(
      titulo: 'Etiquetar movimiento',
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${esSalida ? '−' : '+'}${formatCOP(widget.item.monto.abs())} · ${widget.item.cuentaNombre ?? 'Sin cuenta'} · ${formatFecha(widget.item.fecha)}',
              style: AppTheme.cuerpoSecundario,
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Nombre o comercio',
              obligatorio: true,
              child: TextFormField(
                controller: _nombreCtrl,
                autofocus: true,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'Ej: Éxito, Netflix, Juan Pérez'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Ingresa un nombre' : null,
              ),
            ),
            if (widget.categorias.isNotEmpty) ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: 'Categoría',
                obligatorio: true,
                child: DropdownButtonFormField<int>(
                  initialValue: _categoriaId,
                  dropdownColor: AppTheme.bgCard,
                  decoration: GEntrada.texto(),
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    for (final c in widget.categorias)
                      DropdownMenuItem<int>(
                        value: (c['id'] as num).toInt(),
                        child: Text('${c['nombre']}'),
                      ),
                  ],
                  onChanged: (v) => setState(() => _categoriaId = v),
                ),
              ),
            ],
            const SizedBox(height: AppTheme.espacioMd),
            Material(
              type: MaterialType.transparency,
              child: SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _guardarRegla,
                onChanged: (v) => setState(() => _guardarRegla = v),
                activeThumbColor: AppTheme.primary,
                title: Text(
                  'Recordar esta categoría para futuros avisos',
                  style: AppTheme.cuerpo,
                ),
                subtitle: Text(
                  'Crea o actualiza una regla automática con este nombre.',
                  style: AppTheme.cuerpoSecundario,
                ),
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GAcciones(
              textoSecundario: 'Cancelar',
              onSecundario: () => Navigator.of(context).maybePop(false),
              textoPrincipal: 'Guardar',
              onPrincipal: _guardar,
              cargando: _guardando,
            ),
          ],
        ),
      ),
    );
  }
}

class _FilaParteCtrl {
  final TextEditingController nombre;
  final TextEditingController monto;
  int? categoriaId;

  _FilaParteCtrl({required String nombre, required String monto, this.categoriaId})
      : nombre = TextEditingController(text: nombre),
        monto = TextEditingController(text: monto);

  void dispose() {
    nombre.dispose();
    monto.dispose();
  }
}

class _SplitSheet extends StatefulWidget {
  final ItemPorAclarar item;
  final List<Map<String, dynamic>> categorias;

  const _SplitSheet({required this.item, required this.categorias});

  @override
  State<_SplitSheet> createState() => _SplitSheetState();
}

class _SplitSheetState extends State<_SplitSheet> {
  final List<_FilaParteCtrl> _filas = [];
  final List<_FilaParteCtrl> _retiradas = [];
  bool _guardarReglas = false;
  bool _guardando = false;
  String? _errorMensaje;

  int? get _categoriaDefault => widget.categorias.isEmpty
      ? widget.item.categoriaId
      : (widget.categorias.first['id'] as num).toInt();

  @override
  void initState() {
    super.initState();
    final mitad = (widget.item.monto / 2).roundToDouble();
    final resto = widget.item.monto - mitad;
    _filas.add(_FilaParteCtrl(
      nombre: '',
      monto: _formatearInput(mitad),
      categoriaId: _categoriaDefault,
    ));
    _filas.add(_FilaParteCtrl(
      nombre: '',
      monto: _formatearInput(resto),
      categoriaId: _categoriaDefault,
    ));
  }

  @override
  void dispose() {
    for (final f in _filas) {
      f.dispose();
    }
    for (final f in _retiradas) {
      f.dispose();
    }
    super.dispose();
  }

  static String _formatearInput(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  static double _parseMonto(String raw) {
    final limpio = raw.trim().replaceAll(',', '.');
    return double.tryParse(limpio) ?? 0.0;
  }

  double get _sumaActual =>
      _filas.fold<double>(0.0, (s, f) => s + _parseMonto(f.monto.text));

  double get _diferencia => widget.item.monto - _sumaActual;

  bool get _sumaExacta => _diferencia.abs() < ConciliacionService.toleranciaSplitCop;

  void _agregarParte() {
    final faltante = _diferencia > 0 ? _diferencia : 0.0;
    setState(() {
      _filas.add(_FilaParteCtrl(
        nombre: '',
        monto: faltante > 0 ? _formatearInput(faltante) : '',
        categoriaId: _categoriaDefault,
      ));
      _errorMensaje = null;
    });
  }

  void _eliminarParte(int index) {
    if (_filas.length <= 2) return;
    setState(() {
      _retiradas.add(_filas.removeAt(index));
      _errorMensaje = null;
    });
  }

  Future<void> _guardar() async {
    final partes = <ParteSplit>[];
    for (final f in _filas) {
      final nombre = f.nombre.text.trim();
      final monto = _parseMonto(f.monto.text);
      if (nombre.isEmpty) {
        setState(() => _errorMensaje = 'Escribe el concepto de cada parte.');
        return;
      }
      if (monto <= 0) {
        setState(() => _errorMensaje = 'Cada parte debe tener un monto mayor a 0.');
        return;
      }
      partes.add(ParteSplit(nombre: nombre, monto: monto, categoriaId: f.categoriaId));
    }
    if (!_sumaExacta) {
      setState(() {
        _errorMensaje = 'La suma debe coincidir exactamente con ${formatCOP(widget.item.monto)}.';
      });
      return;
    }

    setState(() {
      _guardando = true;
      _errorMensaje = null;
    });
    try {
      await ConciliacionService.instance.dividirRegistro(
        item: widget.item,
        partes: partes,
        guardarReglas: _guardarReglas,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _errorMensaje = '$e');
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final dif = _diferencia;
    return GHoja(
      titulo: 'Dividir movimiento',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GTarjeta(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const GEtiqueta('Total original'),
                      const SizedBox(height: 2),
                      GCifra(formatCOP(widget.item.monto), tamano: 18, peso: FontWeight.w700),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GEtiqueta(_sumaExacta ? 'Cuadrado' : (dif > 0 ? 'Falta' : 'Exceso')),
                    const SizedBox(height: 2),
                    GCifra(
                      _sumaExacta ? 'Exacto' : formatCOP(dif.abs()),
                      color: _sumaExacta ? AppTheme.posColor : AppTheme.negColor,
                      tamano: 16,
                      peso: FontWeight.w700,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          for (var i = 0; i < _filas.length; i++) ...[
            _buildParteRow(i),
            const SizedBox(height: AppTheme.espacioMd),
          ],
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _guardando ? null : _agregarParte,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Agregar parte'),
            ),
          ),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _guardarReglas,
              onChanged: (v) => setState(() => _guardarReglas = v),
              activeThumbColor: AppTheme.primary,
              title: Text('Recordar reglas para las partes', style: AppTheme.cuerpo),
            ),
          ),
          if (_errorMensaje != null) ...[
            const SizedBox(height: AppTheme.espacioSm),
            Text(
              _errorMensaje!,
              style: TextStyle(color: AppTheme.negColor, fontSize: 13, fontWeight: FontWeight.w600),
            ),
          ],
          const SizedBox(height: AppTheme.espacioLg),
          GAcciones(
            textoSecundario: 'Cancelar',
            onSecundario: () => Navigator.of(context).maybePop(false),
            textoPrincipal: 'Dividir exactamente',
            onPrincipal: _sumaExacta ? _guardar : null,
            cargando: _guardando,
          ),
        ],
      ),
    );
  }

  Widget _buildParteRow(int i) {
    final fila = _filas[i];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.bgCardWarm,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Parte ${i + 1}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
              if (_filas.length > 2)
                IconButton(
                  tooltip: 'Quitar parte',
                  visualDensity: VisualDensity.compact,
                  onPressed: _guardando ? null : () => _eliminarParte(i),
                  icon: Icon(Icons.delete_outline_rounded, size: 18, color: AppTheme.negColor),
                ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: fila.nombre,
            style: TextStyle(color: AppTheme.textPrimary),
            decoration: GEntrada.texto(hint: 'Ej: Mercado / Aseo'),
            onChanged: (_) => setState(() => _errorMensaje = null),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  controller: fila.monto,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
                  style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 16),
                  decoration: GEntrada.texto(hint: 'Monto'),
                  onChanged: (_) => setState(() => _errorMensaje = null),
                ),
              ),
              if (widget.categorias.isNotEmpty) ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 4,
                  child: DropdownButtonFormField<int>(
                    initialValue: fila.categoriaId,
                    isExpanded: true,
                    dropdownColor: AppTheme.bgCard,
                    decoration: GEntrada.texto(),
                    style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                    items: [
                      for (final c in widget.categorias)
                        DropdownMenuItem<int>(
                          value: (c['id'] as num).toInt(),
                          child: Text('${c['nombre']}', overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(() => fila.categoriaId = v),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}
