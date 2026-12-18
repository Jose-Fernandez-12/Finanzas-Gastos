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


/// Tipos de cuenta: se muestran como tarjetas débito en Finanzas.
const tiposCuenta = {
  'debito': 'Débito',
  'billetera': 'Billetera',
  'efectivo': 'Efectivo',
};

IconData iconoCuenta(String? tipo) => switch (tipo) {
      'billetera' => Icons.phone_android_rounded,
      'efectivo' => Icons.payments_rounded,
      _ => Icons.account_balance_rounded,
    };

/// Colores de cada cuenta: marca conocida o, si no, por tipo.
List<Color> _gradiente(Map<String, dynamic> c) {
  final k = '${c['banco_clave'] ?? ''}'.toLowerCase();
  if (k.contains('bancolombia')) return const [Color(0xFF111827), Color(0xFF8A6A00)];
  if (k.contains('nequi')) return const [Color(0xFF2E0A4F), Color(0xFFE6007E)];
  if (k.contains('davivienda')) return const [Color(0xFF5B0A0F), Color(0xFFE1261C)];
  if (k.contains('nu')) return const [Color(0xFF3B0764), Color(0xFF8A05BE)];
  switch (c['tipo']) {
    case 'efectivo':
      return const [Color(0xFF053B2E), Color(0xFF0F9D7A)];
    case 'billetera':
      return const [Color(0xFF2E0A4F), Color(0xFFB5179E)];
    default:
      return const [Color(0xFF0B1F4D), Color(0xFF2563EB)];
  }
}

/// Tarjeta visual de una cuenta (débito / billetera / efectivo) con su saldo.
class CuentaCard extends StatelessWidget {
  final Map<String, dynamic> cuenta;
  final VoidCallback onTap;
  const CuentaCard({super.key, required this.cuenta, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final grad = _gradiente(cuenta);
    final saldo = (cuenta['saldo'] as num).toDouble();
    final tipo = (cuenta['tipo'] as String?) ?? 'debito';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: grad),
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          boxShadow: [BoxShadow(color: Colors.black.withAlpha(40), blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Stack(children: [
          Positioned(
            top: -40, right: -30,
            child: Container(width: 140, height: 140, decoration: BoxDecoration(color: Colors.white.withAlpha(15), shape: BoxShape.circle)),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Expanded(child: Text('${cuenta['nombre']}', overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800))),
                Icon(iconoCuenta(tipo), color: Colors.white70, size: 22),
              ]),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withAlpha(36), borderRadius: BorderRadius.circular(8)),
                child: Text((tiposCuenta[tipo] ?? 'Débito').toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
              ),
              const Spacer(),
              const Text('Saldo disponible', style: TextStyle(color: Colors.white60, fontSize: 11)),
              Text(formatCOP(saldo), style: AppTheme.monoStyle(color: saldo < 0 ? const Color(0xFFFFB4B4) : Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Crea una cuenta nueva. Devuelve true si se creó.
Future<bool> mostrarNuevaCuenta(BuildContext context) async {
  final nombre = TextEditingController();
  final saldo = TextEditingController();
  String tipo = 'debito';
  final colores = {'debito': '#1D4ED8', 'billetera': '#DA0081', 'efectivo': '#16A34A'};
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => AlertDialog(
      title: const Text('Nueva cuenta'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: nombre, decoration: const InputDecoration(labelText: 'Nombre (ej. Nu, Davivienda)')),
        DropdownButtonFormField<String>(
          value: tipo,
          decoration: const InputDecoration(labelText: 'Tipo'),
          items: [for (final e in tiposCuenta.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
          onChanged: (v) => set(() => tipo = v!),
        ),
        TextField(controller: saldo, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Saldo actual')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Crear')),
      ],
    )),
  );
  if (ok == true && nombre.text.trim().isNotEmpty) {
    await CuentasDao.crearCuenta(nombre.text.trim(), _num(saldo.text), tipo: tipo, color: colores[tipo]!);
    return true;
  }
  return false;
}

/// Transferencia manual entre dos cuentas propias. Devuelve true si se hizo.
Future<bool> mostrarTransferencia(BuildContext context, List<Map<String, dynamic>> cuentas) async {
  if (cuentas.length < 2) return false;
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
    return true;
  }
  return false;
}

class CuentaDetalleScreen extends StatefulWidget {
  final Map<String, dynamic> cuenta;
  const CuentaDetalleScreen({required this.cuenta});
  @override
  State<CuentaDetalleScreen> createState() => CuentaDetalleScreenState();
}

class CuentaDetalleScreenState extends State<CuentaDetalleScreen> {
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
