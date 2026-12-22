import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/presupuesto_provider.dart';

part 'presupuesto/presupuesto_base_cero_widgets.dart';


class PresupuestoBaseCeroScreen extends ConsumerStatefulWidget {
  const PresupuestoBaseCeroScreen({super.key});

  @override
  ConsumerState<PresupuestoBaseCeroScreen> createState() => _PresupuestoBaseCeroScreenState();
}

class _PresupuestoBaseCeroScreenState extends ConsumerState<PresupuestoBaseCeroScreen> {
  late final String _mesActual;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _mesActual = '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  static const List<_SobrePlantilla> _plantillas = [
    _SobrePlantilla('Arriendo / Vivienda', '#EF4444', 'home'),
    _SobrePlantilla('Alimentación', '#F59E0B', 'restaurant'),
    _SobrePlantilla('Transporte', '#3B82F6', 'directions_car'),
    _SobrePlantilla('Servicios / Facturas', '#8B5CF6', 'receipt_long'),
    _SobrePlantilla('Entretenimiento', '#EC4899', 'celebration'),
    _SobrePlantilla('Ahorro', '#10B981', 'savings'),
    _SobrePlantilla('Deudas / Tarjetas', '#EF4444', 'credit_card'),
    _SobrePlantilla('Salud', '#06B6D4', 'health_and_safety'),
    _SobrePlantilla('Educación', '#6366F1', 'school'),
    _SobrePlantilla('Otro', '#6B7280', 'more_horiz'),
  ];

  static const Map<String, IconData> _iconMap = {
    'home': Icons.home_rounded,
    'restaurant': Icons.restaurant_rounded,
    'directions_car': Icons.directions_car_rounded,
    'receipt_long': Icons.receipt_long_rounded,
    'celebration': Icons.celebration_rounded,
    'savings': Icons.savings_rounded,
    'credit_card': Icons.credit_card_rounded,
    'health_and_safety': Icons.health_and_safety_rounded,
    'school': Icons.school_rounded,
    'more_horiz': Icons.more_horiz_rounded,
    'account_balance_wallet': Icons.account_balance_wallet_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final presupuestoAsync = ref.watch(presupuestoProvider(_mesActual));

    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Presupuesto Base Cero', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            Text(
              formatMes(_mesActual),
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontWeight: FontWeight.w500),
            ),
          ],
        ),
        backgroundColor: AppTheme.bgCard,
        foregroundColor: AppTheme.textPrimary,
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCrearSobre(context),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo Sobre', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: presupuestoAsync.when(
        loading: () => const EstadoCargando(),
        error: (e, _) => EstadoError(error: e),
        data: (estado) => _buildBody(estado),
      ),
    );
  }

  Widget _buildBody(PresupuestoState estado) {
    // Rocky reacciona al estado del presupuesto
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _rockyReact(estado);
    });

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // --- Header con balance ---
        _buildBalanceHeader(estado),
        const SizedBox(height: 20),

        // --- Barra de distribución ---
        _buildDistributionBar(estado),
        const SizedBox(height: 24),

        // --- Lista de sobres ---
        if (estado.sobres.isEmpty)
          _buildEmptyState()
        else
          ...estado.sobres.map((s) => _SobreCard(
            sobre: s,
            iconMap: _iconMap,
            onEdit: () => _showEditarSobre(context, s),
            onDelete: () => _confirmarEliminar(s),
            onRegistrarGasto: () => _showRegistrarGastoSobre(context, s),
            onVerHistorial: () => _showHistorialSobre(context, s),
          )),

        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildBalanceHeader(PresupuestoState estado) {
    final sinAsignar = estado.sinAsignar;
    final isNeg = sinAsignar < -1;
    final isPerfect = sinAsignar.abs() < 1;
    final headerColor = isPerfect
        ? const Color(0xFF00916C)
        : (isNeg ? const Color(0xFFF0325C) : const Color(0xFFE8A100));

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isPerfect
              ? [const Color(0xFF00916C), const Color(0xFF007A5A)]
              : (isNeg
                  ? [const Color(0xFFF0325C), const Color(0xFFC2184A)]
                  : [const Color(0xFFE8A100), const Color(0xFFD97706)]),
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: headerColor.withAlpha(40),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'INGRESOS DEL MES',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1, color: Colors.white.withAlpha(180)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatCOP(estado.ingresosMes),
                    style: AppTheme.monoStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
              Icon(
                isPerfect ? Icons.check_circle_rounded : (isNeg ? Icons.error_rounded : Icons.pending_rounded),
                color: Colors.white,
                size: 36,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  isPerfect ? '¡PRESUPUESTO CUADRADO!' : 'SIN ASIGNAR',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Colors.white.withAlpha(220),
                  ),
                ),
                Text(
                  formatCOP(sinAsignar.abs()),
                  style: AppTheme.monoStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDistributionBar(PresupuestoState estado) {
    if (estado.sobres.isEmpty || estado.ingresosMes <= 0) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'DISTRIBUCIÓN',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 1.2, color: AppTheme.textMuted),
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                ...estado.sobres.map((s) {
                  final frac = s.montoAsignado / estado.ingresosMes;
                  if (frac <= 0) return const SizedBox.shrink();
                  return Expanded(
                    flex: (frac * 1000).round().clamp(1, 1000),
                    child: Container(
                      color: _parseColor(s.color),
                    ),
                  );
                }),
                if (estado.sinAsignar > 0)
                  Expanded(
                    flex: (estado.sinAsignar / estado.ingresosMes * 1000).round().clamp(1, 1000),
                    child: Container(color: AppTheme.borderLight),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        children: [
          Icon(Icons.mail_outline_rounded, size: 48, color: AppTheme.textMuted),
          const SizedBox(height: 12),
          Text(
            'Sin sobres aún',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppTheme.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            'Toca "Nuevo Sobre" para empezar a repartir tus ingresos.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  void _rockyReact(PresupuestoState estado) {
    // Rocky desactivado
  }

  void _showCrearSobre(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CrearSobreSheet(
        plantillas: _plantillas,
        iconMap: _iconMap,
        mesReferencia: _mesActual,
        onCreado: () {
          ref.refrescarDatos();
        },
      ),
    );
  }

  void _showEditarSobre(BuildContext context, Sobre sobre) {
    final controller = TextEditingController(text: sobre.montoAsignado.toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Editar: ${sobre.nombre}'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Monto asignado',
            prefixText: '\$ ',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: () async {
              final monto = double.tryParse(controller.text) ?? 0;
              await SobresRepository.actualizar(sobre.id!, montoAsignado: monto);
              ref.refrescarDatos();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }

  void _confirmarEliminar(Sobre sobre) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar sobre'),
        content: Text('¿Eliminar "${sobre.nombre}"?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF0325C)),
            onPressed: () async {
              await SobresRepository.eliminar(sobre.id!);
              ref.refrescarDatos();
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showRegistrarGastoSobre(BuildContext context, Sobre sobre) {
    final montoCtrl = TextEditingController();
    final conceptoCtrl = TextEditingController();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: EdgeInsets.only(
          left: 20, right: 20, top: 20,
          bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        decoration: BoxDecoration(
          color: AppTheme.bgCard,
          borderRadius: BorderRadius.only(
            topLeft: Radius.circular(24),
            topRight: Radius.circular(24),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.textMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _parseColor(sobre.color).withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(Icons.add_shopping_cart_rounded, color: _parseColor(sobre.color), size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Registrar Gasto en ${sobre.nombre}',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppTheme.textPrimary),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            TextField(
              controller: montoCtrl,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              decoration: InputDecoration(
                labelText: 'Monto del gasto',
                prefixText: '\$ ',
                filled: true,
                fillColor: AppTheme.bgCanvas,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.primary, width: 1.5)),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: conceptoCtrl,
              style: const TextStyle(fontSize: 14),
              decoration: InputDecoration(
                labelText: 'Concepto (Ej: Mercado, Gasolina)',
                filled: true,
                fillColor: AppTheme.bgCanvas,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.primary, width: 1.5)),
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _parseColor(sobre.color),
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  final monto = double.tryParse(montoCtrl.text) ?? 0;
                  if (monto <= 0) return;
                  final concepto = conceptoCtrl.text.trim().isEmpty ? 'Gasto' : conceptoCtrl.text.trim();
                  await SobresRepository.registrarGastoDirecto(sobre.id!, monto, concepto);
                  ref.refrescarDatos();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('DESCONTAR DEL SOBRE', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showHistorialSobre(BuildContext context, Sobre sobre) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgCard,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => _HistorialSobreSheet(
        sobre: sobre,
        onUpdate: () => ref.refrescarDatos(),
      ),
    );
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }
}
