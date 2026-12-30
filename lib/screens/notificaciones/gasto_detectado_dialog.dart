import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../core/transaction_classifier.dart';
import '../../core/local_repository.dart';
import '../../core/pago_tarjeta.dart';
import '../../core/dao/cuentas_dao.dart';
import '../../core/notification_listener_channel.dart';
import '../../models/tarjeta_credito.dart';
import '../../providers/datos_version_provider.dart';

/// Bottom Sheet que aparece cuando se detecta una compra desde una notificacion.
/// Muestra los datos detectados y permite al usuario confirmar, editar o descartar.
class GastoDetectadoDialog extends ConsumerStatefulWidget {
  final Map<String, dynamic> rawData;
  final int pendingIndex;
  final ClassifiedTransaction classification;
  final VoidCallback onDone;

  const GastoDetectadoDialog({
    super.key,
    required this.rawData,
    required this.pendingIndex,
    required this.classification,
    required this.onDone,
  });

  @override
  ConsumerState<GastoDetectadoDialog> createState() => _GastoDetectadoDialogState();
}

class _GastoDetectadoDialogState extends ConsumerState<GastoDetectadoDialog> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _montoCtrl;
  late String _tipoSeleccionado; // 'credito' | 'simple' | 'ingreso' | 'pago_tarjeta'
  double _montoDetectado = 0; // con centavos; el campo los redondea
  bool _saving = false;
  List<Map<String, dynamic>> _tarjetas = [];
  TarjetaCredito? _tarjetaSeleccionada;
  List<Map<String, dynamic>> _cuentas = [];
  int? _cuentaId;
  Map<String, dynamic>? _parTransfer; // posible otra mitad de una transferencia propia
  bool _esTransfer = false;
  int? _origenPropio; // cuenta mía de la que salió este ingreso; null = vino de otra persona
  bool _repetidoAceptado = false;
  Map<String, dynamic>? _porIdentificar; // corrección de saldo por este mismo monto
  bool _identifica = true;
  Map<String, dynamic>? _duplicado; // mismo monto ya registrado hace poco (otra vía de aviso)

  @override
  void initState() {
    super.initState();
    final comercio = widget.rawData['comercio'] as String? ?? '';
    final texto = '${widget.rawData['titulo'] ?? ''} ${widget.rawData['cuerpo'] ?? ''}';
    var monto = (widget.rawData['monto'] as num?)?.toDouble() ?? 0.0;
    // Aviso sin parsear (abierto desde el historial): intentar leer el monto del texto
    if (monto <= 0) {
      final m = RegExp(r'(?:\$|COP\s*|te\s+envi[oó]\s+|te\s+enviaron\s+)\s*(\d[\d.,]*)', caseSensitive: false).firstMatch(texto);
      if (m != null) {
        var raw = m.group(1)!.replaceAll(RegExp(r'[.,]$'), '');
        final dec = RegExp(r'[.,](\d{1,2})$').firstMatch(raw);
        raw = dec != null
            ? '${raw.substring(0, dec.start).replaceAll(RegExp(r'[.,]'), '')}.${dec.group(1)}'
            : raw.replaceAll(RegExp(r'[.,]'), '');
        monto = double.tryParse(raw) ?? 0.0;
      }
    }
    final esPagoTarjeta = widget.classification.route == TransactionRoute.cardPayment;
    // Avisos guardados antes de corregir el lector: «$1.000,50. En» quedó en 100.050.
    if (esPagoTarjeta) monto = PagoTarjeta.leerMonto(texto) ?? monto;
    _montoDetectado = monto;
    final esIngresoPorTexto = RegExp(r'recibiste|te\s+envi[oó]\b|te\s+enviaron|llegó dinero|abono|consignaci', caseSensitive: false).hasMatch(texto);
    _tipoSeleccionado = esPagoTarjeta
        ? 'pago_tarjeta'
        : widget.classification.route == TransactionRoute.creditCard
        ? 'credito'
        : (widget.classification.route == TransactionRoute.income || esIngresoPorTexto)
            ? 'ingreso'
            : 'simple';

    _descCtrl  = TextEditingController(text: comercio.isNotEmpty ? comercio : (_tipoSeleccionado == 'ingreso' ? 'Ingreso detectado' : 'Compra detectada'));
    _montoCtrl = TextEditingController(text: monto.toStringAsFixed(0));
    _tarjetaSeleccionada = widget.classification.tarjetaMatch;

    if (_usaTarjeta) _loadTarjetas();
    _loadCuentas();
  }

  bool get _esPagoTarjeta => _tipoSeleccionado == 'pago_tarjeta';
  /// Sin la salida detectada en otra cuenta, solo el usuario sabe si el dinero era suyo.
  bool get _preguntaOrigen =>
      _tipoSeleccionado == 'ingreso' && _parTransfer == null && _cuentas.length > 1 && !_identificando;
  bool get _identificando => _porIdentificar != null && _identifica && _tipoSeleccionado != 'credito';
  bool get _desdeCuentaPropia => _preguntaOrigen && _origenPropio != null && _cuentaId != null;
  bool get _usaTarjeta => _tipoSeleccionado == 'credito' || _esPagoTarjeta;

  Future<void> _loadCuentas() async {
    try {
      final cuentas = await CuentasDao.cuentasConSaldo();
      final sugerida = await CuentasDao.cuentaPorPaquete(widget.rawData['package_name'] as String?);
      if (!mounted) return;
      setState(() {
        _cuentas = cuentas;
        _cuentaId = sugerida ?? (cuentas.isNotEmpty ? cuentas.first['id'] as int : null);
      });
      await _buscarPar();
    } catch (_) {}
  }

  /// Si hace poco salió (o entró) la misma plata en otra de mis cuentas, es probable
  /// que sea una transferencia entre mis cuentas, no un gasto ni un ingreso real.
  Future<void> _buscarPar() async {
    if (_tipoSeleccionado == 'credito') return;
    final monto = double.tryParse(_montoCtrl.text.replaceAll(',', '').replaceAll('.', '')) ?? 0;
    if (monto <= 0) return;
    final corregido = await CuentasDao.buscarSinIdentificar(
        cuentaId: _cuentaId, entrada: _tipoSeleccionado == 'ingreso', monto: monto);
    if (!mounted) return;
    setState(() => _porIdentificar = corregido);
    if (_esPagoTarjeta) return;
    final par = await CuentasDao.buscarParTransferencia(
      nuevoEsIngreso: _tipoSeleccionado == 'ingreso', monto: monto, cuentaNuevaId: _cuentaId);
    if (!mounted) return;
    setState(() {
      _parTransfer = par;
      _esTransfer = par != null;
    });
    if (par == null) {
      final dup = await _buscarRepetido(monto);
      if (mounted) setState(() => _duplicado = dup);
    } else if (_duplicado != null) {
      setState(() => _duplicado = null);
    }
  }

  Future<Map<String, dynamic>?> _buscarRepetido(double monto) async {
    final esIngreso = _tipoSeleccionado == 'ingreso';
    return await CuentasDao.buscarDuplicadoAuto(esIngreso: esIngreso, monto: monto) ??
        await CuentasDao.buscarTransferenciaHecha(cuentaId: _cuentaId, entrada: esIngreso, monto: monto);
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _montoCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTarjetas() async {
    final result = await LocalRepository.instance.getTarjetas();
    if (mounted) {
      setState(() {
        _tarjetas = List<Map<String, dynamic>>.from(result['data'] ?? []);
        // Seleccionar la tarjeta detectada si la hay
        if (_tarjetaSeleccionada != null) {
                  // ya esta seleccionada desde classification
        } else if (_tarjetas.isNotEmpty && !_esPagoTarjeta) {
          _tarjetaSeleccionada = TarjetaCredito.fromMap(_tarjetas.first);
        }
      });
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final monto = double.tryParse(_montoCtrl.text.replaceAll(',', '').replaceAll('.', '')) ?? 0.0;
    if (monto <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ingresa un monto valido'), backgroundColor: AppTheme.colorGastos),
      );
      return;
    }

    if (_esPagoTarjeta) return _savePagoTarjeta(monto);

    setState(() => _saving = true);
    try {
      // Un posible repetido exige un segundo toque: antes el aviso se podía pasar
      // por alto y la misma compra quedaba guardada dos veces.
      if (!_repetidoAceptado && !_identificando && !(_esTransfer && _parTransfer != null)) {
        final dup = await _buscarRepetido(monto);
        if (!mounted) return;
        if (dup != null) {
          setState(() {
            _duplicado = dup;
            _repetidoAceptado = true;
          });
          return;
        }
      }
      final esEntrada = _tipoSeleccionado == 'ingreso';
      if (_identificando) {
        // El saldo ya se corrigió: solo falta decir qué fue.
        await CuentasDao.identificar(
          _porIdentificar!['id'] as int,
          entrada: esEntrada,
          nombre: _descCtrl.text.trim(),
          categoriaId: esEntrada ? 1 : TransactionClassifier.suggestCategoryId(_descCtrl.text),
          notas: 'Auto-detectado · ${widget.rawData['app_label'] ?? ''}',
        );
      } else if (_esTransfer && _parTransfer != null && _cuentaId != null && _tipoSeleccionado != 'credito') {
        // Transferencia entre mis cuentas: mueve saldo, no cuenta como ingreso ni gasto.
        await CuentasDao.convertirEnTransferencia(
          previo: _parTransfer!, cuentaNuevaId: _cuentaId!, nuevoEsIngreso: esEntrada, monto: monto,
          descripcion: 'Transferencia ${esEntrada ? 'desde' : 'hacia'} ${_parTransfer!['cuenta_nombre']}');
      } else if (_desdeCuentaPropia) {
        await CuentasDao.transferir(_origenPropio!, _cuentaId!, monto, nota: 'Transferencia entre mis cuentas');
      } else if (_tipoSeleccionado == 'ingreso') {
        final now = DateTime.now();
        final mesActualStr = mesActual();
        final ingresoId = await LocalRepository.instance.createIngreso({
          'categoria_id':   1,
          'descripcion':    _descCtrl.text.trim(),
          'monto':          monto,
          'es_fijo':        0,
          'fecha':          "${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}",
          'mes_referencia': mesActualStr,
          'notas':          'Auto-detectado · ${widget.rawData['app_label'] ?? ''}',
        });
        if (_cuentaId != null) {
          await CuentasDao.registrarMovimiento(cuentaId: _cuentaId!, tipo: CuentasDao.ingreso, monto: monto,
            descripcion: _descCtrl.text.trim(), origen: 'notificacion', refTabla: 'ingresos', refId: ingresoId);
        }
      } else if (_tipoSeleccionado == 'credito' && _tarjetaSeleccionada != null) {
        // Crear como gasto_fijo simple en el mes actual (compra rapida, sin amortizacion)
        // Nota: el usuario puede luego ir a Tarjetas y registrar la amortizacion completa si lo desea
        final mesActualStr = mesActual();
        await LocalRepository.instance.createGastoFijo({
          'categoria_id':   TransactionClassifier.suggestCategoryId(_descCtrl.text),
          'nombre':         _descCtrl.text.trim(),
          'monto':          monto,
          'dia_pago':       _tarjetaSeleccionada!.fechaPago,
          'notas':          'Auto-detectado · TC ${_tarjetaSeleccionada!.banco}',
          'es_fijo':        0,
          'mes_referencia': mesActualStr,
        });
      } else {
        // Gasto simple
        final mesActualStr = mesActual();
        final gastoId = await LocalRepository.instance.createGastoFijo({
          'categoria_id':   TransactionClassifier.suggestCategoryId(_descCtrl.text),
          'nombre':         _descCtrl.text.trim(),
          'monto':          monto,
          'dia_pago':       DateTime.now().day,
          'notas':          'Auto-detectado · ${widget.rawData['app_label'] ?? ''}',
          'es_fijo':        0,
          'mes_referencia': mesActualStr,
        });
        if (_cuentaId != null) {
          await CuentasDao.registrarMovimiento(cuentaId: _cuentaId!, tipo: CuentasDao.gasto, monto: monto,
            descripcion: _descCtrl.text.trim(), origen: 'notificacion', refTabla: 'gastos_fijos', refId: gastoId);
        }
      }

      if (widget.pendingIndex >= 0) {
        await NotificationListenerChannel.instance.dismissPendingTransaction(widget.pendingIndex);
      }

      if (mounted) {
        // Sin esto las pantallas abiertas seguían mostrando los datos de antes.
        ref.refrescarDatos();
        Navigator.of(context, rootNavigator: true).pop();
        widget.onDone();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((_esTransfer && _parTransfer != null) || _desdeCuentaPropia ? 'Transferencia entre tus cuentas registrada' : (_tipoSeleccionado == 'ingreso' ? 'Ingreso registrado correctamente' : 'Gasto registrado correctamente')),
            backgroundColor: AppTheme.colorAlDia,
          ),
        );
      }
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

  Future<void> _savePagoTarjeta(double escrito) async {
    void avisar(String texto, Color color) =>
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto), backgroundColor: color));
    final tarjeta = _tarjetaSeleccionada;
    if (tarjeta == null) return avisar('Elige la tarjeta que pagaste', AppTheme.colorGastos);
    // Si no se editó el campo, vale el monto exacto del aviso.
    final monto = (escrito - _montoDetectado).abs() < 1 ? _montoDetectado : escrito;
    setState(() => _saving = true);
    try {
      // El mismo pago avisado por otra vía pudo quedar guardado como gasto.
      final previo = await CuentasDao.buscarDuplicadoAuto(esIngreso: false, monto: monto);
      final res = await LocalRepository.instance.registrarPagoTarjeta(
        tarjetaId: tarjeta.id,
        monto: monto,
        cuentaId: _cuentaId,
        reemplazaGastoId: (previo ?? (_identificando ? _porIdentificar : null))?['id'] as int?,
      );
      if (!mounted) return;
      if (res['ok'] != true) return avisar('${res['error']}', AppTheme.colorGastos);
      if (widget.pendingIndex >= 0) {
        await NotificationListenerChannel.instance.dismissPendingTransaction(widget.pendingIndex);
      }
      if (!mounted) return;
      ref.refrescarDatos();
      avisar('Pago de ${tarjeta.nombreTarjeta} registrado', AppTheme.colorAlDia);
      Navigator.of(context, rootNavigator: true).pop();
      widget.onDone();
    } catch (e) {
      if (mounted) avisar('Error: $e', AppTheme.colorGastos);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _discard() async {
    if (widget.pendingIndex >= 0) {
      await NotificationListenerChannel.instance.dismissPendingTransaction(widget.pendingIndex);
    }
    if (mounted) {
      Navigator.of(context, rootNavigator: true).pop();
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final appLabel    = widget.rawData['app_label']    as String? ?? 'App';
    final tsLabel     = widget.rawData['timestamp']     as String? ?? '';
    final tipoTarjeta = widget.rawData['tipo_tarjeta']  as String? ?? '';

    return Material(
      type: MaterialType.transparency,
      child: Container(
      padding: EdgeInsets.only(
        left: 24, right: 24, top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet)),
      ),
      child: Material(type: MaterialType.transparency, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.primary.withAlpha(20),
                  borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                ),
                child: Icon(Icons.notifications_active_rounded, color: AppTheme.primary, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_esPagoTarjeta ? 'Pago de tarjeta detectado' : _tipoSeleccionado == 'ingreso' ? 'Ingreso detectado 💰' : 'Compra detectada', style: TextStyle(
                      color: AppTheme.textPrimary, fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('Desde $appLabel · ${tsLabel.length > 10 ? tsLabel.substring(0, 16) : tsLabel}',
                        style: TextStyle(color: AppTheme.textMuted, fontSize: 11)),
                  ],
                ),
              ),
              IconButton(
                icon: Icon(Icons.close, color: AppTheme.textMuted, size: 20),
                onPressed: _discard,
              ),
            ],
          ),
          const SizedBox(height: 4),
          // Badge tipo
          if (tipoTarjeta.isNotEmpty && !_esPagoTarjeta)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: tipoTarjeta == 'ingreso'
                    ? AppTheme.colorIngresos.withAlpha(20)
                    : tipoTarjeta.contains('credito')
                        ? AppTheme.primary.withAlpha(20)
                        : AppTheme.colorAlDia.withAlpha(20),
                borderRadius: BorderRadius.circular(AppTheme.radiusLg),
              ),
              child: Text(
                tipoTarjeta == 'ingreso' ? 'Ingreso 💰'
                    : tipoTarjeta == 'credito' ? 'Tarjeta de credito'
                    : tipoTarjeta == 'credito_avance' ? 'Avance de efectivo'
                    : tipoTarjeta == 'debito' ? 'Debito'
                    : 'Tipo desconocido',
                style: TextStyle(
                  fontSize: 11, fontWeight: FontWeight.w600,
                  color: tipoTarjeta == 'ingreso'
                      ? AppTheme.colorIngresos
                      : tipoTarjeta.contains('credito') ? AppTheme.primary : AppTheme.colorAlDia,
                ),
              ),
            ),

          const SizedBox(height: 20),
          Divider(color: AppTheme.borderLight),
          const SizedBox(height: 16),

          // Monto grande
          Center(
            child: Text(
              formatCOP(double.tryParse(_montoCtrl.text.replaceAll(',', '').replaceAll('.', '')) ?? 0),
              style: TextStyle(
                color: AppTheme.negColor, fontSize: 32, fontWeight: FontWeight.w900,
              ),
            ),
          ),
          const SizedBox(height: 20),

          // Campo descripcion
          if (!_esPagoTarjeta) ...[
          TextFormField(
            controller: _descCtrl,
            style: TextStyle(color: AppTheme.textPrimary),
            decoration: const InputDecoration(
              labelText: 'Descripcion',
              prefixIcon: Icon(Icons.edit_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 12),
          ],

          // Campo monto
          TextFormField(
            controller: _montoCtrl,
            keyboardType: TextInputType.number,
            style: TextStyle(color: AppTheme.textPrimary),
            decoration: const InputDecoration(
              labelText: 'Monto',
              prefixIcon: Icon(Icons.attach_money_rounded, size: 18),
            ),
          ),
          const SizedBox(height: 12),

          // Tipo de registro
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor,
              borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Registrar como:', style: TextStyle(
                  color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _TipoChip(
                      label: 'Gasto simple',
                      icon: Icons.receipt_long_rounded,
                      selected: _tipoSeleccionado == 'simple',
                      onTap: () { setState(() => _tipoSeleccionado = 'simple'); _buscarPar(); },
                    ),
                    _TipoChip(
                      label: 'Compra con tarjeta',
                      icon: Icons.credit_card_rounded,
                      selected: _tipoSeleccionado == 'credito',
                      onTap: () {
                        setState(() => _tipoSeleccionado = 'credito');
                        if (_tarjetas.isEmpty) _loadTarjetas();
                      },
                    ),
                    _TipoChip(
                      label: 'Pago de tarjeta',
                      icon: Icons.price_check_rounded,
                      selected: _esPagoTarjeta,
                      onTap: () {
                        setState(() {
                          _tipoSeleccionado = 'pago_tarjeta';
                          _parTransfer = null;
                          _duplicado = null;
                        });
                        if (_tarjetas.isEmpty) _loadTarjetas();
                        _buscarPar();
                      },
                    ),
                    _TipoChip(
                      label: 'Ingreso',
                      icon: Icons.savings_rounded,
                      selected: _tipoSeleccionado == 'ingreso',
                      onTap: () { setState(() => _tipoSeleccionado = 'ingreso'); _buscarPar(); },
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Cuenta de dinero afectada (debito, efectivo, ingresos)
          if (_tipoSeleccionado != 'credito' && _cuentas.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _cuentaId,
              dropdownColor: AppTheme.bgCard,
              decoration: InputDecoration(labelText: _tipoSeleccionado == 'ingreso' ? 'Entró a la cuenta' : 'Se pagó desde la cuenta'),
              style: TextStyle(color: AppTheme.textPrimary),
              items: _cuentas.map((c) => DropdownMenuItem<int>(value: c['id'] as int, child: Text('${c['nombre']}'))).toList(),
              onChanged: (id) {
                setState(() {
                  _cuentaId = id;
                  if (_origenPropio == id) _origenPropio = null;
                });
                _buscarPar();
              },
            ),
            if (_preguntaOrigen) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<int?>(
                key: ValueKey('origen-$_cuentaId'),
                initialValue: _origenPropio,
                isExpanded: true,
                dropdownColor: AppTheme.bgCard,
                decoration: InputDecoration(
                  labelText: '¿De dónde vino?',
                  helperText: _desdeCuentaPropia ? 'Mueve saldo entre tus cuentas; no cuenta como ingreso.' : null,
                  helperMaxLines: 2,
                ),
                style: TextStyle(color: AppTheme.textPrimary),
                items: [
                  const DropdownMenuItem<int?>(value: null, child: Text('De otra persona o empresa')),
                  for (final c in _cuentas)
                    if (c['id'] != _cuentaId)
                      DropdownMenuItem<int?>(value: c['id'] as int, child: Text('De mi cuenta ${c['nombre']}')),
                ],
                onChanged: (id) => setState(() => _origenPropio = id),
              ),
            ],
            if (_porIdentificar != null)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _identifica,
                onChanged: (v) => setState(() => _identifica = v),
                title: Text('Es la corrección de saldo del ${'${_porIdentificar!['fecha']}'.substring(0, 10)}'),
                subtitle: const Text('Reemplaza el «Sin identificar» por este mismo monto. El saldo no cambia.'),
              ),
            if (_parTransfer != null && !_identificando)
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _esTransfer,
                onChanged: (v) => setState(() => _esTransfer = v),
                title: Text(_tipoSeleccionado == 'ingreso'
                    ? 'Es una transferencia desde ${_parTransfer!['cuenta_nombre']}'
                    : 'Es una transferencia hacia ${_parTransfer!['cuenta_nombre']}'),
                subtitle: const Text('Mueve saldo entre tus cuentas; no cuenta como ingreso ni gasto.'),
              ),
          ],

          // Selector de tarjeta (si aplica)
          if (_usaTarjeta && _tarjetas.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _tarjetaSeleccionada?.id,
              dropdownColor: AppTheme.bgCard,
              decoration: const InputDecoration(labelText: 'Tarjeta'),
              style: TextStyle(color: AppTheme.textPrimary),
              items: _tarjetas.map((t) => DropdownMenuItem<int>(
                value: t['id'] as int,
                child: Text('${t['banco']} · ${t['nombre_tarjeta']}'),
              )).toList(),
              onChanged: (id) {
                final match = _tarjetas.where((t) => t['id'] == id).toList();
                if (match.isNotEmpty) {
                  setState(() => _tarjetaSeleccionada = TarjetaCredito.fromMap(match.first));
                }
              },
            ),
            if (_esPagoTarjeta) ...[
              const SizedBox(height: 8),
              Text('Descuenta el dinero de la cuenta y marca las cuotas pagadas. No cuenta como gasto nuevo.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
            ],
          ],

          if (_duplicado != null && !_identificando) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.warnColor.withAlpha(30),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppTheme.warnColor.withAlpha(110)),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('¿Ya lo registraste?', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
                const SizedBox(height: 4),
                Text('Hace poco guardaste «${_duplicado!['nombre']}» por ${formatCOP((_duplicado!['monto'] as num).toDouble())} '
                    '(${(_duplicado!['notas'] as String? ?? '').replaceFirst('Auto-detectado · ', '')}). '
                    'Puede ser el mismo movimiento avisado por otra vía.',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary)),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _saving ? null : _discard,
                    child: const Text('Es el mismo, descartar'),
                  ),
                ),
              ]),
            ),
          ],

          const SizedBox(height: 24),

          // Botones
          Row(
            children: [
              Expanded(
                flex: 4,
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                  ),
                  onPressed: _saving ? null : _discard,
                  child: const FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Descartar', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 6,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 14),
                  ),
                  onPressed: _saving ? null : _save,
                  child: _saving
                      ? SizedBox(height: 20, width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary))
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(_esPagoTarjeta ? 'Registrar pago' : _repetidoAceptado ? 'Guardar igualmente' : _desdeCuentaPropia ? 'Guardar transferencia' : _tipoSeleccionado == 'ingreso' ? 'Guardar ingreso' : 'Guardar gasto', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                        ),
                ),
              ),
            ],
          ),
        ],
      ))),
    ));
  }
}

class _TipoChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _TipoChip({required this.label, required this.icon, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppTheme.primary.withAlpha(20) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          border: Border.all(
            color: selected ? AppTheme.primary : AppTheme.borderLight,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: selected ? AppTheme.primary : AppTheme.textMuted),
            const SizedBox(width: 4),
            Text(label,
              style: TextStyle(
                fontSize: 11, fontWeight: FontWeight.w600,
                color: selected ? AppTheme.primary : AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
