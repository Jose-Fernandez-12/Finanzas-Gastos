import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/dao/ahorros_dao.dart';
import '../core/dao/cuentas_dao.dart';
import '../core/formatters.dart';
import '../core/theme.dart';
import '../providers/datos_version_provider.dart';
import '../widgets/diseno_g.dart';
import '../widgets/modal_g.dart';
import '../widgets/tarjeta_visual.dart';
import 'cuentas/hoja_diferencia.dart';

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

/// Degradado de la marca de la cuenta (de claro a oscuro), según su banco o tipo.
List<Color> gradienteCuenta(Map<String, dynamic> c) {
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
    final grad = gradienteCuenta(cuenta);
    final saldo = (cuenta['saldo'] as num).toDouble();
    final tipo = (cuenta['tipo'] as String?) ?? 'debito';
    return TarjetaVisual(
      color: grad.last,
      gradiente: grad,
      nombre: '${cuenta['nombre']}',
      etiqueta: tiposCuenta[tipo] ?? 'Débito',
      icono: iconoCuenta(tipo),
      cifraEtiqueta: 'Saldo disponible',
      cifra: formatCOP(saldo),
      negativa: saldo < 0,
      pie: 'Cuenta propia',
      onTap: onTap,
    );
  }
}

/// Crea una cuenta nueva. Devuelve true si se creó.
Future<bool> mostrarNuevaCuenta(BuildContext context) async {
  final nombre = TextEditingController();
  final saldo = TextEditingController();
  String tipo = 'debito';
  final colores = {'debito': '#1D4ED8', 'billetera': '#DA0081', 'efectivo': '#16A34A'};
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useRootNavigator: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) => GHoja(
      titulo: 'Nueva cuenta',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          GCampo(
            etiqueta: 'Nombre',
            obligatorio: true,
            child: TextField(controller: nombre, decoration: GEntrada.texto(hint: 'Ej. Nu, Davivienda')),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          GCampo(
            etiqueta: 'Tipo',
            child: DropdownButtonFormField<String>(
              initialValue: tipo,
              decoration: GEntrada.texto(),
              dropdownColor: AppTheme.bgCard,
              items: [for (final e in tiposCuenta.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => set(() => tipo = v!),
            ),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          GCampo(
            etiqueta: 'Saldo actual',
            child: TextField(
              controller: saldo,
              keyboardType: TextInputType.number,
              style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
              decoration: GEntrada.importe(),
            ),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          GAcciones(
            textoSecundario: 'Cancelar',
            onSecundario: () => Navigator.pop(ctx, false),
            textoPrincipal: 'Crear cuenta',
            onPrincipal: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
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
  final ok = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    useRootNavigator: true,
    builder: (ctx) => StatefulBuilder(builder: (ctx, set) {
      Widget dd(String label, int v, void Function(int) on) => GCampo(
            etiqueta: label,
            obligatorio: true,
            child: DropdownButtonFormField<int>(
              initialValue: v,
              decoration: GEntrada.texto(),
              dropdownColor: AppTheme.bgCard,
              items: [for (final c in cuentas) DropdownMenuItem(value: c['id'] as int, child: Text('${c['nombre']}'))],
              onChanged: (x) => set(() => on(x!)),
            ),
          );
      return GHoja(
        titulo: 'Transferir',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            dd('Desde', origen, (x) => origen = x),
            const SizedBox(height: AppTheme.espacioLg),
            dd('Hacia', destino, (x) => destino = x),
            const SizedBox(height: AppTheme.espacioLg),
            GCampo(
              etiqueta: 'Monto',
              obligatorio: true,
              child: TextField(
                controller: monto,
                onChanged: (_) => set(() {}), // activa «Transferir» al escribir
                keyboardType: TextInputType.number,
                style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 20),
                decoration: GEntrada.importe(),
              ),
            ),
            const SizedBox(height: AppTheme.espacioLg),
            GAcciones(
              textoSecundario: 'Cancelar',
              onSecundario: () => Navigator.pop(ctx, false),
              textoPrincipal: 'Transferir',
              onPrincipal: origen != destino && _num(monto.text) > 0 ? () => Navigator.pop(ctx, true) : null,
            ),
          ],
        ),
      );
    }),
  );
  if (ok == true) {
    await CuentasDao.transferir(origen, destino, _num(monto.text));
    return true;
  }
  return false;
}

/// Cuentas · sistema G (tablero Open Design): saldo total, reparto por cuenta y
/// lista de cuentas. Cada fila abre el detalle con sus movimientos.
class CuentasScreen extends ConsumerStatefulWidget {
  const CuentasScreen({super.key});

  @override
  ConsumerState<CuentasScreen> createState() => _CuentasScreenState();
}

typedef _DatosCuentas = ({
  List<Map<String, dynamic>> cuentas,
  Map<int, double> apartados,
});

class _CuentasScreenState extends ConsumerState<CuentasScreen> {
  late Future<_DatosCuentas> _datos = _cargarDatos();

  Future<_DatosCuentas> _cargarDatos() async {
    final cuentas = await CuentasDao.cuentasConSaldo();
    final apartados = await AhorrosDao.instance.apartadoPorCuenta();
    return (cuentas: cuentas, apartados: apartados);
  }

  void _recargar() => setState(() {
        _datos = _cargarDatos();
      });

  List<Color> get _paleta => [
        AppTheme.primary,
        AppTheme.segLibre,
        AppTheme.segCuotas,
        AppTheme.segGastos,
        AppTheme.secondary,
      ];

  @override
  Widget build(BuildContext context) {
    ref.listen<int>(datosVersionProvider, (_, _) => _recargar());
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async => _recargar(),
        child: FutureBuilder<_DatosCuentas>(
          future: _datos,
          builder: (context, snap) {
            if (!snap.hasData) {
              return ListView(children: [
                const SizedBox(height: 240),
                Center(child: CircularProgressIndicator(color: AppTheme.primary)),
              ]);
            }
            final cuentas = snap.data!.cuentas;
            final apartados = snap.data!.apartados;
            final total = cuentas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());
            final totalApartado = cuentas.fold<double>(
              0,
              (a, c) => a + (apartados[(c['id'] as num).toInt()] ?? 0.0),
            );
            final positivas = cuentas.where((c) => (c['saldo'] as num) > 0).toList();
            final sumaPositivas = positivas.fold<double>(0, (a, c) => a + (c['saldo'] as num).toDouble());

            return ListView(
              padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
              children: [
                GCabeceraSecundaria(
                  titulo: 'Cuentas',
                  tooltipVolver: 'Volver a Más',
                  onVolver: () => Navigator.maybePop(context),
                ),
                const SizedBox(height: 8),
                GHero(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const GEtiqueta('Saldo en tus cuentas'),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          formatCOP(total),
                          style: AppTheme.monoStyle(
                            color: total < 0 ? AppTheme.negColor : AppTheme.heroFg,
                            fontSize: 34,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        totalApartado > 0.005
                            ? 'Apartado en metas: ${formatCOP(totalApartado)} · Disponible libre: ${formatCOP(total - totalApartado)}'
                            : 'Débito, billetera y efectivo',
                        style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                        ),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                        label: const Text('Transferir', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                        onPressed: cuentas.length < 2
                            ? null
                            : () async {
                                if (await mostrarTransferencia(context, cuentas)) _recargar();
                              },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          foregroundColor: AppTheme.textPrimary,
                          side: BorderSide(color: AppTheme.borderStrong),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
                        ),
                        onPressed: () async {
                          if (await mostrarNuevaCuenta(context)) _recargar();
                        },
                        child: const Text('Nueva cuenta', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),

                // ── Dónde está tu dinero ───────────────────────────
                if (sumaPositivas > 0) ...[
                  const SizedBox(height: 20),
                  GTarjeta(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GEtiqueta('Dónde está tu dinero'),
                        const SizedBox(height: 10),
                        GReparto(partes: [
                          for (var i = 0; i < positivas.length; i++)
                            ((positivas[i]['saldo'] as num).toDouble(), _paleta[i % _paleta.length]),
                        ]),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 16,
                          runSpacing: 8,
                          children: [
                            for (var i = 0; i < positivas.length; i++)
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: _paleta[i % _paleta.length], borderRadius: BorderRadius.circular(2)),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${positivas[i]['nombre']} · ${((positivas[i]['saldo'] as num) / sumaPositivas * 100).round()}%',
                                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],

                // ── Tus cuentas ────────────────────────────────────
                const SizedBox(height: 20),
                GSeccion(titulo: 'Tus cuentas'),
                const SizedBox(height: 8),
                if (cuentas.isEmpty)
                  GTarjeta(
                    child: Text(
                      'Sin cuentas todavía. Crea una con «Nueva cuenta».',
                      style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                    ),
                  )
                else
                  GLista(filas: [
                    for (final c in cuentas)
                      _FilaCuenta(
                        cuenta: c,
                        apartado: apartados[(c['id'] as num).toInt()] ?? 0.0,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => CuentaDetalleScreen(cuenta: c)),
                        ).then((_) => _recargar()),
                      ),
                  ]),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _FilaCuenta extends StatelessWidget {
  final Map<String, dynamic> cuenta;
  final double apartado;
  final VoidCallback onTap;

  const _FilaCuenta({
    required this.cuenta,
    required this.apartado,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final saldo = (cuenta['saldo'] as num).toDouble();
    final disponible = saldo - apartado;
    final tipo = (cuenta['tipo'] as String?) ?? 'debito';
    final fila = GFila(
      leading: GIcono(iconoCuenta(tipo)),
      titulo: '${cuenta['nombre']}',
      meta: tiposCuenta[tipo] ?? 'Débito',
      trailing: GCifra(
        formatCOP(saldo),
        color: saldo < 0 ? AppTheme.negColor : AppTheme.textPrimary,
        tamano: 15,
        peso: FontWeight.w700,
      ),
      chevron: true,
      onTap: apartado > 0.005 ? null : onTap,
    );
    if (apartado <= 0.005) return fila;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fila,
            Padding(
              padding: const EdgeInsets.fromLTRB(68, 0, 16, 12),
              child: Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Apartado en metas: ${formatCOP(apartado)}',
                    style: TextStyle(fontSize: 12, color: AppTheme.primaryTexto, fontWeight: FontWeight.w600),
                  ),
                  Text(
                    'Disponible libre: ${formatCOP(disponible)}',
                    style: TextStyle(
                      fontSize: 12,
                      color: disponible < 0 ? AppTheme.negColor : AppTheme.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CuentaDetalleScreen extends ConsumerStatefulWidget {
  final Map<String, dynamic> cuenta;
  const CuentaDetalleScreen({super.key, required this.cuenta});
  @override
  ConsumerState<CuentaDetalleScreen> createState() => CuentaDetalleScreenState();
}

typedef _DatosDetalleCuenta = ({
  List<Map<String, dynamic>> movs,
  double apartado,
});

class CuentaDetalleScreenState extends ConsumerState<CuentaDetalleScreen> {
  late Future<_DatosDetalleCuenta> _future;
  late double _saldo = (widget.cuenta['saldo'] as num).toDouble();
  late bool _exentaGmf = (widget.cuenta['exenta_gmf'] ?? 1) != 0;
  bool _actualizandoGmf = false;
  int get _id => widget.cuenta['id'] as int;

  @override
  void initState() {
    super.initState();
    _future = _cargarDetalle();
  }

  Future<_DatosDetalleCuenta> _cargarDetalle() async {
    final movs = await CuentasDao.movimientos(_id);
    final apartados = await AhorrosDao.instance.apartadoPorCuenta();
    return (movs: movs, apartado: apartados[_id] ?? 0.0);
  }

  Future<void> _corregir() => _trasGuardar(mostrarCorregirSaldo(context, {...widget.cuenta, 'saldo': _saldo}));

  Future<void> _trasGuardar(Future<bool> hoja) async {
    if (!await hoja) return;
    final cuenta = (await CuentasDao.cuentasConSaldo()).firstWhere((c) => c['id'] == _id);
    if (!mounted) return;
    setState(() {
      _saldo = (cuenta['saldo'] as num).toDouble();
      _exentaGmf = (cuenta['exenta_gmf'] ?? 1) != 0;
      _future = _cargarDetalle();
    });
    ref.refrescarDatos();
  }

  Future<void> _cambiarExentaGmf(bool exenta) async {
    if (_actualizandoGmf) return;
    setState(() {
      _actualizandoGmf = true;
      _exentaGmf = exenta;
    });
    try {
      await CuentasDao.actualizarExentaGmf(_id, exenta);
      if (!mounted) return;
      ref.refrescarDatos();
    } catch (e) {
      if (!mounted) return;
      setState(() => _exentaGmf = !exenta);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error al actualizar GMF: $e'), backgroundColor: AppTheme.colorGastos),
      );
    } finally {
      if (mounted) setState(() => _actualizandoGmf = false);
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
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text('${widget.cuenta['nombre']}', style: TextStyle(fontWeight: FontWeight.w700, color: AppTheme.textPrimary)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: IconThemeData(color: AppTheme.textPrimary),
        actions: [IconButton(tooltip: 'Corregir saldo', icon: const Icon(Icons.edit_rounded), onPressed: _corregir)],
      ),
      body: FutureBuilder<_DatosDetalleCuenta>(
        future: _future,
        builder: (context, snap) {
          if (!snap.hasData) return Center(child: CircularProgressIndicator(color: AppTheme.primary));
          final movs = snap.data!.movs;
          final apartado = snap.data!.apartado;
          final disponible = _saldo - apartado;
          return ListView(padding: const EdgeInsets.all(16), children: [
            Center(child: Text(formatCOP(_saldo), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 28, fontWeight: FontWeight.w800))),
            const SizedBox(height: 4),
            Center(child: Text('Saldo actual', style: TextStyle(color: AppTheme.textMuted))),
            if (apartado > 0.005) ...[
              const SizedBox(height: 16),
              GTarjeta(
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const GEtiqueta('Apartado en metas'),
                          const SizedBox(height: 4),
                          GCifra(formatCOP(apartado), color: AppTheme.primaryTexto, tamano: 16, peso: FontWeight.w700),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 34, color: AppTheme.borderSoft),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const GEtiqueta('Disponible libre'),
                          const SizedBox(height: 4),
                          GCifra(
                            formatCOP(disponible),
                            color: disponible < 0 ? AppTheme.negColor : AppTheme.posColor,
                            tamano: 16,
                            peso: FontWeight.w700,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            GTarjeta(
              padding: EdgeInsets.zero,
              child: SwitchListTile(
                title: Text(
                  'Exenta de 4×1000 (GMF)',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                ),
                subtitle: Text(
                  _exentaGmf
                      ? 'No aplica impuesto en retiros o transferencias'
                      : 'Aplica 0,4% (4×1000) en salidas de dinero',
                  style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                ),
                value: _exentaGmf,
                activeThumbColor: AppTheme.primary,
                onChanged: _actualizandoGmf ? null : _cambiarExentaGmf,
              ),
            ),
            const SizedBox(height: 20),
            if (movs.isEmpty) Text('Sin movimientos todavía', style: TextStyle(color: AppTheme.textMuted)),
            for (final m in movs)
              Builder(builder: (_) {
                final t = m['tipo'] as String;
                final monto = (m['monto'] as num).toDouble();
                final entra = t == 'INGRESO' || t == 'TRANSFER_IN' || (t == 'AJUSTE' && monto >= 0);
                // Una corrección que cambió el saldo sin decir por qué.
                final porAclarar = t == 'AJUSTE' && monto.abs() >= 1 && m['descripcion'] != 'Saldo inicial';
                final fila = Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusSm), border: Border.all(color: AppTheme.borderSoft)),
                  child: Row(children: [
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${m['descripcion'] ?? _etiqueta(t)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text('${_etiqueta(t)} · ${(m['fecha'] as String).substring(0, 16).replaceFirst('T', ' ')}',
                          style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                      if (porAclarar)
                        Text('Toca para aclarar qué fue', style: TextStyle(color: AppTheme.primaryTexto, fontSize: 12, fontWeight: FontWeight.w600)),
                    ])),
                    Text('${entra ? '+' : '-'}${formatCOP(monto.abs())}',
                        style: AppTheme.monoStyle(color: entra ? AppTheme.posColor : AppTheme.negColor, fontSize: 14, fontWeight: FontWeight.w700)),
                  ]),
                );
                if (!porAclarar) return fila;
                return GestureDetector(
                  onTap: () => _trasGuardar(mostrarClasificarAjuste(context, {...widget.cuenta, 'saldo': _saldo}, m)),
                  child: fila,
                );
              }),
          ]);
        },
      ),
    );
  }
}
