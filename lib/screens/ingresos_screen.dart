import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../providers/ingresos_provider.dart';

import '../models/ingreso.dart';

/// Ingresos · sistema G (tablero Open Design): total del mes con reparto
/// fijos/variables, alta y lista del historial.
class IngresosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const IngresosScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<IngresosScreen> createState() => _IngresosScreenState();
}

class _IngresosScreenState extends ConsumerState<IngresosScreen> {
  final String _mes = mesActual();

  @override
  Widget build(BuildContext context) {
    final ingresosAsync = ref.watch(ingresosProvider(_mes));
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: AppTheme.bgCanvas,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: ingresosAsync.when(
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (ingresosList) {
              final total = ingresosList.fold<double>(0, (s, i) => s + i.monto);
              final fijos = ingresosList.where((i) => i.esFijo == 1).fold<double>(0, (s, i) => s + i.monto);
              final variables = total - fijos;

              return ListView(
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
                            '+${formatCOP(total)}',
                            style: AppTheme.monoStyle(color: AppTheme.posColor, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (total > 0) ...[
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

                  // ── Historial ──────────────────────────────────────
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
                        _FilaIngreso(
                          ingreso: i,
                          onTap: () => _showForm(context, ref, ingreso: i),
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

  void _showForm(BuildContext context, WidgetRef ref, {Ingreso? ingreso}) {
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    AppTheme.bgCard,
      shape:              RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
      builder:            (_) => FormIngreso(
        ingreso: ingreso,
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
  final VoidCallback onTap;
  const _FilaIngreso({required this.ingreso, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final fijo = ingreso.esFijo == 1 ? ' · Fijo mensual' : '';
    return GFila(
      leading: GIcono(getCategoryIcon(ingreso.categoriaIcono ?? 'trending_up'), tono: GTono.entrada),
      titulo: ingreso.descripcion ?? '',
      meta: '${ingreso.categoriaNombre ?? 'General'}$fijo · ${formatFecha(ingreso.fecha)}',
      trailing: GCifra('+${formatCOP(ingreso.monto)}', color: AppTheme.posColor, tamano: 15, peso: FontWeight.w700),
      chevron: true,
      onTap: onTap,
    );
  }
}

class FormIngreso extends ConsumerStatefulWidget {
  final Ingreso? ingreso;
  final Function(double) onSave;
  const FormIngreso({super.key, this.ingreso, required this.onSave});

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
  bool          _esFijo  = true;
  bool          _saving  = false;

  @override
  void initState() {
    super.initState();
    _loadCategorias();
  }

  Future<void> _loadCategorias() async {
    final r = await LocalRepository.instance.getCategoriasIngreso();
    setState(() => _categorias = r['data'] ?? []);
    if (widget.ingreso != null) {
      final i = widget.ingreso!;
      _categoriaId = i.categoriaId;
      _desc.text = i.descripcion ?? '';
      _monto.text = i.monto.toString();
      _fecha.text = i.fecha;
      _esFijo = i.esFijo == 1;
    } else {
      if (_categorias.isNotEmpty) _categoriaId = _categorias[0]['id'] as int;
    }
  }

  @override
  Widget build(BuildContext context) {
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
              Text('Nuevo ingreso', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 20),

              if (_categorias.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: _categoriaId,
                  decoration:   const InputDecoration(labelText: 'Categoria'),
                  dropdownColor: AppTheme.surfaceColor,
                  style:        TextStyle(color: AppTheme.textPrimary),
                  items: _categorias.map<DropdownMenuItem<int>>((c) => DropdownMenuItem(
                    value: c['id'] as int,
                    child: Text(c['nombre'] as String),
                  )).toList(),
                  onChanged: (v) => setState(() => _categoriaId = v),
                ),

              const SizedBox(height: 12),
              TextFormField(
                controller:  _desc,
                style:       TextStyle(color: AppTheme.textPrimary),
                decoration:  const InputDecoration(labelText: 'Descripcion', hintText: 'Ej: Salario julio'),
                validator:   (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller:   _monto,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style:        TextStyle(color: AppTheme.textPrimary),
                decoration:   const InputDecoration(labelText: 'Monto', hintText: '3500000'),
                validator:    (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller:  _fecha,
                style:       TextStyle(color: AppTheme.textPrimary),
                decoration:  const InputDecoration(labelText: 'Fecha', hintText: 'YYYY-MM-DD'),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                value:          _esFijo,
                onChanged:      (v) => setState(() => _esFijo = v),
                title:          Text('Ingreso fijo mensual', style: TextStyle(color: AppTheme.textPrimary)),
                activeThumbColor:    AppTheme.primary,
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.ingreso != null) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _saving ? null : _confirmDelete,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.negColor,
                          side: BorderSide(color: AppTheme.negColor),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                        ),
                        child: const Text('Eliminar'),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    flex: widget.ingreso != null ? 2 : 1,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.colorIngresos,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                      ),
                      child: _saving
                          ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary))
                          : const Text('Guardar ingreso'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmDelete() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Eliminar ingreso', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('¿Seguro que deseas eliminar "${_desc.text.trim()}"?', style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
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
            },
            child: Text('Eliminar', style: TextStyle(color: AppTheme.negColor)),
          ),
        ],
      ),
    );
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
        };
        if (widget.ingreso == null) {
          if (monto > 0) {
            await LocalRepository.instance.createIngreso(reqData);

          }
        } else {
          await LocalRepository.instance.updateIngreso(widget.ingreso!.id, reqData);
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
