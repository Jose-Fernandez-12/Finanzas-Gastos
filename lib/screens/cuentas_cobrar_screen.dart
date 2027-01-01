import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/diseno_g.dart';
import '../widgets/modal_g.dart';
import '../widgets/dialogo_g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/local_repository.dart';
import '../providers/cuentas_cobrar_provider.dart';

import '../models/cuenta_cobrar.dart';

/// Cuentas por cobrar · sistema G (tablero Open Design): total pendiente y una
/// tarjeta por deudor con estado, avance y registro de pagos.
class CuentasCobrarScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const CuentasCobrarScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<CuentasCobrarScreen> createState() => _CuentasCobrarScreenState();
}

class _CuentasCobrarScreenState extends ConsumerState<CuentasCobrarScreen> {
  @override
  Widget build(BuildContext context) {
    final cuentasAsync = ref.watch(cuentasCobrarProvider);
    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(context, ref),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: cuentasAsync.when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (cuentasList) {
              // Total pendiente de cobro (sin las canceladas).
              final activas = cuentasList.where((c) => c.estado != 'CANCELADO').toList();
              final totalPendiente = activas.fold<double>(0, (s, c) => s + c.saldoPendiente);
              final deudoresConSaldo = activas.where((c) => c.saldoPendiente > 0).length;

              return ListView(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Cuentas por cobrar',
                    tooltipVolver: 'Volver',
                    onVolver: () => Navigator.maybePop(context),
                    accion: GIconoBoton(
                      icono: Icons.refresh_rounded,
                      tooltip: 'Actualizar',
                      onTap: () => ref.refrescarDatos(),
                    ),
                  ),
                  const SizedBox(height: 8),

                  GHero(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GEtiqueta('Total pendiente'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatCOP(totalPendiente),
                            style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '$deudoresConSaldo ${deudoresConSaldo == 1 ? 'deudor activo' : 'deudores activos'}',
                          style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                        ),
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
                      icon: const Icon(Icons.person_add_rounded, size: 20),
                      label: const Text('Nuevo deudor', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                      onPressed: () => _showForm(context, ref),
                    ),
                  ),

                  const SizedBox(height: 20),
                  GSeccion(titulo: 'Deudores'),
                  const SizedBox(height: 8),
                  if (cuentasList.isEmpty)
                    GTarjeta(
                      child: Text(
                        'Sin cuentas por cobrar. Cuando prestes dinero, regístralo aquí para no olvidarlo.',
                        style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    for (final c in cuentasList) ...[
                      _CuentaItem(
                        cuenta: c,
                        onPago: (monto) => ref.refrescarDatos(),
                        onEdit: () => _showForm(context, ref, cuenta: c),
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

  void _showForm(BuildContext context, WidgetRef ref, {CuentaCobrar? cuenta}) {
    showModalBottomSheet(
      context:            context,
      isScrollControlled: true,
      backgroundColor:    Colors.transparent,
      builder:            (_) => _FormCuenta(
        cuenta: cuenta,
        onSave: () {
          ref.refrescarDatos();
        },
      ),
    );
  }
}

/// Tarjeta de un deudor: estado, avance del pago y acciones.
class _CuentaItem extends StatelessWidget {
  final CuentaCobrar cuenta;
  final Function(double) onPago;
  final VoidCallback onEdit;
  const _CuentaItem({required this.cuenta, required this.onPago, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final estado = cuenta.estado;
    final saldo  = cuenta.saldoPendiente;
    final total  = cuenta.montoTotal;
    final pagado = total > 0 ? ((total - saldo) / total).clamp(0.0, 1.0) : 0.0;
    final cancelado = estado == 'CANCELADO';
    final saldada = saldo <= 0;

    final (String etiqueta, GTono tono) = cancelado
        ? ('Cancelado', GTono.neutral)
        : saldada
            ? ('Pagado', GTono.entrada)
            : estado == 'MORA'
                ? ('En mora', GTono.salida)
                : ('Al día', GTono.entrada);

    final meta = cuenta.notas ?? 'Préstamo personal';
    final limite = cuenta.fechaPrimerVencimiento != null ? formatFecha(cuenta.fechaPrimerVencimiento!) : 'Por definir';

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cuenta.nombreDeudor,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                    const SizedBox(height: 2),
                    Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 13)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GPildora(etiqueta, tono: tono),
            ],
          ),
          const SizedBox(height: 12),
          GBarra(valor: pagado, color: AppTheme.posColor, semantica: 'Te ha pagado ${(pagado * 100).round()}%'),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GCifra(formatCOP(saldo), tamano: 18, peso: FontWeight.w700),
                    Text('pendiente de ${formatCOP(total)}',
                        style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
                  ],
                ),
              ),
              if (!cancelado && !saldada)
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: AppTheme.onPrimary,
                    minimumSize: const Size(44, 44),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                  ),
                  onPressed: () => _showPagoDialog(context, cuenta, onPago),
                  child: const Text('Registrar pago', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text('Límite: $limite', style: TextStyle(color: AppTheme.textSecondary, fontSize: 13)),
              ),
              if (cuenta.telefono != null && cuenta.telefono!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('Tel: ${cuenta.telefono}', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                ),
              IconButton(
                tooltip: 'Editar',
                icon: Icon(Icons.edit_rounded, size: 18, color: AppTheme.textMuted),
                onPressed: onEdit,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _showPagoDialog(BuildContext context, CuentaCobrar cuenta, Function(double) onPago) async {
    final cuentas = await CuentasDao.cuentasConSaldo();
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _DialogoPagoCuentaCobrar(
        cuenta: cuenta,
        cuentas: cuentas,
        onPago: onPago,
      ),
    );
  }
}

class _DialogoPagoCuentaCobrar extends StatefulWidget {
  final CuentaCobrar cuenta;
  final List<Map<String, dynamic>> cuentas;
  final Function(double) onPago;

  const _DialogoPagoCuentaCobrar({
    required this.cuenta,
    required this.cuentas,
    required this.onPago,
  });

  @override
  State<_DialogoPagoCuentaCobrar> createState() => _DialogoPagoCuentaCobrarState();
}

class _DialogoPagoCuentaCobrarState extends State<_DialogoPagoCuentaCobrar> {
  final _montoCtrl = TextEditingController();
  int? _cuentaSeleccionadaId;
  bool _guardando = false;

  @override
  void dispose() {
    _montoCtrl.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    final monto = double.tryParse(_montoCtrl.text) ?? 0;
    if (monto <= 0 || _guardando) return;
    setState(() => _guardando = true);
    try {
      await LocalRepository.instance.registrarPago(widget.cuenta.id, {
        'monto_pagado': monto,
        'fecha_pago': DateTime.now().toIso8601String().split('T')[0],
        'cuenta_id': _cuentaSeleccionadaId,
      });
      if (mounted) {
        Navigator.pop(context);
        widget.onPago(monto);
      }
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
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
      child: GDialogo(
        icono: Icons.payments_outlined,
        titulo: 'Pago de ${widget.cuenta.nombreDeudor}',
        contenido: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GCampo(
              etiqueta: 'Monto recibido',
              child: TextField(
                controller: _montoCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.importe(hint: 'Máx: ${formatCOP(widget.cuenta.saldoPendiente)}'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            if (widget.cuentas.isNotEmpty) ...[
              const SizedBox(height: AppTheme.espacioMd),
              GCampo(
                etiqueta: '¿A qué cuenta entró?',
                child: DropdownButtonFormField<int?>(
                  initialValue: _cuentaSeleccionadaId,
                  isExpanded: true,
                  decoration: GEntrada.texto(),
                  dropdownColor: AppTheme.bgCard,
                  style: TextStyle(color: AppTheme.textPrimary),
                  items: [
                    const DropdownMenuItem<int?>(
                      value: null,
                      child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis),
                    ),
                    for (final c in widget.cuentas)
                      DropdownMenuItem<int?>(
                        value: c['id'] as int,
                        child: Text(
                          '${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (v) => setState(() => _cuentaSeleccionadaId = v),
                ),
              ),
            ],
          ],
        ),
        textoSecundario: 'Cancelar',
        textoPrincipal: 'Registrar',
        onSecundario: () => Navigator.pop(context),
        onPrincipal: monto > 0 && !_guardando ? _registrar : null,
      ),
    );
  }
}

class _FormCuenta extends StatefulWidget {
  final CuentaCobrar? cuenta;
  final VoidCallback onSave;
  const _FormCuenta({this.cuenta, required this.onSave});

  @override
  State<_FormCuenta> createState() => _FormCuentaState();
}

class _FormCuentaState extends State<_FormCuenta> {
  final _form        = GlobalKey<FormState>();
  final _nombre      = TextEditingController();
  final _telefono    = TextEditingController();
  final _monto       = TextEditingController();
  final _cuotas      = TextEditingController(text: '1');
  final _vencimiento = TextEditingController(text: DateTime.now().toIso8601String().split('T')[0]);
  String _modalidad  = 'CUOTAS';
  bool   _saving     = false;

  bool get _isEditing => widget.cuenta != null;

  @override
  void initState() {
    super.initState();
    if (_isEditing) {
      final c = widget.cuenta!;
      _nombre.text     = c.nombreDeudor;
      _telefono.text   = c.telefono ?? '';
      _monto.text      = c.montoTotal.toStringAsFixed(0);
      _cuotas.text     = c.numCuotas.toString();
      _vencimiento.text = c.fechaPrimerVencimiento ?? '';
      _modalidad       = c.modalidad ?? 'CUOTAS';
    }
  }

  @override
  Widget build(BuildContext context) {
    return GHoja(
      titulo: _isEditing ? 'Editar deudor' : 'Nuevo deudor',
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GCampo(
              etiqueta: 'Nombre del deudor',
              obligatorio: true,
              child: TextFormField(
                controller: _nombre,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'Nombre completo'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Teléfono',
              child: TextFormField(
                controller: _telefono,
                keyboardType: TextInputType.phone,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: '310...'),
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Monto total prestado',
              obligatorio: true,
              child: TextFormField(
                controller: _monto,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
                decoration: GEntrada.importe(hint: '500000'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Modalidad de pago',
              child: DropdownButtonFormField<String>(
                initialValue: _modalidad,
                decoration: GEntrada.texto(),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: const [
                  DropdownMenuItem(value: 'CONTADO', child: Text('Contado (un pago)')),
                  DropdownMenuItem(value: 'CUOTAS', child: Text('En cuotas')),
                ],
                onChanged: (v) => setState(() => _modalidad = v!),
              ),
            ),
            if (_modalidad == 'CUOTAS') ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: 'Número de cuotas',
                child: TextFormField(
                  controller: _cuotas,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: TextStyle(color: AppTheme.textPrimary),
                  decoration: GEntrada.texto(hint: '4'),
                ),
              ),
            ],
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Fecha del primer vencimiento',
              obligatorio: true,
              child: TextFormField(
                controller: _vencimiento,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: GEntrada.texto(hint: 'AAAA-MM-DD'),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GAcciones(
              textoSecundario: 'Cancelar',
              onSecundario: () => Navigator.of(context).maybePop(),
              textoPrincipal: _isEditing ? 'Guardar cambios' : 'Registrar deudor',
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
      final payload = {
        'nombre_deudor':            _nombre.text.trim(),
        'telefono':                 _telefono.text.isEmpty ? null : _telefono.text.trim(),
        'monto_total':              double.parse(_monto.text),
        'modalidad':                _modalidad,
        'num_cuotas':               int.parse(_cuotas.text.isEmpty ? '1' : _cuotas.text),
        'fecha_primer_vencimiento': _vencimiento.text,
      };
      if (_isEditing) {
        await LocalRepository.instance.updateCuentaCobrar(widget.cuenta!.id, payload);
      } else {
        await LocalRepository.instance.createCuentaCobrar(payload);
      }
      if (mounted) { Navigator.pop(context); widget.onSave(); }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: AppTheme.colorGastos));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
