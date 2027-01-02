import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/dao/cuentas_dao.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/theme.dart';
import '../../models/gasto_fijo.dart';
import '../../widgets/modal_g.dart';

/// Marca [gasto] como pagado preguntando de qué cuenta salió.
/// Si el gasto tiene monto estimado, también permite confirmar el valor real.
/// Devuelve true si se pagó.
Future<bool> pagarGastoEligiendoCuenta(BuildContext context, GastoFijo gasto) async {
  final cuentas = await CuentasDao.cuentasConSaldo();
  int? cuentaId;
  double? montoReal;

  if (cuentas.isNotEmpty || gasto.esEstimado) {
    if (!context.mounted) return false;
    // cuentaId: 0 = pagado sin mover cuenta; null = cancelado.
    final resultado = await showModalBottomSheet<({int cuentaId, double? montoReal})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (_) => _HojaPagarGastoCuenta(gasto: gasto, cuentas: cuentas),
    );
    if (resultado == null) return false;
    cuentaId = resultado.cuentaId == 0 ? null : resultado.cuentaId;
    montoReal = resultado.montoReal;
  }

  await LocalRepository.instance.pagarGastoFijo(
    gasto.id,
    cuentaId: cuentaId,
    montoReal: montoReal,
  );
  return true;
}

class _HojaPagarGastoCuenta extends StatefulWidget {
  final GastoFijo gasto;
  final List<Map<String, dynamic>> cuentas;

  const _HojaPagarGastoCuenta({required this.gasto, required this.cuentas});

  @override
  State<_HojaPagarGastoCuenta> createState() => _HojaPagarGastoCuentaState();
}

class _HojaPagarGastoCuentaState extends State<_HojaPagarGastoCuenta> {
  late final TextEditingController _montoCtrl;
  String? _errorMonto;

  @override
  void initState() {
    super.initState();
    final monto = widget.gasto.monto;
    _montoCtrl = TextEditingController(
      text: monto == monto.roundToDouble() ? monto.toStringAsFixed(0) : monto.toString(),
    );
  }

  @override
  void dispose() {
    _montoCtrl.dispose();
    super.dispose();
  }

  void _confirmar(int cuentaId) {
    double? real;
    if (widget.gasto.esEstimado) {
      real = double.tryParse(_montoCtrl.text.trim());
      if (real == null || real <= 0) {
        setState(() => _errorMonto = 'Ingresa un monto real mayor que 0');
        return;
      }
    }
    Navigator.pop(context, (cuentaId: cuentaId, montoReal: real));
  }

  @override
  Widget build(BuildContext context) {
    final gasto = widget.gasto;
    final cuentas = widget.cuentas;
    final rango = (gasto.montoMin != null || gasto.montoMax != null)
        ? 'Rango estimado: ${gasto.montoMin != null ? formatCOP(gasto.montoMin!) : '—'} – ${gasto.montoMax != null ? formatCOP(gasto.montoMax!) : '—'}'
        : null;

    return GHoja(
      titulo: gasto.esEstimado ? 'Confirmar pago' : '¿De qué cuenta salió?',
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${gasto.nombre} · ${gasto.esEstimado ? '~' : ''}${formatCOP(gasto.monto)}',
              style: AppTheme.cuerpoSecundario,
            ),
            if (gasto.esEstimado) ...[
              if (rango != null) ...[
                const SizedBox(height: 4),
                Text(rango, style: AppTheme.cuerpoSecundario),
              ],
              const SizedBox(height: AppTheme.espacioMd),
              GCampo(
                etiqueta: 'Monto real pagado',
                obligatorio: true,
                child: TextField(
                  controller: _montoCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 18),
                  decoration: GEntrada.importe(hint: '120000').copyWith(errorText: _errorMonto),
                  onChanged: (_) {
                    if (_errorMonto != null) setState(() => _errorMonto = null);
                  },
                ),
              ),
              const SizedBox(height: AppTheme.espacioMd),
            ],
            if (cuentas.isNotEmpty) ...[
              for (final c in cuentas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['nombre']}', style: AppTheme.cuerpo),
                  subtitle: Text('Saldo ${formatCOP((c['saldo'] as num).toDouble())}', style: AppTheme.cuerpoSecundario),
                  onTap: () => _confirmar(c['id'] as int),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('No descontar de ninguna', style: AppTheme.cuerpo),
                subtitle: Text('El saldo no cambia', style: AppTheme.cuerpoSecundario),
                onTap: () => _confirmar(0),
              ),
            ] else
              GAcciones(
                textoSecundario: 'Cancelar',
                onSecundario: () => Navigator.pop(context),
                textoPrincipal: 'Confirmar pago',
                onPrincipal: () => _confirmar(0),
              ),
          ],
        ),
      ),
    );
  }
}
