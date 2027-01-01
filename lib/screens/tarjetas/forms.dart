import 'package:flutter/material.dart';
import '../../core/theme.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/modal_g.dart';
import '../../widgets/dialogo_g.dart';

class FormTarjeta extends StatefulWidget {
  final Map<String, dynamic>? tarjeta;
  final VoidCallback onSave;
  const FormTarjeta({super.key, this.tarjeta, required this.onSave});

  @override
  State<FormTarjeta> createState() => _FormTarjetaState();
}

class _FormTarjetaState extends State<FormTarjeta> {
  final _form   = GlobalKey<FormState>();
  final _banco  = TextEditingController();
  final _nombre = TextEditingController();
  final _cupo   = TextEditingController();
  final _corte  = TextEditingController();
  final _pago   = TextEditingController();
  final _tasa   = TextEditingController();
  final _pctAvances = TextEditingController(text: '0');
  final _cuotaManejo = TextEditingController(text: '0');
  bool  _saving = false;

  @override
  void initState() {
    super.initState();
    _banco.addListener(_onBancoChanged);
    if (widget.tarjeta != null) {
      final t = widget.tarjeta!;
      _banco.text  = t['banco']?.toString() ?? '';
      _nombre.text = t['nombre_tarjeta']?.toString() ?? '';
      _cupo.text   = t['cupo_total']?.toString() ?? '';
      _corte.text  = t['fecha_corte']?.toString() ?? '';
      _pago.text   = t['fecha_pago']?.toString() ?? '';
      _tasa.text   = t['tasa_interes_mensual']?.toString() ?? '';
      _pctAvances.text = t['cupo_avances_total']?.toString() ?? '0';
      _cuotaManejo.text = t['cuota_manejo']?.toString() ?? '0';
    }
  }

  @override
  void dispose() {
    _banco.removeListener(_onBancoChanged);
    _banco.dispose();
    _nombre.dispose();
    _cupo.dispose();
    _corte.dispose();
    _pago.dispose();
    _tasa.dispose();
    _pctAvances.dispose();
    _cuotaManejo.dispose();
    super.dispose();
  }

  void _onBancoChanged() {
    _autoFillTasa();
  }

  void _autoFillTasa() {
    final b = _banco.text.toLowerCase();
    if (_tasa.text == '0' || _tasa.text.isEmpty) {
      if (b.contains('nu') || b.contains('nubank')) {
        _tasa.text = '2.11';
      } else if (b.contains('rappi') || b.contains('rappicard')) {
        _tasa.text = '2.07';
      }
    }
  }
  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: widget.tarjeta == null ? 'Nueva tarjeta' : 'Editar tarjeta',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize:       MainAxisSize.min,
          children: [
              _Field(ctrl: _banco,  label: 'Banco',        hint: 'Ej: Bancolombia'),
              _Field(ctrl: _nombre, label: 'Nombre',       hint: 'Ej: Visa Oro'),
              _Field(ctrl: _cupo,   label: 'Cupo total',   hint: '5000000', keyboardType: TextInputType.number),
              Row(children: [
                Expanded(child: _Field(ctrl: _corte, label: 'Dia de corte',  hint: '15', keyboardType: TextInputType.number)),
                const SizedBox(width: 12),
                Expanded(child: _Field(ctrl: _pago,  label: 'Dia de pago (opcional)', hint: 'Calculado auto.', keyboardType: TextInputType.number, isRequired: false)),
              ]),
              _Field(ctrl: _tasa, label: 'Tasa mensual por defecto (%)', hint: '1.8', keyboardType: TextInputType.number),
              Row(children: [
                Expanded(child: _Field(ctrl: _pctAvances, label: 'Cupo Avances (\$)', hint: '0', keyboardType: TextInputType.number, isRequired: false)),
                const SizedBox(width: 12),
                Expanded(child: _Field(ctrl: _cuotaManejo, label: 'Cuota de manejo (\$)', hint: '0', keyboardType: TextInputType.number, isRequired: false)),
              ]),
              GAcciones(
                textoSecundario: 'Cancelar',
                onSecundario: () => Navigator.of(context).maybePop(),
                textoPrincipal: 'Guardar tarjeta',
                onPrincipal: _save,
                cargando: _saving,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      int corte = int.parse(_corte.text);
      int pago = 0;
      if (_pago.text.isNotEmpty) {
        pago = int.parse(_pago.text);
      } else {
        pago = corte + 15;
        if (pago > 30) pago -= 30;
      }

      final data = {
        'banco':                _banco.text.trim(),
        'nombre_tarjeta':       _nombre.text.trim(),
        'color':                getTarjetaColorHex({'banco': _banco.text.trim(), 'nombre_tarjeta': _nombre.text.trim()}),
        'cupo_total':           double.parse(_cupo.text),
        'fecha_corte':          corte,
        'fecha_pago':           pago,
        'tasa_interes_mensual': double.parse(_tasa.text.isEmpty ? '0' : _tasa.text),
        'cupo_avances_total':   double.parse(_pctAvances.text.isEmpty ? '0' : _pctAvances.text),
        'cuota_manejo':         double.parse(_cuotaManejo.text.isEmpty ? '0' : _cuotaManejo.text),
      };

      if (widget.tarjeta != null) {
        await LocalRepository.instance.updateTarjeta(widget.tarjeta!['id'] as int, data);
      } else {
        await LocalRepository.instance.createTarjeta(data);
      }
      
      if (mounted) { Navigator.pop(context); widget.onSave(); }
    } catch (e) {
      if (mounted) {
        mostrarErrorG(context, e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class FormCompra extends StatefulWidget {
  final int      tarjetaId;
  final double   tasaDefecto;
  final Map<String, dynamic>? compra;
  final VoidCallback onSave;
  const FormCompra({super.key, required this.tarjetaId, required this.tasaDefecto, this.compra, required this.onSave});

  /// Normaliza la descripción al guardar, preservando el motivo en avances sin duplicar el prefijo.
  static String formatearDescripcion(String raw, {required bool esAvance}) {
    final limpia = raw.trim().replaceFirst(RegExp(r'^\(Avance\)\s*'), '');
    if (!esAvance) return limpia;
    return limpia.isEmpty ? '(Avance)' : '(Avance) $limpia';
  }

  @override
  State<FormCompra> createState() => _FormCompraState();
}

class _FormCompraState extends State<FormCompra> {
  final _form       = GlobalKey<FormState>();
  final _desc       = TextEditingController();
  final _comercio   = TextEditingController();
  final _monto      = TextEditingController();
  final _cuotas     = TextEditingController(text: '1');
  final _tasa       = TextEditingController();
  final _fecha      = TextEditingController(text: DateTime.now().toIso8601String().split('T')[0]);
  String _tipoTasa  = 'MENSUAL';
  int?   _categoriaId;
  List<Map<String, dynamic>> _categorias = const [];
  bool   _esAvance  = false;
  bool   _saving    = false;

  @override
  void initState() {
    super.initState();
    if (widget.compra != null) {
      final c = widget.compra!;
      _desc.text = (c['descripcion']?.toString() ?? '').replaceAll(RegExp(r'^\(Avance\)\s*'), '');
      _comercio.text = c['comercio']?.toString() ?? '';
      _monto.text = c['monto_total']?.toString() ?? '';
      _cuotas.text = c['num_cuotas']?.toString() ?? '1';
      _tasa.text = ((c['tasa_interes_mensual'] as num? ?? 0) * 100).toStringAsFixed(2);
      _fecha.text = c['fecha_compra']?.toString() ?? '';
      _tipoTasa = c['tipo_tasa_ingresada']?.toString() ?? 'MENSUAL';
      _esAvance = (c['es_avance'] as int? ?? 0) == 1;
      _categoriaId = (c['categoria_id'] as num?)?.toInt();
    } else {
      _tasa.text = widget.tasaDefecto.toStringAsFixed(2);
    }
    LocalRepository.instance.getCategoriasGasto().then((r) {
      if (!mounted) return;
      final data = (r['data'] as List?)?.cast<Map<String, dynamic>>() ?? const [];
      setState(() => _categorias = data);
    });
  }

  @override
  void dispose() {
    _desc.dispose();
    _comercio.dispose();
    _monto.dispose();
    _cuotas.dispose();
    _tasa.dispose();
    _fecha.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: 'Registrar compra',
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize:       MainAxisSize.min,
          children: [
              Material(
                type: MaterialType.transparency,
                child: SwitchListTile(
                  title: Text('Es un avance de efectivo', style: TextStyle(color: AppTheme.textPrimary, fontSize: 14)),
                  value: _esAvance,
                  onChanged: (val) => setState(() => _esAvance = val),
                  activeThumbColor: AppTheme.primary,
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const SizedBox(height: 10),
              _Field(ctrl: _desc,    label: _esAvance ? 'Motivo del avance' : 'Descripcion',    hint: _esAvance ? 'Ej: Efectivo para viaje' : 'Ej: Televisor Samsung'),
              if (!_esAvance) _Field(ctrl: _comercio,label: 'Comercio',        hint: 'Ej: Exito (opcional)'),
              if (_categorias.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppTheme.espacioLg),
                  child: GCampo(
                    etiqueta: 'Categoría',
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('cat-${_categorias.length}-$_categoriaId'),
                      isExpanded: true,
                      initialValue: _categorias.any((c) => (c['id'] as num?)?.toInt() == _categoriaId)
                          ? _categoriaId
                          : null,
                      decoration: GEntrada.texto(),
                      dropdownColor: AppTheme.bgCard,
                      style: TextStyle(color: AppTheme.textPrimary),
                      items: [
                        const DropdownMenuItem<int?>(value: null, child: Text('Sin categoría (Otros)')),
                        ..._categorias.map((c) => DropdownMenuItem<int?>(
                              value: (c['id'] as num).toInt(),
                              child: Text('${c['nombre'] ?? ''}', overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (v) => setState(() => _categoriaId = v),
                    ),
                  ),
                ),
              _Field(ctrl: _monto,   label: 'Monto total',    hint: '1500000', keyboardType: TextInputType.number),
              _Field(ctrl: _cuotas,  label: 'Numero de cuotas', hint: '12', keyboardType: TextInputType.number),

              Row(children: [
                Expanded(child: _Field(ctrl: _tasa, label: 'Tasa de interes (%)', hint: '1.8', keyboardType: TextInputType.number)),
                const SizedBox(width: 12),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue:       _tipoTasa,
                    decoration:  GEntrada.texto(),
                    dropdownColor: AppTheme.bgCard,
                    style:       TextStyle(color: AppTheme.textPrimary),
                    items: const [
                      DropdownMenuItem(value: 'MENSUAL', child: Text('Mensual')),
                      DropdownMenuItem(value: 'EA',      child: Text('E.A. Anual')),
                    ],
                    onChanged: (v) => setState(() => _tipoTasa = v!),
                  ),
                ),
              ]),
              _Field(ctrl: _fecha, label: 'Fecha de compra', hint: 'YYYY-MM-DD'),

              const SizedBox(height: AppTheme.espacioSm),
              GTarjeta(
                padding: const EdgeInsets.all(AppTheme.espacioMd),
                child: Text(
                  'El sistema calculará automáticamente la tabla de amortización con cuota fija (francés) y la proyectará mes a mes.',
                  style: AppTheme.cuerpoSecundario,
                ),
              ),

              const SizedBox(height: AppTheme.espacioLg),
              GAcciones(
                textoSecundario: 'Cancelar',
                onSecundario: () => Navigator.of(context).maybePop(),
                textoPrincipal: 'Guardar compra',
                onPrincipal: _save,
                cargando: _saving,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final descFinal = FormCompra.formatearDescripcion(_desc.text, esAvance: _esAvance);
      final comercioFinal = _esAvance ? 'Avance en efectivo' : _comercio.text.trim();

      final reqData = {
        'descripcion':    descFinal,
        'comercio':       comercioFinal,
        'monto_total':    double.parse(_monto.text),
        'num_cuotas':     int.parse(_cuotas.text),
        'tasa_ingresada': double.parse(_tasa.text.isEmpty ? '0' : _tasa.text),
        'tipo_tasa':      _tipoTasa,
        'fecha_compra':   _fecha.text,
        'es_avance':      _esAvance,
        'categoria_id':   _categoriaId,
      };

      final result = widget.compra == null
          ? await LocalRepository.instance.createCompra(widget.tarjetaId, reqData)
          : await LocalRepository.instance.updateCompra(widget.tarjetaId, widget.compra!['id'] as int, reqData);

      if (result['ok'] == false) {
        if (mounted) {
          mostrarErrorG(
            context,
            (result['error']?.toString() ?? 'No se pudo registrar la compra.').replaceAll('Exception: ', ''),
          );
        }
        setState(() => _saving = false);
        return;
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSave();
        final cuotaFija = result['data']?['cuota_fija'];
        if (cuotaFija != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Amortizacion generada. Cuota mensual: ${formatCOP(cuotaFija)}'),
              backgroundColor: AppTheme.colorAlDia,
              duration: const Duration(seconds: 3),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        mostrarErrorG(context, e.toString().replaceAll('Exception: ', ''));
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }
}

class _Field extends StatelessWidget {
  final TextEditingController ctrl;
  final String                label;
  final String                hint;
  final TextInputType         keyboardType;
  final bool                  isRequired;

  const _Field({
    required this.ctrl,
    required this.label,
    required this.hint,
    this.keyboardType = TextInputType.text,
    this.isRequired = true,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppTheme.espacioLg),
    child: GCampo(
      etiqueta: label,
      obligatorio: isRequired,
      child: TextFormField(
        controller: ctrl,
        keyboardType: keyboardType,
        style: TextStyle(color: AppTheme.textPrimary),
        decoration: GEntrada.texto(hint: hint),
        validator: (v) => isRequired && (v == null || v.trim().isEmpty) ? 'Requerido' : null,
      ),
    ),
  );
}
