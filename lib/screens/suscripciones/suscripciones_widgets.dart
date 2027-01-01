part of '../suscripciones_screen.dart';

// ─── Fila de suscripción (sistema G) ────────────────────────────────────────

const _mesesCortos = ['ene', 'feb', 'mar', 'abr', 'may', 'jun', 'jul', 'ago', 'sep', 'oct', 'nov', 'dic'];

/// Próximo cobro: el día de cobro de este mes si aún no pasó, o del siguiente.
DateTime _proximoCobro(Suscripcion s, DateTime hoy) {
  final dia = s.diaCobro.clamp(1, 28);
  final esteMes = DateTime(hoy.year, hoy.month, dia);
  return esteMes.isBefore(DateTime(hoy.year, hoy.month, hoy.day))
      ? DateTime(hoy.year, hoy.month + 1, dia)
      : esteMes;
}

class _FilaSuscripcion extends StatelessWidget {
  final Suscripcion suscripcion;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback? onRegistrarCobro;

  const _FilaSuscripcion({
    required this.suscripcion,
    required this.onEdit,
    required this.onDelete,
    this.onRegistrarCobro,
  });

  @override
  Widget build(BuildContext context) {
    final s = suscripcion;
    final hoy = DateTime.now();
    final prox = _proximoCobro(s, hoy);
    final activa = s.activa == 1;
    final montoHoy = s.montoEnFecha(hoy);
    final diasPromo = s.diasParaFinPromo(hoy);
    final vencePromo = activa && s.promoVencePronto(hoy);
    final promoVencida = activa && diasPromo != null && diasPromo < 0;
    final promoLejana = activa && diasPromo != null && diasPromo > 15;

    final baseMeta = activa
        ? 'Próximo cobro ${prox.day} ${_mesesCortos[prox.month - 1]}'
        : 'Inactiva';
    final promoMeta = vencePromo
        ? ' · Promo vence ${diasPromo == 0 ? 'hoy' : 'en $diasPromo d'} → ${formatCOP(s.montoFuturo!)}'
        : promoVencida
            ? ' · Promo vencida (antes ${formatCOP(s.monto)})'
            : promoLejana
                ? ' · Promo hasta ${s.fechaFinPromo} → ${formatCOP(s.montoFuturo!)}'
                : '';

    return GFila(
      leading: GIcono(
        vencePromo ? Icons.warning_amber_rounded : Icons.autorenew_rounded,
        tono: vencePromo ? GTono.alerta : GTono.neutral,
      ),
      titulo: s.nombre,
      meta: '$baseMeta$promoMeta',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              GCifra(formatCOP(montoHoy), tamano: 15, peso: FontWeight.w700),
              if (vencePromo)
                Text(
                  'Sube a ${formatCOP(s.montoFuturo!)}',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.warnColor),
                ),
            ],
          ),
          PopupMenuButton<String>(
            tooltip: 'Opciones',
            icon: Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
            color: AppTheme.bgCard,
            onSelected: (v) {
              if (v == 'cobro') onRegistrarCobro?.call();
              if (v == 'edit') onEdit();
              if (v == 'delete') onDelete();
            },
            itemBuilder: (_) => [
              if (onRegistrarCobro != null)
                const PopupMenuItem(value: 'cobro', child: Text('Registrar cobro')),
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

// ─── Formulario (sin cambios de lógica) ─────────────────────────────────────

class _FormSuscripcion extends StatefulWidget {
  final Suscripcion? existente;
  final VoidCallback onSave;
  const _FormSuscripcion({this.existente, required this.onSave});

  @override
  State<_FormSuscripcion> createState() => _FormSuscripcionState();
}

class _FormSuscripcionState extends State<_FormSuscripcion> {
  final _form        = GlobalKey<FormState>();
  final _nombreCtrl  = TextEditingController();
  final _montoCtrl   = TextEditingController();
  final _fechaFinPromoCtrl = TextEditingController();
  final _montoFuturoCtrl   = TextEditingController();
  String _frecuencia = 'Mensual';
  int    _diaCobro   = 1;
  int    _recordDias = 1;
  int?   _tarjetaId;
  List<Map<String, dynamic>> _tarjetas = [];
  bool   _saving     = false;

  @override
  void initState() {
    super.initState();
    final s = widget.existente;
    if (s != null) {
      _nombreCtrl.text = s.nombre;
      _montoCtrl.text  = s.monto.toStringAsFixed(0);
      _frecuencia      = s.frecuencia;
      _diaCobro        = s.diaCobro;
      _recordDias      = s.recordatorioDias;
      _tarjetaId       = s.tarjetaId;
      _fechaFinPromoCtrl.text = s.fechaFinPromo ?? '';
      if (s.montoFuturo != null) {
        _montoFuturoCtrl.text = s.montoFuturo == s.montoFuturo!.roundToDouble()
            ? s.montoFuturo!.toStringAsFixed(0)
            : s.montoFuturo!.toString();
      }
    }
    LocalRepository.instance.getTarjetas().then((r) {
      if (mounted) setState(() => _tarjetas = List<Map<String, dynamic>>.from(r['data'] ?? []));
    });
  }

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _montoCtrl.dispose();
    _fechaFinPromoCtrl.dispose();
    _montoFuturoCtrl.dispose();
    super.dispose();
  }

  Future<void> _elegirFechaFinPromo() async {
    final actual = DateTime.tryParse(_fechaFinPromoCtrl.text.trim());
    final hoy = DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: actual ?? hoy.add(const Duration(days: 30)),
      firstDate: DateTime(hoy.year - 2),
      lastDate: DateTime(hoy.year + 10),
    );
    if (elegida != null && mounted) {
      setState(() {
        _fechaFinPromoCtrl.text =
            '${elegida.year.toString().padLeft(4, '0')}-${elegida.month.toString().padLeft(2, '0')}-${elegida.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final fechaFin = _fechaFinPromoCtrl.text.trim();
      final montoFuturoTxt = _montoFuturoCtrl.text.trim();
      final data = {
        'nombre':            _nombreCtrl.text.trim(),
        'monto':             double.parse(_montoCtrl.text),
        'dia_cobro':         _diaCobro,
        'frecuencia':        _frecuencia,
        'recordatorio_dias': _recordDias,
        'tarjeta_id':        _tarjetaId,
        'fecha_fin_promo':   fechaFin.isEmpty ? null : fechaFin,
        'monto_futuro':      montoFuturoTxt.isEmpty ? null : double.parse(montoFuturoTxt),
        'color':             Suscripcion.colorParaServicio(_nombreCtrl.text.trim()),
      };
      if (widget.existente != null) {
        await LocalRepository.instance.updateSuscripcion(widget.existente!.id, data);
      } else {
        await LocalRepository.instance.createSuscripcion(data);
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
              // Drag handle
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isEdit ? 'Editar suscripcion' : 'Nueva suscripcion',
                style: TextStyle(
                  color: AppTheme.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 18,
                ),
              ),
              const SizedBox(height: 20),

              TextFormField(
                controller: _nombreCtrl,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Nombre del servicio',
                  hintText: 'Ej: Netflix, Spotify, Gimnasio',
                  prefixIcon: Icon(Icons.subscriptions_rounded, color: AppTheme.primary),
                ),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 12),

              // Preview del avatar al escribir el nombre
              if (_nombreCtrl.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: _hexToColor(Suscripcion.colorParaServicio(_nombreCtrl.text)),
                          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        child: Center(
                          child: Text(
                            _nombreCtrl.text[0].toUpperCase(),
                            style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Color detectado automaticamente',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 12),
                      ),
                    ],
                  ),
                ),

              TextFormField(
                controller: _montoCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Monto (\$)',
                  hintText: '49900',
                  prefixIcon: Icon(Icons.attach_money_rounded, color: AppTheme.primary),
                ),
                validator: (v) => v!.trim().isEmpty ? 'Requerido' : null,
              ),
              const SizedBox(height: 12),

              // Frecuencia
              DropdownButtonFormField<String>(
                initialValue: _frecuencia,
                decoration: InputDecoration(
                  labelText: 'Frecuencia',
                  prefixIcon: Icon(Icons.repeat_rounded, color: AppTheme.primary),
                ),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: ['Mensual', 'Anual', 'Semanal'].map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                onChanged: (v) => setState(() => _frecuencia = v!),
              ),
              const SizedBox(height: 12),

              // Dia de cobro
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Dia de cobro', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w500)),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceColor,
                            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                            border: Border.all(color: AppTheme.borderLight),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Slider(
                                  value: _diaCobro.toDouble(),
                                  min: 1,
                                  max: 31,
                                  divisions: 30,
                                  activeColor: AppTheme.primary,
                                  inactiveColor: AppTheme.borderLight,
                                  onChanged: (v) => setState(() => _diaCobro = v.round()),
                                ),
                              ),
                              Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  color: AppTheme.primary,
                                  borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                                ),
                                child: Center(
                                  child: Text(
                                    '$_diaCobro',
                                    style: TextStyle(
                                      color: AppTheme.onPrimary,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Recordatorio
              DropdownButtonFormField<int>(
                initialValue: _recordDias,
                decoration: InputDecoration(
                  labelText: 'Recordarme',
                  prefixIcon: Icon(Icons.notifications_rounded, color: AppTheme.primary),
                ),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('1 dia antes')),
                  DropdownMenuItem(value: 3, child: Text('3 dias antes')),
                  DropdownMenuItem(value: 7, child: Text('1 semana antes')),
                ],
                onChanged: (v) => setState(() => _recordDias = v!),
              ),
              const SizedBox(height: 12),

              // Medio de pago: con tarjeta, cada cobro se carga a la tarjeta.
              DropdownButtonFormField<int?>(
                initialValue: _tarjetas.any((t) => t['id'] == _tarjetaId) ? _tarjetaId : null,
                decoration: InputDecoration(
                  labelText: 'Se paga con',
                  prefixIcon: Icon(Icons.credit_card_rounded, color: AppTheme.primary),
                  helperText: _tarjetaId != null
                      ? 'Al marcarla cobrada se carga a la tarjeta (1 cuota).'
                      : null,
                ),
                dropdownColor: AppTheme.bgCard,
                style: TextStyle(color: AppTheme.textPrimary),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('Débito / efectivo')),
                  ..._tarjetas.map((t) => DropdownMenuItem<int?>(
                        value: t['id'] as int,
                        child: Text('${t['banco']}'),
                      )),
                ],
                onChanged: (v) => setState(() => _tarjetaId = v),
              ),
              const SizedBox(height: 12),

              // Precio promocional opcional
              TextFormField(
                controller: _fechaFinPromoCtrl,
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Fin de promoción (opcional)',
                  hintText: 'AAAA-MM-DD',
                  prefixIcon: Icon(Icons.event_rounded, color: AppTheme.primary),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_fechaFinPromoCtrl.text.isNotEmpty)
                        IconButton(
                          tooltip: 'Limpiar fecha',
                          icon: Icon(Icons.close_rounded, color: AppTheme.textMuted),
                          onPressed: () => setState(() => _fechaFinPromoCtrl.clear()),
                        ),
                      IconButton(
                        tooltip: 'Elegir fecha',
                        icon: Icon(Icons.calendar_today_rounded, color: AppTheme.primary, size: 18),
                        onPressed: _elegirFechaFinPromo,
                      ),
                    ],
                  ),
                ),
                onChanged: (_) => setState(() {}),
                validator: (v) {
                  final txt = (v ?? '').trim();
                  if (txt.isEmpty) {
                    return _montoFuturoCtrl.text.trim().isNotEmpty ? 'Indica cuándo vence la promo' : null;
                  }
                  if (DateTime.tryParse(txt) == null) return 'Usa formato AAAA-MM-DD';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _montoFuturoCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                style: TextStyle(color: AppTheme.textPrimary),
                decoration: InputDecoration(
                  labelText: 'Monto después de la promo (\$)',
                  hintText: '25900',
                  prefixIcon: Icon(Icons.trending_up_rounded, color: AppTheme.primary),
                  helperText: 'Opcional: se usará para avisarte y proyectar tu flujo.',
                ),
                validator: (v) {
                  final txt = (v ?? '').trim();
                  if (txt.isEmpty) {
                    return _fechaFinPromoCtrl.text.trim().isNotEmpty ? 'Indica el nuevo monto' : null;
                  }
                  final parsed = double.tryParse(txt);
                  if (parsed == null || parsed <= 0) return 'Monto inválido';
                  return null;
                },
              ),
              const SizedBox(height: 24),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _saving ? null : _save,
                  style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary),
                  child: _saving
                      ? SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary))
                      : Text(isEdit ? 'Guardar cambios' : 'Crear suscripcion'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─── Helpers ──────────────────────────────────────────────────────────────────
Color _hexToColor(String hex) {
  hex = hex.replaceAll('#', '');
  if (hex.length == 6) hex = 'FF$hex';
  return Color(int.parse(hex, radix: 16));
}
