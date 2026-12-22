import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter/services.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../widgets/modal_g.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../providers/ahorros_provider.dart';

import '../models/bolsillo_ahorro.dart';

/// Ahorros y metas · sistema G (tablero Open Design): total ahorrado frente a
/// las metas, tarjeta por meta con su avance y aporte.
class AhorrosScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const AhorrosScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<AhorrosScreen> createState() => _AhorrosScreenState();
}

class _AhorrosScreenState extends ConsumerState<AhorrosScreen> {
  @override
  Widget build(BuildContext context) {
    final ahorrosAsync = ref.watch(ahorrosProvider);
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: ahorrosAsync.when(
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (ahorrosList) {
              final totalAcumulado = ahorrosList.fold<double>(0, (s, b) => s + b.montoActual);
              final totalMeta = ahorrosList.fold<double>(0, (s, b) => s + b.metaMonto);

              return ListView(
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
                      _BolsilloCard(
                        bolsillo: b,
                        onAporte: () => _showAporteDialog(context, ref, b),
                        onEdit: () => _showForm(context, ref, bolsillo: b),
                        onDelete: () => _confirmDelete(context, ref, b),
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
      backgroundColor:    AppTheme.bgCard,
      shape:              RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
      builder:            (_) => _FormAhorro(
        existente: bolsillo,
        onSave: () {
          ref.refrescarDatos();
        },
      ),
    );
  }

  void _showAporteDialog(BuildContext context, WidgetRef ref, BolsilloAhorro bolsillo) {
    final montoCtrl = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => GHoja(
          titulo: 'Aportar a ${bolsillo.nombre}',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              GCampo(
                etiqueta: 'Monto del aporte',
                obligatorio: true,
                child: TextField(
                  controller: montoCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: AppTheme.monoStyle(fontSize: 20, fontWeight: FontWeight.w700),
                  decoration: GEntrada.importe(hint: '100000'),
                  onChanged: (_) => set(() {}),
                ),
              ),
              const SizedBox(height: AppTheme.espacioLg),
              GAcciones(
                textoSecundario: 'Cancelar',
                onSecundario: () => Navigator.pop(ctx),
                textoPrincipal: 'Abonar',
                onPrincipal: (double.tryParse(montoCtrl.text) ?? 0) > 0
                    ? () async {
                        await LocalRepository.instance.createAporte(bolsillo.id, {
                          'monto':       double.parse(montoCtrl.text),
                          'fecha':       DateTime.now().toIso8601String().split('T')[0],
                          'descripcion': 'Aporte manual',
                        });
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (context.mounted) ref.refrescarDatos();
                      }
                    : null,
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(montoCtrl.dispose);
  }

  void _confirmDelete(BuildContext context, WidgetRef ref, BolsilloAhorro b) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Eliminar bolsillo', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('¿Seguro que deseas eliminar "${b.nombre}"?', style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await LocalRepository.instance.deleteAhorro(b.id);
              if (context.mounted) {
                ref.refrescarDatos();
              }
            },
            child: Text('Eliminar', style: TextStyle(color: AppTheme.negColor)),
          ),
        ],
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
          Row(
            children: [
              SizedBox(
                width: 120,
                height: 120,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    PieChart(PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 40,
                      startDegreeOffset: -90,
                      sections: [
                        for (var i = 0; i < items.length; i++)
                          PieChartSectionData(
                            color: AppTheme.chart(i + 1),
                            value: items[i].montoActual,
                            radius: 14,
                            showTitle: false,
                          ),
                      ],
                    )),
                    Column(mainAxisSize: MainAxisSize.min, children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(formatCOP(total), style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                      Text('ahorrado', style: AppTheme.etiqueta),
                    ]),
                  ],
                ),
              ),
              const SizedBox(width: AppTheme.espacioLg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < items.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(color: AppTheme.chart(i + 1), borderRadius: BorderRadius.circular(3)),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(items[i].nombre,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppTheme.cuerpoSecundario),
                            ),
                            Text('${total > 0 ? (items[i].montoActual / total * 100).round() : 0}%',
                                style: AppTheme.monoStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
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
  final VoidCallback onAporte;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _BolsilloCard({
    required this.bolsillo,
    required this.onAporte,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final b = bolsillo;
    final ratio = b.metaMonto > 0 ? b.montoActual / b.metaMonto : 0.0;
    final pct = (ratio * 100).round();
    final cumplida = b.montoActual >= b.metaMonto;
    final faltan = b.metaMonto - b.montoActual;

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  b.nombre,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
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
                  PopupMenuItem(value: 'edit', child: Text('Editar')),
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
            ],
          ),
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
  bool   _saving      = false;

  // Calculo dinamico
  double get _metaVal => double.tryParse(_metaCtrl.text) ?? 0;
  double get _cuotaVal => double.tryParse(_cuotaCtrl.text) ?? 0;
  int    get _mesesVal => int.tryParse(_mesesCtrl.text) ?? 0;

  String get _calculoLabel {
    if (_metaVal <= 0) return '';
    if (_modo == 'cuota' && _cuotaVal > 0) {
      final meses = (_metaVal / _cuotaVal).ceil();
      final fin = DateTime(DateTime.now().year, DateTime.now().month + meses);
      const m = ['Ene','Feb','Mar','Abr','May','Jun','Jul','Ago','Sep','Oct','Nov','Dic'];
      return 'Ahorraras ${_fmtMoney(_cuotaVal)}/${_frecuencia.toLowerCase()} y llegarias en ${m[fin.month-1]} ${fin.year} ($meses meses)';
    }
    if (_modo == 'meses' && _mesesVal > 0) {
      final cuota = _metaVal / _mesesVal;
      return 'Necesitas ahorrar ${_fmtMoney(cuota)}/${_frecuencia.toLowerCase()} para lograrlo en $_mesesVal meses';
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
    }
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _metaCtrl.dispose();
    _cuotaCtrl.dispose();
    _mesesCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      double cuotaFinal = 0;
      int?   mesesFinal;
      if (_modo == 'cuota' && _cuotaVal > 0) {
        cuotaFinal = _cuotaVal;
        mesesFinal = (_metaVal / _cuotaVal).ceil();
      } else if (_modo == 'meses' && _mesesVal > 0) {
        cuotaFinal = _metaVal / _mesesVal;
        mesesFinal = _mesesVal;
      }

      final data = {
        'nombre':           _nombreCtrl.text.trim(),
        'meta_monto':       _metaVal,
        'fecha_meta':       mesesFinal != null
            ? DateTime(DateTime.now().year, DateTime.now().month + mesesFinal).toIso8601String().split('T')[0]
            : null,
        'cuota_monto':      cuotaFinal,
        'frecuencia_cuota': _frecuencia,
        'meses_meta':       mesesFinal,
        'color':            widget.existente?.color ?? '#3B82F6',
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
