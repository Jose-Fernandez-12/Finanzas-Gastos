import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/diseno_g.dart';
import '../widgets/dialogo_g.dart';
import '../widgets/modal_g.dart';
import '../widgets/forma_g.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/database_service.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../providers/presupuesto_provider.dart';

part 'presupuesto/presupuesto_base_cero_widgets.dart';


/// Presupuesto base cero · sistema G (tablero Open Design): estado del mes,
/// reparto del dinero de las cuentas entre sobres y tarjeta por sobre.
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
          skipLoadingOnReload: true,
          loading: () => const EstadoCargando(),
          error: (e, _) => EstadoError(error: e),
          data: (estado) => _buildBody(estado),
        ),
      ),
    );
  }

  Widget _buildBody(PresupuestoState estado) {
    final excedidos = estado.sobres.where((s) => s.disponible < 0).toList();
    final mesPrev = SobresRepository.mesAnteriorDe(_mesActual);
    final countPrev = ref.watch(contarSobresMesProvider(mesPrev)).value ?? 0;

    return ListView(
      padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
      children: [
        GCabeceraSecundaria(
          titulo: 'Presupuesto base cero',
          tooltipVolver: 'Volver',
          onVolver: () => Navigator.maybePop(context),
          accion: countPrev > 0
              ? PopupMenuButton<String>(
                  tooltip: 'Opciones',
                  icon: Icon(Icons.more_vert_rounded, color: AppTheme.textPrimary),
                  color: AppTheme.bgCard,
                  onSelected: (v) {
                    if (v == 'clonar') _showCopiarSobres(context, mesPrev, countPrev);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'clonar',
                      child: Text('Copiar sobres de ${formatMes(mesPrev)}'),
                    ),
                  ],
                )
              : null,
        ),
        const SizedBox(height: 8),

        _buildHero(estado),

        if (estado.sobres.isNotEmpty && estado.disponible > 0) ...[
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
        if (estado.sobres.isEmpty) ...[
          if (countPrev > 0) ...[
            _CopiarMesAnteriorCard(
              mesAnteriorLabel: formatMes(mesPrev),
              cantidadPrevios: countPrev,
              onCopiar: (conRollover) => _clonarSobres(mesPrev, conRollover: conRollover),
            ),
            const SizedBox(height: 12),
          ],
          _buildEmptyState(),
        ] else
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

  /// Héroe de estado: sin asignar (o de más), reservado frente al saldo de las cuentas.
  Widget _buildHero(PresupuestoState estado) {
    final sinAsignar = estado.sinAsignar;
    final disponible = estado.disponible;
    final cuadrado = sinAsignar.abs() < 1;
    final falta = !cuadrado && sinAsignar > 0;

    final (String etiqueta, String sub, GTono tono, IconData icono) = estado.cuentas.isEmpty
        ? ('Sin cuentas', 'Añade tus cuentas en Más → Cuentas para repartir su saldo', GTono.alerta, Icons.pending_rounded)
        : cuadrado
        ? ('Presupuesto cuadrado', 'Cada peso tiene un trabajo', GTono.entrada, Icons.check_rounded)
        : falta
            ? ('Falta por asignar', 'Reparte este dinero en sobres hasta llegar a cero', GTono.alerta, Icons.pending_rounded)
            : ('Sobreasignado', 'Tus sobres suman más de lo que tienes en tus cuentas', GTono.salida, Icons.error_outline_rounded);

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
            valor: disponible > 0 ? (estado.reservado / disponible).clamp(0.0, 1.0) : 0.0,
            color: AppTheme.posColor,
            semantica: 'Reservado en sobres del saldo de tus cuentas',
          ),
          const SizedBox(height: 8),
          Text(
            'En sobres ${formatCOP(estado.reservado)} de ${formatCOP(disponible)} que tienes hoy',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
          if (estado.cuentas.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              estado.cuentas
                  .map((c) => '${c.nombre} ${c.saldo < 0 ? '−' : ''}${formatCOP(c.saldo.abs())}')
                  .join(' · '),
              style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
            ),
          ],
        ],
      ),
    );
  }

  /// Reparto del saldo de las cuentas entre los sobres, con leyenda.
  Widget _buildDistribucion(PresupuestoState estado) {
    final base = estado.sinAsignar > 0 ? estado.disponible : estado.reservado;
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const GEtiqueta('Distribución de tu dinero'),
          const SizedBox(height: 10),
          GReparto(partes: [
            for (final s in estado.sobres) (s.reservado, _parseColor(s.color)),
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
                      '${s.nombre} · ${(s.reservado / base * 100).round()}%',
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
            'Crea sobres para darle un trabajo a cada peso que tienes.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }

  Future<void> _clonarSobres(String mesPrev, {required bool conRollover}) async {
    final copiados = await SobresRepository.clonarDeMesAnterior(
      _mesActual,
      conRollover: conRollover,
    );
    if (!mounted) return;
    ref.refrescarDatos();
    final msg = copiados == 0
        ? 'No había sobres nuevos por copiar de ${formatMes(mesPrev)}.'
        : copiados == 1
            ? 'Se copió 1 sobre de ${formatMes(mesPrev)}${conRollover ? ' con rollover' : ''}.'
            : 'Se copiaron $copiados sobres de ${formatMes(mesPrev)}${conRollover ? ' con rollover' : ''}.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg)),
    );
  }

  void _showCopiarSobres(BuildContext context, String mesPrev, int countPrev) {
    var conRollover = true;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => GHoja(
          titulo: 'Copiar sobres de ${formatMes(mesPrev)}',
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Se copiarán los sobres de ${formatMes(mesPrev)} ($countPrev) que aún no existan en ${formatMes(_mesActual)}. Los existentes no se modifican.',
                  style: AppTheme.cuerpoSecundario,
                ),
                const SizedBox(height: AppTheme.espacioMd),
                SwitchListTile(
                  value: conRollover,
                  onChanged: (v) => setModalState(() => conRollover = v),
                  title: Text('Incluir rollover positivo', style: AppTheme.cuerpo),
                  subtitle: Text(
                    'Suma el saldo disponible (> \$0) de cada sobre del mes anterior.',
                    style: AppTheme.cuerpoSecundario,
                  ),
                  activeThumbColor: AppTheme.primary,
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: AppTheme.espacioLg),
                GAcciones(
                  textoSecundario: 'Cancelar',
                  onSecundario: () => Navigator.pop(ctx),
                  textoPrincipal: 'Copiar sobres',
                  onPrincipal: () async {
                    Navigator.pop(ctx);
                    await _clonarSobres(mesPrev, conRollover: conRollover);
                  },
                ),
              ],
            ),
          ),
        ),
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

  Future<void> _showEditarSobre(BuildContext context, Sobre sobre) async {
    final categorias = await _cargarCategorias();
    if (!context.mounted) return;
    var categoriaId = sobre.categoriaId;
    final controller = TextEditingController(text: sobre.montoAsignado.toStringAsFixed(0));
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.edit_outlined,
          titulo: 'Editar: ${sobre.nombre}',
          contenido: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              GCampo(
                etiqueta: 'Monto asignado',
                child: TextField(
                  controller: controller,
                  keyboardType: TextInputType.number,
                  style: TextStyle(color: AppTheme.textPrimary),
                  decoration: GEntrada.importe(),
                ),
              ),
              const SizedBox(height: AppTheme.espacioLg),
              _SelectorCategoria(categorias: categorias, valor: categoriaId, onChanged: (v) => categoriaId = v),
            ],
          ),
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Guardar',
          onSecundario: () => Navigator.pop(ctx),
          onPrincipal: () async {
            final monto = double.tryParse(controller.text) ?? 0;
            await SobresRepository.actualizar(sobre.id!, montoAsignado: monto, cambiarCategoria: true, categoriaId: categoriaId);
            ref.refrescarDatos();
            if (ctx.mounted) Navigator.pop(ctx);
          },
        ),
      ),
    );
  }

  void _confirmarEliminar(Sobre sobre) async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar sobre',
      detalle: '¿Eliminar "${sobre.nombre}"?',
    );
    if (ok == true) {
      await SobresRepository.eliminar(sobre.id!);
      ref.refrescarDatos();
    }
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
      backgroundColor: Colors.transparent,
      builder: (ctx) => FormaCaja(
        clave: 'sheet',
        fondo: AppTheme.bgCard,
        radio: AppTheme.radiusSheet,
        superiorSolo: true,
        child: _HistorialSobreSheet(
          sobre: sobre,
          onUpdate: () => ref.refrescarDatos(),
        ),
      ),
    );
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }
}
