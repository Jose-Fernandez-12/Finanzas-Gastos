import 'package:flutter/material.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/formatters.dart';
import '../core/theme.dart';

Color _hex(String? h) {
  try {
    return Color(int.parse('FF${(h ?? '#6D28D9').replaceAll('#', '')}', radix: 16));
  } catch (_) {
    return AppTheme.primary;
  }
}

double _num(String t) => double.tryParse(t.replaceAll('.', '').replaceAll(',', '.').replaceAll(r'$', '').trim()) ?? 0;

/// Mis cuentas: cuánto dinero hay en cada una y el total.
class CuentasScreen extends StatefulWidget {
  const CuentasScreen({super.key});
  @override
  State<CuentasScreen> createState() => _CuentasScreenState();
}

class _CuentasScreenState extends State<CuentasScreen> {
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = CuentasDao.cuentasConSaldo();
  }

  void _refresh() => setState(() => _future = CuentasDao.cuentasConSaldo());

  Future<void> _nuevaCuenta() async {
    final nombre = TextEditingController();
    final saldo = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Nueva cuenta'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre (ej. Nu, Davivienda)')),
          TextField(controller: saldo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Saldo actual')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear')),
        ],
      ),
    );
    if (ok == true && nombre.text.trim().isNotEmpty) {
      await CuentasDao.crearCuenta(nombre.text.trim(), _num(saldo.text));
      _refresh();
    }
  }

  Future<void> _transferir(List<Map<String, dynamic>> cuentas) async {
    if (cuentas.length < 2) return;
    int origen = cuentas[0]['id'] as int, destino = cuentas[1]['id'] as int;
    final monto = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
        DropdownButtonFormField<int> dd(String label, int v, void Function(int) on) => DropdownButtonFormField<int>(
              value: v,
              decoration: InputDecoration(labelText: label),
              items: [for (final c in cuentas) DropdownMenuItem(value: c['id'] as int, child: Text('${c['nombre']}'))],
              onChanged: (x) => set(() => on(x!)),
            );
        return AlertDialog(
          title: const Text('Transferir entre mis cuentas'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            dd('Desde', origen, (x) => origen = x),
            dd('Hacia', destino, (x) => destino = x),
            TextField(controller: monto, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monto')),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(ctx, origen != destino && _num(monto.text) > 0), child: const Text('Transferir')),
          ],
        );
      }),
    );
    if (ok == true) {
      await CuentasDao.transferir(origen, destino, _num(monto.text));
      _refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: const Text('Mis cuentas', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.textPrimary)),
        backgroundColor: AppTheme.bgCanvas,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.textPrimary),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _nuevaCuenta,
        icon: const Icon(Icons.add),
        label: const Text('Cuenta'),
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          final cuentas = snap.data!;
          final total = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
          return ListView(padding: const EdgeInsets.all(16), children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                const Text('Total en cuentas', style: TextStyle(fontWeight: FontWeight.w600)),
                Text(formatCOP(total), style: AppTheme.monoStyle(color: total >= 0 ? AppTheme.colorAlDia : AppTheme.colorGastos, fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _transferir(cuentas),
              icon: const Icon(Icons.swap_horiz_rounded),
              label: const Text('Transferir entre mis cuentas'),
            ),
            const SizedBox(height: 12),
            for (final c in cuentas)
              GestureDetector(
                onTap: () async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => _CuentaDetalle(cuenta: c)));
                  _refresh();
                },
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                  child: Row(children: [
                    CircleAvatar(radius: 6, backgroundColor: _hex(c['color'] as String?)),
                    const SizedBox(width: 12),
                    Expanded(child: Text('${c['nombre']}', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15))),
                    Text(formatCOP((c['saldo'] as num).toDouble()),
                        style: AppTheme.monoStyle(color: (c['saldo'] as num) >= 0 ? AppTheme.textPrimary : AppTheme.colorGastos, fontSize: 15, fontWeight: FontWeight.w700)),
                    const Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
                  ]),
                ),
              ),
          ]);
        },
      ),
    );
  }
}

class _CuentaDetalle extends StatefulWidget {
  final Map<String, dynamic> cuenta;
  const _CuentaDetalle({required this.cuenta});
  @override
  State<_CuentaDetalle> createState() => _CuentaDetalleState();
}

class _CuentaDetalleState extends State<_CuentaDetalle> {
  late Future<List<Map<String, dynamic>>> _future;
  late double _saldo = (widget.cuenta['saldo'] as num).toDouble();
  int get _id => widget.cuenta['id'] as int;

  @override
  void initState() {
    super.initState();
    _future = CuentasDao.movimientos(_id);
  }

  Future<void> _corregir() async {
    final ctrl = TextEditingController(text: _saldo.toStringAsFixed(0));
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Corregir saldo'),
        content: TextField(controller: ctrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Saldo real ahora')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Guardar')),
        ],
      ),
    );
    if (ok == true) {
      final nuevo = _num(ctrl.text);
      await CuentasDao.corregirSaldo(_id, nuevo);
      setState(() {
        _saldo = nuevo;
        _future = CuentasDao.movimientos(_id);
      });
    }
  }

  String _etiqueta(String t) => switch (t) {
        'INGRESO' => 'Ingreso',
        'GASTO' => 'Gasto',
        'TRANSFER_IN' => 'Transferencia recibida',
        'TRANSFER_OUT' => 'Transferencia enviada',
        _ => 'Ajuste',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: Text('${widget.cuenta['nombre']}', style: const TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        backgroundColor: AppTheme.bgCanvas,
        elevation: 0,
        iconTheme: const IconThemeData(color: AppTheme.textPrimary),
        actions: [IconButton(tooltip: 'Corregir saldo', icon: const Icon(Icons.edit_rounded), onPressed: _corregir)],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) return const Center(child: CircularProgressIndicator(color: AppTheme.primary));
          final movs = snap.data!;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Center(child: Text(formatCOP(_saldo), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w800))),
            const SizedBox(height: 4),
            const Center(child: Text('Saldo actual', style: TextStyle(color: AppTheme.textMuted))),
            const SizedBox(height: 20),
            if (movs.isEmpty) const Text('Sin movimientos todavía', style: TextStyle(color: AppTheme.textMuted)),
            for (final m in movs)
              Builder(builder: (_) {
                final t = m['tipo'] as String;
                final monto = (m['monto'] as num).toDouble();
                final entra = t == 'INGRESO' || t == 'TRANSFER_IN' || (t == 'AJUSTE' && monto >= 0);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m['descripcion'] ?? _etiqueta(t)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${_etiqueta(t)} · ${(m['fecha'] as String).substring(0, 16).replaceFirst('T', ' ')}',
                          style: const TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                    ])),
                    Text('${entra ? '+' : '-'}${formatCOP(monto.abs())}',
                        style: AppTheme.monoStyle(color: entra ? AppTheme.colorAlDia : AppTheme.colorGastos, fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                );
              }),
          ]);
        },
      ),
    );
  }
}
