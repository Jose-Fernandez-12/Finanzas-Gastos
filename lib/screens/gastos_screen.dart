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
import '../providers/gastos_provider.dart';

import '../providers/presupuesto_provider.dart';
import '../models/gasto_fijo.dart';

/// Gastos · sistema G (tablero Open Design): total del mes con reparto
/// fijos/variables, pendientes por pagar e historial.
class GastosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const GastosScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<GastosScreen> createState() => _GastosScreenState();
}

/// ¿El gasto ya se pagó en el mes actual? (misma regla que la fila).
bool _pagadoEsteMes(GastoFijo g) {
  final ultimo = g.fechaUltimoPago;
  final mesActualStr = DateTime.now().toString().substring(0, 7);
  return ultimo != null && ultimo.startsWith(mesActualStr);
}

class _GastosScreenState extends ConsumerState<GastosScreen> {
  final String _mes = mesActual();

  @override
  Widget build(BuildContext context) {
    final gastosAsync = ref.watch(gastosProvider(_mes));
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: AppTheme.bgCanvas,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: gastosAsync.when(
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (gastosList) {
              final total = gastosList.fold<double>(0, (s, g) => s + g.monto);
              final fijos = gastosList.where((g) => g.esFijo == 1).fold<double>(0, (s, g) => s + g.monto);
              final variables = total - fijos;
              final pendientes = gastosList.where((g) => g.esFijo == 1 && !_pagadoEsteMes(g)).toList();
              final ordenados = [...gastosList]..sort((a, b) => b.mesReferencia.compareTo(a.mesReferencia));

              return ListView(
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
                            style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 34, fontWeight: FontWeight.w700),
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
                      label: const Text('Nuevo gasto', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      onPressed: () => _showForm(context, ref),
                    ),
                  ),

                  // ── Pendientes de pago ─────────────────────────────
                  if (pendientes.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    GSeccion(titulo: 'Por pagar este mes'),
                    const SizedBox(height: 8),
                    GLista(filas: [
                      for (final g in pendientes)
                        GFila(
                          leading: GIcono(getCategoryIcon(g.categoriaIcono ?? 'shopping_cart'), tono: GTono.alerta),
                          titulo: g.nombre,
                          meta: 'Día ${g.diaPago} · ${formatCOP(g.monto)}',
                          trailing: TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(44, 44),
                              foregroundColor: AppTheme.posColor,
                            ),
                            onPressed: () async {
                              await LocalRepository.instance.pagarGastoFijo(g.id);
                              if (context.mounted) ref.refrescarDatos();
                            },
                            child: const Text('Marcar pagado', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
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
                        _FilaGasto(
                          gasto: g,
                          onEdit: () => _showForm(context, ref, gasto: g),
                          onDelete: () => _confirmDelete(context, ref, g),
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
      backgroundColor:    AppTheme.bgCard,
      shape:              const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder:            (_) => FormGasto(
        gastoExistente: gasto,
        onSave: (monto) {
          ref.refrescarDatos();
        },
      ),
    );
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, GastoFijo gasto) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Eliminar gasto', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('¿Seguro que deseas eliminar "${gasto.nombre}"?', style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await LocalRepository.instance.deleteGastoFijo(gasto.id);
              if (context.mounted) {
                ref.refrescarDatos();
              }
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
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

/// Fila del historial: monto, marcar pagado si aplica, editar o eliminar.
class _FilaGasto extends ConsumerWidget {
  final GastoFijo gasto;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  const _FilaGasto({required this.gasto, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pagado = _pagadoEsteMes(gasto);
    final esFijo = gasto.esFijo == 1;
    final mesRef = gasto.mesReferencia.isNotEmpty ? gasto.mesReferencia : DateTime.now().toString().substring(0, 7);

    return GFila(
      leading: GIcono(
        pagado ? Icons.check_circle_rounded : getCategoryIcon(gasto.categoriaIcono ?? 'shopping_cart'),
        tono: pagado ? GTono.entrada : GTono.neutral,
      ),
      titulo: gasto.nombre,
      meta: esFijo
          ? '${gasto.categoriaNombre ?? 'Fijo'} · Fijo mensual · Día ${gasto.diaPago}'
          : '${gasto.categoriaNombre ?? 'Variable'} · ${formatMes(mesRef)}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GCifra('−${formatCOP(gasto.monto)}', tamano: 15, peso: FontWeight.w700),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            icon: Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
            color: AppTheme.bgCard,
            onSelected: (val) async {
              if (val == 'pay') {
                try {
                  await LocalRepository.instance.pagarGastoFijo(gasto.id);
                  if (context.mounted) ref.refrescarDatos();
                } catch (e) {
                  if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al pagar: $e')));
                }
              }
              if (val == 'edit') onEdit();
              if (val == 'delete') onDelete();
            },
            itemBuilder: (ctx) => [
              if (!pagado)
                const PopupMenuItem(value: 'pay', child: Text('Marcar pagado', style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold))),
              const PopupMenuItem(value: 'edit', child: Text('Editar')),
              const PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: Colors.redAccent))),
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
  List<dynamic> _categorias = [];
  List<Sobre>   _sobres = [];
  int?  _categoriaId;
  int?  _sobreId;
  bool  _esFijo = true;
  bool  _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.gastoExistente != null) {
      _nombre.text = widget.gastoExistente!.nombre;
      _monto.text  = widget.gastoExistente!.monto.toString();
      _dia.text    = widget.gastoExistente!.diaPago.toString();
      _categoriaId = widget.gastoExistente!.categoriaId;
      _sobreId     = widget.gastoExistente!.sobreId;
      _esFijo      = widget.gastoExistente!.esFijo == 1;
    }
    LocalRepository.instance.getCategoriasGasto().then((r) {
      setState(() {
        _categorias  = r['data'] ?? [];
        if (_categorias.isNotEmpty && _categoriaId == null) {
          _categoriaId = _categorias[0]['id'] as int;
        }
      });
    });
    SobresRepository.obtenerSobresDelMes(mesActual()).then((list) {
      if (mounted) setState(() => _sobres = list);
    });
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
              Text(widget.gastoExistente != null ? 'Editar gasto' : 'Nuevo gasto', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 18)),
              const SizedBox(height: 20),
              if (_categorias.isNotEmpty)
                DropdownButtonFormField<int>(
                  initialValue: _categoriaId,
                  decoration:   const InputDecoration(labelText: 'Categoria'),
                  dropdownColor: AppTheme.surfaceColor,
                  style:        TextStyle(color: AppTheme.textPrimary),
                  items: _categorias.map<DropdownMenuItem<int>>((c) => DropdownMenuItem(
                    value: c['id'] as int, child: Text(c['nombre'] as String),
                  )).toList(),
                  onChanged: (v) => setState(() => _categoriaId = v),
                ),
              if (_sobres.isNotEmpty) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<int?>(
                  initialValue: _sobreId,
                  decoration: const InputDecoration(labelText: 'Asignar a sobre virtual (Opcional)'),
                  dropdownColor: AppTheme.surfaceColor,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(value: null, child: Text('Ningún sobre')),
                    ..._sobres.map((s) => DropdownMenuItem<int?>(
                      value: s.id,
                      child: Text('${s.nombre} (Disp: ${formatCOP(s.disponible)})'),
                    )),
                  ],
                  onChanged: (v) => setState(() => _sobreId = v),
                ),
              ],
              const SizedBox(height: 12),
              TextFormField(
                controller: _nombre, style: TextStyle(color: AppTheme.textPrimary),
                decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Ej: Arriendo o Cena'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    controller: _monto, keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: AppTheme.textPrimary),
                    decoration: const InputDecoration(labelText: 'Monto', hintText: '1200000'),
                    validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _dia, keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    style: TextStyle(color: AppTheme.textPrimary),
                    decoration: const InputDecoration(labelText: 'Dia pago', hintText: '5'),
                  ),
                ),
              ]),
              const SizedBox(height: 14),
              SwitchListTile(
                value:          _esFijo,
                onChanged:      (v) => setState(() => _esFijo = v),
                title:          Text('¿Es gasto fijo mensual?', style: TextStyle(color: AppTheme.textPrimary, fontSize: 14)),
                subtitle:       Text('Si está activo, se repetirá cada mes. Si se apaga, solo existirá en el mes actual y luego se limpiará automáticamente.', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                activeThumbColor:    AppTheme.colorGastos,
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.colorGastos),
                  child: _saving ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                 : const Text('Guardar gasto'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final data = {
        'categoria_id': _categoriaId,
        'sobre_id':     _sobreId,
        'nombre':       _nombre.text.trim(),
        'monto':        double.parse(_monto.text),
        'dia_pago':     _dia.text.isEmpty ? null : int.parse(_dia.text),
        'es_fijo':      _esFijo ? 1 : 0,
        'mes_referencia': mesActual(),
      };

      if (widget.gastoExistente != null) {
        await LocalRepository.instance.updateGastoFijo(widget.gastoExistente!.id, data);
      } else {
        await LocalRepository.instance.createGastoFijo(data);

      }
      if (mounted) { Navigator.pop(context); widget.onSave(double.parse(_monto.text)); }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
