import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/presupuesto_provider.dart';

part 'presupuesto/presupuesto_base_cero_widgets.dart';


/// Presupuesto base cero · sistema G (tablero Open Design): estado del mes,
/// reparto de los ingresos entre sobres y tarjeta por sobre.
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
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: () async => ref.refrescarDatos(),
        child: presupuestoAsync.when(
          loading: () => const EstadoCargando(),
          error: (e, _) => EstadoError(error: e),
          data: (estado) => _buildBody(estado),
        ),
      ),
    );
  }

  Widget _buildBody(PresupuestoState estado) {
    final excedidos = estado.sobres.where((s) => s.disponible < 0).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
      children: [
        GCabeceraSecundaria(
          titulo: 'Presupuesto base cero',
          tooltipVolver: 'Volver',
          onVolver: () => Navigator.maybePop(context),
        ),
        const SizedBox(height: 8),

        _buildHero(estado),

        if (estado.sobres.isNotEmpty && estado.ingresosMes > 0) ...[
          const SizedBox(height: 12),
          _buildDistribucion(estado),
        ],

        if (excedidos.isNotEmpty) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Icon(Icons.error_outline_rounded, size: 18, color: AppTheme.warnColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    excedidos.length == 1
                        ? 'El sobre «${excedidos.first.nombre}» ya se pasó de lo asignado.'
                        : '${excedidos.length} sobres se pasaron de lo asignado.',
                    style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                  ),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 20),
        GSeccion(
          titulo: 'Sobres',
          accionLabel: 'Nuevo sobre',
          onAccion: () => _showCrearSobre(context),
        ),
        const SizedBox(height: 8),
        if (estado.sobres.isEmpty)
          _buildEmptyState()
        else
          for (final s in estado.sobres)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _SobreCard(
                sobre: s,
                iconMap: _iconMap,
                onEdit: () => _showEditarSobre(context, s),
                onDelete: () => _confirmarEliminar(s),
                onRegistrarGasto: () => _showRegistrarGastoSobre(context, s),
                onVerHistorial: () => _showHistorialSobre(context, s),
              ),
            ),
      ],
    );
  }

  /// Héroe de estado: sin asignar (o de más), asignado frente a ingresos.
  Widget _buildHero(PresupuestoState estado) {
    final sinAsignar = estado.sinAsignar;
    final ingresos = estado.ingresosMes;
    final asignado = ingresos - sinAsignar;
    final cuadrado = sinAsignar.abs() < 1;
    final falta = !cuadrado && sinAsignar > 0;

    final (String etiqueta, String sub, GTono tono, IconData icono) = cuadrado
        ? ('Presupuesto cuadrado', 'Cada peso tiene un trabajo', GTono.entrada, Icons.check_rounded)
        : falta
            ? ('Falta por asignar', 'Reparte este dinero en sobres hasta llegar a cero', GTono.alerta, Icons.pending_rounded)
            : ('Sobreasignado', 'Asignaste más de lo que ingresó este mes', GTono.salida, Icons.error_outline_rounded);

    return GHero(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GPildora(etiqueta, tono: tono, icono: icono),
          const SizedBox(height: 14),
          GEtiqueta(sinAsignar < 0 ? 'De más' : 'Sin asignar'),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '${sinAsignar < 0 ? '−' : ''}${formatCOP(sinAsignar.abs())}',
              style: AppTheme.monoStyle(
                color: sinAsignar < 0 ? AppTheme.negColor : AppTheme.heroFg,
                fontSize: 34,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(sub, style: TextStyle(fontSize: 14, color: AppTheme.heroMuted)),
          const SizedBox(height: 14),
          GBarra(
            valor: ingresos > 0 ? (asignado / ingresos).clamp(0.0, 1.0) : 0.0,
            color: AppTheme.posColor,
            semantica: 'Asignado de los ingresos',
          ),
          const SizedBox(height: 8),
          Text(
            'Asignado ${formatCOP(asignado)} de ${formatCOP(ingresos)} · ${formatMes(_mesActual)}',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  /// Reparto de los ingresos entre los sobres, con leyenda.
  Widget _buildDistribucion(PresupuestoState estado) {
    final ingresos = estado.ingresosMes;
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GEtiqueta('Distribución de los ingresos'),
          const SizedBox(height: 10),
          GReparto(partes: [
            for (final s in estado.sobres) (s.montoAsignado, _parseColor(s.color)),
            if (estado.sinAsignar > 0) (estado.sinAsignar, AppTheme.bgCardWarm),
          ]),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              for (final s in estado.sobres)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: _parseColor(s.color), borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${s.nombre} · ${(s.montoAsignado / ingresos * 100).round()}%',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return GTarjeta(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.mail_outline_rounded, size: 40, color: AppTheme.textMuted),
          const SizedBox(height: 12),
          Text(
            'Sin sobres aún',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'Crea sobres para darle un trabajo a cada peso que ingresa.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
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
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.negColor),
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
            topLeft: Radius.circular(AppTheme.radiusSheet),
            topRight: Radius.circular(AppTheme.radiusSheet),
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
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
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
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.primary, width: 1.5)),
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
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.primary, width: 1.5)),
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
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd)),
                ),
                onPressed: () async {
                  final monto = double.tryParse(montoCtrl.text) ?? 0;
                  if (monto <= 0) return;
                  final concepto = conceptoCtrl.text.trim().isEmpty ? 'Gasto' : conceptoCtrl.text.trim();
                  await SobresRepository.registrarGastoDirecto(sobre.id!, monto, concepto);
                  ref.refrescarDatos();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text('DESCONTAR DEL SOBRE', style: TextStyle(color: AppTheme.onPrimary, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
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
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusLg))),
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
