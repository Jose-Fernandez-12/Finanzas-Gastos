import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../providers/datos_version_provider.dart';
import '../../core/theme.dart';
import '../../core/formatters.dart';
import '../../core/amortization_calculator.dart';
import '../../core/dao/cuentas_dao.dart';
import '../../core/local_repository.dart';
import '../../providers/presupuesto_provider.dart';

class ModalAnticiparCuotas extends ConsumerStatefulWidget {
  final Map<String, dynamic> compra;
  final int tarjetaId;
  final String nombreTarjeta;
  final Color tarjetaColor;
  final VoidCallback onCompletado;

  const ModalAnticiparCuotas({
    super.key,
    required this.compra,
    required this.tarjetaId,
    required this.nombreTarjeta,
    required this.tarjetaColor,
    required this.onCompletado,
  });

  @override
  ConsumerState<ModalAnticiparCuotas> createState() => _ModalAnticiparCuotasState();
}

class _ModalAnticiparCuotasState extends ConsumerState<ModalAnticiparCuotas> {
  late List<Map<String, dynamic>> _cuotasPendientes;
  int _cantidadSeleccionada = 1;
  bool _modoMontoLibre = false;
  final TextEditingController _montoLibreController = TextEditingController();
  double _montoLibre = 0.0;

  int? _sobreSeleccionadoId;
  List<Sobre> _sobres = [];
  int? _cuentaSeleccionadaId;
  List<Map<String, dynamic>> _cuentas = [];
  bool _loadingSobres = true;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    final todasCuotas = (widget.compra['cuotas'] as List<dynamic>?) ?? [];
    _cuotasPendientes = todasCuotas
        .where((c) => (c['estado'] as String?)?.toUpperCase() == 'PENDIENTE')
        .map((c) => Map<String, dynamic>.from(c as Map))
        .toList();

    _cuotasPendientes.sort((a, b) => ((a['numero_cuota'] as int?) ?? 0).compareTo((b['numero_cuota'] as int?) ?? 0));
    _cantidadSeleccionada = _cuotasPendientes.isNotEmpty ? 1 : 0;
    
    _montoLibreController.addListener(() {
      final clean = _montoLibreController.text.replaceAll(RegExp(r'[^0-9]'), '');
      final val = double.tryParse(clean) ?? 0.0;
      if (val != _montoLibre) {
        setState(() => _montoLibre = val);
      }
    });

    _cargarSobres();
  }

  @override
  void dispose() {
    _montoLibreController.dispose();
    super.dispose();
  }

  Future<void> _cargarSobres() async {
    final mes = mesActual();
    try {
      final sobres = await SobresRepository.obtenerSobresDelMes(mes);
      final cuentas = await CuentasDao.cuentasConSaldo();
      if (mounted) {
        setState(() {
          _sobres = sobres;
          _cuentas = cuentas;
          _loadingSobres = false;
          for (var s in sobres) {
            final n = s.nombre.toLowerCase();
            if (n.contains('deuda') || n.contains('tarjeta') || n.contains('crédito') || n.contains('credito')) {
              _sobreSeleccionadoId = s.id;
              break;
            }
          }
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSobres = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cuotasPendientes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: AppTheme.bgCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.check_circle_outline_rounded, color: AppTheme.colorIngresos, size: 48),
            const SizedBox(height: 12),
            Text(
              '¡Compra 100% al día!',
              style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 18),
            ),
            const SizedBox(height: 8),
            Text(
              'No hay cuotas pendientes para esta compra.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cerrar'),
            ),
          ],
        ),
      );
    }

    final calculoCuotas = AmortizationCalculator.calcularAhorroAnticipo(_cuotasPendientes, _cantidadSeleccionada);
    final calculoLibre = AmortizationCalculator.simularAbonoCascadaTarjeta(
      cuotasPendientes: _cuotasPendientes,
      montoAbono: _montoLibre,
    );

    final capitalPagar = _modoMontoLibre
        ? (calculoLibre['capitalAmortizado'] as double)
        : (calculoCuotas['capitalTotal'] as double);
    final interesAhorrado = _modoMontoLibre
        ? (calculoLibre['interesAhorrado'] as double)
        : (calculoCuotas['interesAhorrado'] as double);
    final totalOriginal = calculoCuotas['totalOriginal'] as double;
    final saldoActual = (widget.compra['saldo_capital'] as num?)?.toDouble() ?? 0.0;
    final nuevoSaldo = max(0.0, saldoActual - (_modoMontoLibre ? _montoLibre : capitalPagar));
    final maxCuotas = _cuotasPendientes.length;

    return Container(
      padding: EdgeInsets.fromLTRB(20, 16, 20, MediaQuery.of(context).viewInsets.bottom + 24),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle superior
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Encabezado
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.colorIngresos.withAlpha(25),
                    borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                  ),
                  child: Icon(Icons.flash_on_rounded, color: AppTheme.colorIngresos, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Anticipar cuotas',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 18),
                      ),
                      Text(
                        'Ahorra intereses futuros y libera cupo',
                        style: TextStyle(color: AppTheme.textSecondary.withAlpha(200), fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close_rounded, color: AppTheme.textSecondary),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // Resumen de la compra
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusCc),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Row(
                children: [
                  Container(
                    width: 4,
                    height: 38,
                    decoration: BoxDecoration(
                      color: widget.tarjetaColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.compra['descripcion'] as String? ?? 'Compra',
                          style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.nombreTarjeta} · Saldo: ${formatCOP(saldoActual)}',
                          style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withAlpha(25),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                    child: Text(
                      '$maxCuotas pendientes',
                      style: TextStyle(color: AppTheme.primaryTexto, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Selector de Modo (Por Cuotas vs Por Monto Libre)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppTheme.surfaceColor,
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _modoMontoLibre = false),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: !_modoMontoLibre ? AppTheme.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        child: Center(
                          child: Text(
                            'Por cuotas',
                            style: TextStyle(
                              color: !_modoMontoLibre ? AppTheme.onPrimary : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _modoMontoLibre = true),
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: _modoMontoLibre ? AppTheme.primary : Colors.transparent,
                          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                        ),
                        child: Center(
                          child: Text(
                            'Monto libre (\$)',
                            style: TextStyle(
                              color: _modoMontoLibre ? AppTheme.onPrimary : AppTheme.textSecondary,
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            if (!_modoMontoLibre) ...[
              // Selector de Cuotas
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '¿Cuántas cuotas deseas adelantar?',
                    style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  Text(
                    '$_cantidadSeleccionada de $maxCuotas',
                    style: AppTheme.monoStyle(color: AppTheme.primaryTexto, fontWeight: FontWeight.w800, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Controles de selección de cuotas
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor,
                  borderRadius: BorderRadius.circular(AppTheme.radiusCc),
                  border: Border.all(color: AppTheme.borderLight),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.remove_circle_outline_rounded, color: AppTheme.primary, size: 28),
                      onPressed: _cantidadSeleccionada > 1
                          ? () => setState(() => _cantidadSeleccionada--)
                          : null,
                    ),
                    Expanded(
                      child: SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: AppTheme.primary,
                          inactiveTrackColor: AppTheme.borderLight,
                          thumbColor: AppTheme.primary,
                          overlayColor: AppTheme.primary.withAlpha(40),
                          trackHeight: 4,
                        ),
                        child: Slider(
                          value: _cantidadSeleccionada.toDouble(),
                          min: 1,
                          max: maxCuotas.toDouble(),
                          divisions: maxCuotas > 1 ? maxCuotas - 1 : 1,
                          onChanged: (val) => setState(() => _cantidadSeleccionada = val.round()),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: Icon(Icons.add_circle_outline_rounded, color: AppTheme.primary, size: 28),
                      onPressed: _cantidadSeleccionada < maxCuotas
                          ? () => setState(() => _cantidadSeleccionada++)
                          : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Botones de acceso rápido
              Row(
                children: [
                  _buildQuickButton(
                    label: '1 cuota',
                    isSelected: _cantidadSeleccionada == 1,
                    onTap: () => setState(() => _cantidadSeleccionada = 1),
                  ),
                  const SizedBox(width: 8),
                  if (maxCuotas > 2) ...[
                    _buildQuickButton(
                      label: '${(maxCuotas / 2).ceil()} cuotas (Mitad)',
                      isSelected: _cantidadSeleccionada == (maxCuotas / 2).ceil(),
                      onTap: () => setState(() => _cantidadSeleccionada = (maxCuotas / 2).ceil()),
                    ),
                    const SizedBox(width: 8),
                  ],
                  _buildQuickButton(
                    label: 'Todas ($maxCuotas)',
                    isSelected: _cantidadSeleccionada == maxCuotas,
                    onTap: () => setState(() => _cantidadSeleccionada = maxCuotas),
                  ),
                ],
              ),
            ] else ...[
              // Input monto libre para esta compra
              Text(
                'Monto en pesos a abonar a esta compra:',
                style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w700, fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _montoLibreController,
                keyboardType: TextInputType.number,
                style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 22),
                decoration: InputDecoration(
                  prefixText: '\$ ',
                  prefixStyle: AppTheme.monoStyle(color: AppTheme.primary, fontWeight: FontWeight.w900, fontSize: 22),
                  hintText: '0',
                  hintStyle: AppTheme.monoStyle(color: AppTheme.textMuted, fontWeight: FontWeight.w900, fontSize: 22),
                  filled: true,
                  fillColor: AppTheme.surfaceColor,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc), borderSide: BorderSide(color: AppTheme.borderLight)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc), borderSide: BorderSide(color: AppTheme.borderLight)),
                  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc), borderSide: BorderSide(color: AppTheme.primary, width: 2)),
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _buildQuickButton(
                    label: 'Saldar compra (${formatCOP(saldoActual)})',
                    isSelected: _montoLibre == saldoActual,
                    onTap: () => setState(() {
                      _montoLibre = saldoActual;
                      _montoLibreController.text = saldoActual.toInt().toString();
                    }),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 20),

            // Card de Beneficio y Ahorro en Intereses (Estilo Nu / Rappi)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: interesAhorrado > 0
                      ? [AppTheme.posSoft, AppTheme.posSoft]
                      : [AppTheme.surfaceColor, AppTheme.surfaceColor],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(AppTheme.radiusCc),
                border: Border.all(
                  color: interesAhorrado > 0 ? AppTheme.posColor.withAlpha(100) : AppTheme.borderLight,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (interesAhorrado > 0) ...[
                    Row(
                      children: [
                        Icon(Icons.savings_rounded, color: AppTheme.posColor, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          'Ahorro en intereses: ${formatCOP(interesAhorrado)}',
                          style: TextStyle(
                            color: AppTheme.posColor,
                            fontWeight: FontWeight.w800,
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Divider(color: AppTheme.borderLight, height: 1),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Total programado sin anticipo:', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                      Text(
                        formatCOP(totalOriginal),
                        style: TextStyle(
                          color: AppTheme.textSecondary,
                          fontSize: 12,
                          decoration: interesAhorrado > 0 ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),
                  if (interesAhorrado > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Descuento de intereses futuros:', style: TextStyle(color: AppTheme.posColor, fontSize: 12)),
                        Text('- ${formatCOP(interesAhorrado)}', style: TextStyle(color: AppTheme.posColor, fontWeight: FontWeight.w700, fontSize: 12)),
                      ],
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total a pagar hoy (Capital):',
                        style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      Text(
                        formatCOP(capitalPagar),
                        style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w900, fontSize: 18),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Beneficios inmediatos
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.surfaceColor.withAlpha(120),
                borderRadius: BorderRadius.circular(AppTheme.radiusMd),
              ),
              child: Row(
                children: [
                  Icon(Icons.credit_card_rounded, color: AppTheme.primary, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Liberas ${formatCOP(capitalPagar)} de cupo en tu tarjeta de inmediato. Tu nuevo saldo será ${formatCOP(nuevoSaldo)}.',
                      style: TextStyle(color: AppTheme.textSecondary, fontSize: 11),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // Selector de Cuenta (Opcional)
            if (_cuentas.isNotEmpty) ...[
              Text(
                '¿De qué cuenta sale? (opcional):',
                style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int?>(
                initialValue: _cuentaSeleccionadaId,
                isExpanded: true,
                dropdownColor: AppTheme.surfaceColor,
                style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                decoration: InputDecoration(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  fillColor: AppTheme.surfaceColor,
                  filled: true,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.borderLight)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.borderLight)),
                ),
                items: [
                  const DropdownMenuItem<int?>(
                    value: null,
                    child: Text('Sin cuenta (no mover saldo)', overflow: TextOverflow.ellipsis),
                  ),
                  ..._cuentas.map((c) => DropdownMenuItem<int?>(
                        value: c['id'] as int,
                        child: Text(
                          '${c['nombre']} (${formatCOP((c['saldo'] as num).toDouble())})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      )),
                ],
                onChanged: (v) => setState(() => _cuentaSeleccionadaId = v),
              ),
              const SizedBox(height: 16),
            ],

            // Selector de Sobre (Opcional)
            Text(
              'Descontar de un sobre de presupuesto (opcional):',
              style: TextStyle(color: AppTheme.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            _loadingSobres
                ? const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator(strokeWidth: 2)))
                : DropdownButtonFormField<int?>(
                    initialValue: _sobreSeleccionadoId,
                    isExpanded: true,
                    dropdownColor: AppTheme.surfaceColor,
                    style: TextStyle(color: AppTheme.textPrimary, fontSize: 13),
                    decoration: InputDecoration(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      fillColor: AppTheme.surfaceColor,
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.borderLight)),
                      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.borderLight)),
                    ),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('No descontar de ningún sobre', overflow: TextOverflow.ellipsis),
                      ),
                      ..._sobres.where((s) => s.id != null).map((s) => DropdownMenuItem<int?>(
                            value: s.id,
                            child: Text('${s.nombre} (Disponible: ${formatCOP(s.disponible)})', overflow: TextOverflow.ellipsis),
                          )),
                    ],
                    onChanged: (v) => setState(() => _sobreSeleccionadoId = v),
                  ),
            const SizedBox(height: 24),

            // Botón de Confirmación
            SizedBox(
              width: double.infinity,
              height: 52,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc)),
                  elevation: 0,
                ),
                onPressed: _processing ? null : () => _confirmarAnticipo(capitalPagar, interesAhorrado),
                child: _processing
                    ? SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary))
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.payments_rounded, color: AppTheme.onPrimary, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            interesAhorrado > 0
                                ? 'PAGAR ${formatCOP(capitalPagar)} (Ahorras ${formatCOP(interesAhorrado)})'
                                : 'PAGAR ${formatCOP(capitalPagar)}',
                            style: TextStyle(color: AppTheme.onPrimary, fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildQuickButton({required String label, required bool isSelected, required VoidCallback onTap}) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppTheme.primary : AppTheme.surfaceColor,
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            border: Border.all(color: isSelected ? AppTheme.primary : AppTheme.borderLight),
          ),
          child: Center(
            child: Text(
              label,
              style: TextStyle(
                color: isSelected ? AppTheme.onPrimary : AppTheme.textSecondary,
                fontSize: 11,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _confirmarAnticipo(double montoCapital, double ahorro) async {
    setState(() => _processing = true);
    try {
      final Map<String, dynamic> res;
      if (_modoMontoLibre) {
        res = await LocalRepository.instance.abonarACompra(
          tarjetaId: widget.tarjetaId,
          compraId: widget.compra['id'] as int,
          monto: _montoLibre,
          sobreId: _sobreSeleccionadoId,
          cuentaId: _cuentaSeleccionadaId,
        );
      } else {
        res = await LocalRepository.instance.anticiparCuotas(
          tarjetaId: widget.tarjetaId,
          compraId: widget.compra['id'] as int,
          cantidadCuotas: _cantidadSeleccionada,
          sobreId: _sobreSeleccionadoId,
          cuentaId: _cuentaSeleccionadaId,
        );
      }

      if (res['ok'] == true) {
        if (mounted) {
          ref.refrescarDatos();

          Navigator.pop(context);
          widget.onCompletado();

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: AppTheme.posColor,
              content: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppTheme.posColor),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      ahorro > 0
                          ? '¡Anticipo exitoso! Pagaste ${formatCOP(montoCapital)} y ahorraste ${formatCOP(ahorro)} en intereses.'
                          : '¡Anticipo exitoso! Se abonaron ${formatCOP(montoCapital)} a la compra.',
                      style: TextStyle(color: AppTheme.bgCard, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(res['error']?.toString() ?? 'Error al procesar el anticipo'),
              backgroundColor: AppTheme.colorGastos,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error inesperado: $e'),
            backgroundColor: AppTheme.colorGastos,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _processing = false);
    }
  }
}
