import 'package:flutter/material.dart';

import '../../core/dao/cuentas_dao.dart';
import '../../core/formatters.dart';
import '../../core/local_repository.dart';
import '../../core/theme.dart';
import '../../models/gasto_fijo.dart';
import '../../widgets/modal_g.dart';

/// Marca [gasto] como pagado preguntando de qué cuenta salió. Devuelve true si se pagó.
Future<bool> pagarGastoEligiendoCuenta(BuildContext context, GastoFijo gasto) async {
  final cuentas = await CuentasDao.cuentasConSaldo();
  int? cuentaId;
  if (cuentas.isNotEmpty) {
    if (!context.mounted) return false;
    // 0: pagado sin mover ninguna cuenta. Null: se cerró la hoja.
    final elegida = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      builder: (ctx) => GHoja(
        titulo: '¿De qué cuenta salió?',
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('${gasto.nombre} · ${formatCOP(gasto.monto)}', style: AppTheme.cuerpoSecundario),
              for (final c in cuentas)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['nombre']}', style: AppTheme.cuerpo),
                  subtitle: Text('Saldo ${formatCOP((c['saldo'] as num).toDouble())}', style: AppTheme.cuerpoSecundario),
                  onTap: () => Navigator.pop(ctx, c['id'] as int),
                ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('No descontar de ninguna', style: AppTheme.cuerpo),
                subtitle: Text('El saldo no cambia', style: AppTheme.cuerpoSecundario),
                onTap: () => Navigator.pop(ctx, 0),
              ),
            ],
          ),
        ),
      ),
    );
    if (elegida == null) return false;
    cuentaId = elegida == 0 ? null : elegida;
  }
  await LocalRepository.instance.pagarGastoFijo(gasto.id, cuentaId: cuentaId);
  return true;
}
