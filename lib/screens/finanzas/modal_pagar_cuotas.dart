part of '../finanzas_screen.dart';

// ── Modal para pagar todas las cuotas del mes ─────────────────────────────

void _mostrarModalPagarCuotasMes(BuildContext context, WidgetRef ref, List<Map<String, dynamic>> compras) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _ModalPagarCuotasMes(compras: compras),
  );
}

class _ModalPagarCuotasMes extends ConsumerStatefulWidget {
  final List<Map<String, dynamic>> compras;
  const _ModalPagarCuotasMes({required this.compras});

  @override
  ConsumerState<_ModalPagarCuotasMes> createState() => _ModalPagarCuotasMesState();
}

class _ModalPagarCuotasMesState extends ConsumerState<_ModalPagarCuotasMes> {
  late Set<int> _selectedCompraIds;
  int? _sobreSeleccionadoId;
  List<Sobre> _sobres = [];
  int? _cuentaSeleccionadaId;
  List<Map<String, dynamic>> _cuentas = [];
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _selectedCompraIds = widget.compras.map((c) => (c['id'] as num).toInt()).toSet();
    _cargarOpciones();
  }

  Future<void> _cargarOpciones() async {
    final mes = mesActual();
    final list = await SobresRepository.obtenerSobresDelMes(mes);
    final cuentas = await CuentasDao.cuentasConSaldo();
    int? defaultSobre;
    for (var s in list) {
      if (s.nombre.toLowerCase().contains('deuda') || s.nombre.toLowerCase().contains('tarjeta')) {
        defaultSobre = s.id;
        break;
      }
    }
    if (mounted) {
      setState(() {
        _sobres = list;
        _sobreSeleccionadoId = defaultSobre;
        _cuentas = cuentas;
      });
    }
  }

  double get _totalSeleccionado {
    double total = 0.0;
    for (var c in widget.compras) {
      final id = (c['id'] as num).toInt();
      if (_selectedCompraIds.contains(id)) {
        total += ((c['valor_cuota'] as num?)?.toDouble() ?? 0.0);
      }
    }
    return total;
  }

  Future<void> _pagarCuotasSeleccionadas() async {
    if (_selectedCompraIds.isEmpty) return;
    setState(() => _isProcessing = true);

    try {
      final comprasAPagar = widget.compras.where((c) => _selectedCompraIds.contains((c['id'] as num).toInt())).toList();
      final items = <({int tarjetaId, int compraId, int cuotaId})>[];

      for (var c in comprasAPagar) {
        final tarjetaId = (c['tarjeta_id'] as num?)?.toInt() ?? 0;
        final compraId = (c['id'] as num?)?.toInt() ?? 0;
        var cuotaId = (c['cuota_id'] as num?)?.toInt();

        if (cuotaId == null || cuotaId <= 0) {
          final comprasTarjeta = await TarjetasDao.instance.getComprasTarjeta(tarjetaId);
          final compraOb = comprasTarjeta.firstWhere((x) => x.id == compraId, orElse: () => comprasTarjeta.first);
          final cuotas = compraOb.cuotas ?? [];
          final pendiente = cuotas.firstWhere((q) => q.estado == 'PENDIENTE', orElse: () => cuotas.first);
          cuotaId = pendiente.id;
        }

        items.add((tarjetaId: tarjetaId, compraId: compraId, cuotaId: cuotaId));
      }

      await LocalRepository.instance.pagarCuotasBatch(
        items,
        cuentaId: _cuentaSeleccionadaId,
        sobreId: _sobreSeleccionadoId,
      );

      ref.refrescarDatos();

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${comprasAPagar.length} cuotas pagadas exitosamente (${formatCOP(_totalSeleccionado)}).'),
            backgroundColor: AppTheme.success,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al pagar cuotas: $e'), backgroundColor: AppTheme.danger),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _selectedCompraIds.length;

    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet)),
      ),
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).padding.bottom + 20,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Pagar Cuotas del Mes',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
              ),
              TextButton(
                onPressed: () {
                  setState(() {
                    if (_selectedCompraIds.length == widget.compras.length) {
                      _selectedCompraIds.clear();
                    } else {
                      _selectedCompraIds = widget.compras.map((c) => (c['id'] as num).toInt()).toSet();
                    }
                  });
                },
                child: Text(
                  _selectedCompraIds.length == widget.compras.length ? 'Deseleccionar todas' : 'Seleccionar todas',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primaryTexto),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Selecciona las cuotas que deseas liquidar este mes:',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          // Lista de cuotas
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: widget.compras.length,
              separatorBuilder: (_, _) => Divider(height: 1, color: AppTheme.borderLight),
              itemBuilder: (ctx, i) {
                final c = widget.compras[i];
                final id = (c['id'] as num).toInt();
                final isSelected = _selectedCompraIds.contains(id);
                final desc = c['descripcion']?.toString() ?? 'Compra';
                final tarjeta = c['nombre_tarjeta']?.toString() ?? '';
                final cuotaActual = (c['cuota_actual'] as num?)?.toInt() ?? 1;
                final numCuotas = (c['num_cuotas'] as num?)?.toInt() ?? 1;
                final monto = (c['valor_cuota'] as num?)?.toDouble() ?? 0.0;

                return CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  activeColor: AppTheme.primary,
                  value: isSelected,
                  onChanged: (val) {
                    setState(() {
                      if (val == true) {
                        _selectedCompraIds.add(id);
                      } else {
                        _selectedCompraIds.remove(id);
                      }
                    });
                  },
                  title: Text(desc, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: AppTheme.textPrimary)),
                  subtitle: Text('$tarjeta · Cuota $cuotaActual de $numCuotas', style: TextStyle(fontSize: 12, color: AppTheme.textSecondary)),
                  secondary: Text(
                    formatCOP(monto),
                    style: AppTheme.monoStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppTheme.textPrimary),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),
          // Selector de cuenta opcional
          if (_cuentas.isNotEmpty) ...[
            Text('¿De qué cuenta sale? (opcional):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(height: 6),
            DropdownButtonFormField<int?>(
              initialValue: _cuentaSeleccionadaId,
              isExpanded: true,
              dropdownColor: AppTheme.bgCard,
              style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm), borderSide: BorderSide(color: AppTheme.borderLight)),
              ),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis)),
                ..._cuentas.map((c) => DropdownMenuItem<int?>(
                  value: c['id'] as int,
                  child: Text('${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})', overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (v) => setState(() => _cuentaSeleccionadaId = v),
            ),
            const SizedBox(height: 12),
          ],
          // Selector de sobre opcional
          if (_sobres.isNotEmpty) ...[
            Text('Descontar de un sobre (opcional):', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
            const SizedBox(height: 6),
            DropdownButtonFormField<int?>(
              initialValue: _sobreSeleccionadoId,
              isExpanded: true,
              dropdownColor: AppTheme.bgCard,
              style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm), borderSide: BorderSide(color: AppTheme.borderLight)),
              ),
              items: [
                const DropdownMenuItem<int?>(value: null, child: Text('No descontar de ningún sobre', overflow: TextOverflow.ellipsis)),
                ..._sobres.map((s) => DropdownMenuItem<int?>(
                  value: s.id,
                  child: Text('${s.nombre} (${formatCOP(s.disponible)})', overflow: TextOverflow.ellipsis),
                )),
              ],
              onChanged: (v) => setState(() => _sobreSeleccionadoId = v),
            ),
            const SizedBox(height: 16),
          ],
          // Botón pagar total
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                disabledBackgroundColor: AppTheme.bgCardWarm,
                disabledForegroundColor: AppTheme.textMuted,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
              ),
              onPressed: _isProcessing || _selectedCompraIds.isEmpty ? null : _pagarCuotasSeleccionadas,
              child: _isProcessing
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: AppTheme.onPrimary, strokeWidth: 2))
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          count == 0 ? 'Selecciona al menos una cuota' : 'Pagar $count cuotas (${formatCOP(_totalSeleccionado)})',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                        ),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}
