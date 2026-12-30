import 'package:flutter/material.dart';

import '../../core/balance_mes.dart';
import '../../core/dao/cuentas_dao.dart';
import '../../core/formatters.dart';
import '../../core/theme.dart';
import '../../widgets/modal_g.dart';

/// Corrige el saldo de [cuenta] y registra a qué se debe la diferencia.
/// Devuelve true si se guardó.
Future<bool> mostrarCorregirSaldo(BuildContext context, Map<String, dynamic> cuenta) => _abrir(context, cuenta, null);

/// Aclara una corrección antigua, que cambió el saldo sin decir por qué.
Future<bool> mostrarClasificarAjuste(BuildContext context, Map<String, dynamic> cuenta, Map<String, dynamic> ajuste) =>
    _abrir(context, cuenta, ajuste);

Future<bool> _abrir(BuildContext context, Map<String, dynamic> cuenta, Map<String, dynamic>? ajuste) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => HojaDiferencia(cuenta: cuenta, ajuste: ajuste),
    ) ??
    false;

class HojaDiferencia extends StatefulWidget {
  final Map<String, dynamic> cuenta;

  /// Corrección que se está aclarando; null si se escribe el saldo real.
  final Map<String, dynamic>? ajuste;
  const HojaDiferencia({super.key, required this.cuenta, this.ajuste});

  @override
  State<HojaDiferencia> createState() => _HojaDiferenciaState();
}

class _HojaDiferenciaState extends State<HojaDiferencia> {
  late final double _saldo = (widget.cuenta['saldo'] as num).toDouble();
  late final _real = TextEditingController(text: _saldo.toStringAsFixed(0));
  List<Map<String, dynamic>> _gastos = [], _ingresos = [], _otras = [];
  bool _estreno = false;
  bool _guardando = false;
  final _incluidos = <int>{};
  int? _otraCuenta;

  int get _id => widget.cuenta['id'] as int;

  double get _diferencia {
    final ajuste = widget.ajuste;
    if (ajuste != null) return (ajuste['monto'] as num).toDouble();
    final escrito = double.tryParse(_real.text.replaceAll(RegExp(r'[^\d-]'), ''));
    // El campo no muestra centavos: si no se tocó, no hay nada que corregir.
    if (escrito == null || escrito == double.parse(_saldo.toStringAsFixed(0))) return 0;
    return escrito - _saldo;
  }

  bool get _entrada => _diferencia > 0;
  List<Map<String, dynamic>> get _candidatos => _entrada ? _ingresos : _gastos;
  double get _sumaIncluidos => _candidatos
      .where((c) => _incluidos.contains(c['id']))
      .fold(0, (a, c) => a + (c['monto'] as num).toDouble());
  double get _resto => _diferencia.abs() - _sumaIncluidos;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _real.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final fecha = widget.ajuste?['fecha'] as String? ?? DateTime.now().toIso8601String();
    final gastos = await CuentasDao.sinCuenta(entrada: false, fecha: fecha);
    final ingresos = await CuentasDao.sinCuenta(entrada: true, fecha: fecha);
    final cuentas = await CuentasDao.cuentasConSaldo();
    final estreno = widget.ajuste == null && await CuentasDao.sinEstrenar(_id);
    if (!mounted) return;
    setState(() {
      _gastos = gastos;
      _ingresos = ingresos;
      _otras = [for (final c in cuentas) if (c['id'] != _id) c];
      _estreno = estreno;
    });
  }

  Future<void> _guardar() async {
    setState(() => _guardando = true);
    try {
      final ajuste = widget.ajuste;
      if (ajuste != null) {
        await CuentasDao.registrarDiferencia(
          cuentaId: _id,
          diferencia: _diferencia,
          incluidos: _incluidos.toList(),
          otraCuentaId: _otraCuenta,
          ajusteId: ajuste['id'] as int,
        );
      } else if (_diferencia != 0) {
        await CuentasDao.corregirSaldo(_id, _saldo + _diferencia,
            incluidos: _incluidos.toList(), otraCuentaId: _otraCuenta);
      }
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _guardando = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('No se pudo guardar: $e'), backgroundColor: AppTheme.colorGastos));
    }
  }

  String get _resumen {
    if (_estreno) return 'Quedará como el saldo inicial de la cuenta.';
    if (_resto < 1) return 'La diferencia queda explicada por completo.';
    final monto = formatCOP(_resto);
    if (_otraCuenta != null) return '$monto quedarán como transferencia entre tus cuentas.';
    return '$monto quedarán como ${_entrada ? 'ingreso' : 'gasto'} «$sinIdentificar». '
        'Puedes ponerle nombre después en Movimientos.';
  }

  @override
  Widget build(BuildContext context) {
    final ajuste = widget.ajuste;
    final hay = _diferencia.abs() >= 1;
    final posibles = [
      for (final c in _candidatos)
        if (_incluidos.contains(c['id']) || (c['monto'] as num) < _resto + 1) c,
    ];
    return GHoja(
      titulo: ajuste == null ? 'Corregir saldo' : 'Aclarar corrección',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              ajuste == null
                  ? '${widget.cuenta['nombre']} · saldo registrado ${formatCOP(_saldo)}'
                  : '${widget.cuenta['nombre']} · ${'${ajuste['fecha']}'.substring(0, 10)}. El saldo no cambia.',
              style: AppTheme.cuerpoSecundario,
            ),
            if (ajuste == null) ...[
              const SizedBox(height: AppTheme.espacioLg),
              GCampo(
                etiqueta: 'Saldo real hoy',
                obligatorio: true,
                child: TextField(
                  controller: _real,
                  keyboardType: TextInputType.number,
                  style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
                  decoration: GEntrada.importe(),
                  onChanged: (_) => setState(() {
                    _incluidos.clear();
                    _otraCuenta = null;
                  }),
                ),
              ),
            ],
            if (hay) ...[
              const SizedBox(height: AppTheme.espacioLg),
              if (!_estreno) ...[
                Text(
                  _entrada
                      ? 'Entraron ${formatCOP(_diferencia)} que no estaban en esta cuenta'
                      : 'Salieron ${formatCOP(_diferencia.abs())} que no estaban en esta cuenta',
                  style: AppTheme.cuerpo.copyWith(fontWeight: FontWeight.w600),
                ),
                if (posibles.isNotEmpty) ...[
                  const SizedBox(height: AppTheme.espacioSm),
                  Text('¿Incluye algo que ya registraste sin elegir cuenta?', style: AppTheme.cuerpoSecundario),
                  for (final c in posibles)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _incluidos.contains(c['id']),
                      onChanged: (v) => setState(() => v! ? _incluidos.add(c['id'] as int) : _incluidos.remove(c['id'])),
                      title: Text('${c['nombre']}', style: AppTheme.cuerpo),
                      subtitle: Text('${formatCOP((c['monto'] as num).toDouble())} · ${c['fecha']}',
                          style: AppTheme.cuerpoSecundario),
                    ),
                ],
                if (_otras.isNotEmpty && _resto >= 1) ...[
                  const SizedBox(height: AppTheme.espacioLg),
                  GCampo(
                    etiqueta: _incluidos.isEmpty ? '¿Qué fue?' : '¿Y el resto?',
                    child: DropdownButtonFormField<int?>(
                      key: ValueKey('$_entrada-$_otraCuenta'),
                      initialValue: _otraCuenta,
                      isExpanded: true,
                      decoration: GEntrada.texto(),
                      dropdownColor: AppTheme.bgCard,
                      style: TextStyle(color: AppTheme.textPrimary),
                      items: [
                        DropdownMenuItem<int?>(value: null, child: Text(_entrada ? 'Un ingreso sin identificar' : 'Un gasto sin identificar')),
                        for (final c in _otras)
                          DropdownMenuItem<int?>(
                            value: c['id'] as int,
                            child: Text(_entrada ? 'Vino de mi cuenta ${c['nombre']}' : 'Lo pasé a mi cuenta ${c['nombre']}'),
                          ),
                      ],
                      onChanged: (v) => setState(() => _otraCuenta = v),
                    ),
                  ),
                ],
                const SizedBox(height: AppTheme.espacioMd),
              ],
              Text(_resumen, style: AppTheme.cuerpoSecundario),
            ],
            const SizedBox(height: AppTheme.espacioLg),
            GAcciones(
              textoSecundario: 'Cancelar',
              onSecundario: () => Navigator.pop(context, false),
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
