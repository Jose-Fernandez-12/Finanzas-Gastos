import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import '../widgets/diseno_g.dart';
import '../widgets/dialogo_g.dart';
import '../widgets/forma_g.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/formatters.dart';
import '../core/local_repository.dart';
import '../providers/suscripciones_provider.dart';

import '../models/suscripcion.dart';

part 'suscripciones/suscripciones_widgets.dart';

/// Suscripciones · sistema G (tablero Open Design): gasto mensual y anual,
/// lista de activas o inactivas y alta.
class SuscripcionesScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const SuscripcionesScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<SuscripcionesScreen> createState() => _SuscripcionesScreenState();
}

class _SuscripcionesScreenState extends ConsumerState<SuscripcionesScreen> {
  int _vista = 0; // 0 = activas, 1 = inactivas

  void _showForm({Suscripcion? suscripcion}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FormaCaja(
        clave: 'sheet',
        fondo: AppTheme.bgCard,
        radio: AppTheme.radiusSheet,
        superiorSolo: true,
        child: _FormSuscripcion(
          existente: suscripcion,
          onSave: () => ref.refrescarDatos(),
        ),
      ),
    );
  }

  Future<void> _confirmDelete(Suscripcion s) async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar suscripción',
      detalle: '¿Seguro que deseas eliminar "${s.nombre}"?',
    );
    if (ok != true) return;
    await LocalRepository.instance.deleteSuscripcion(s.id);
    if (mounted) ref.refrescarDatos();
  }

  Future<void> _registrarCobro(Suscripcion s) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await LocalRepository.instance.registrarCobroSuscripcion(s.id);
      if (mounted && s.tarjetaId != null) {
        messenger.showSnackBar(SnackBar(
          content: Text('${s.nombre} cargada a la tarjeta'),
          backgroundColor: AppTheme.colorAlDia,
        ));
      }
    } catch (e) {
      if (mounted) {
        messenger.showSnackBar(SnackBar(
          content: Text('No se pudo registrar: $e'),
          backgroundColor: AppTheme.colorGastos,
        ));
      }
    }
    if (mounted) ref.refrescarDatos();
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(suscripcionesProvider);

    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: RefreshIndicator(
          color: AppTheme.primary,
          onRefresh: () async => ref.refrescarDatos(),
          child: asyncData.when(
            skipLoadingOnReload: true,
            loading: () => const EstadoCargando(),
            error: (err, _) => EstadoError(error: err),
            data: (lista) {
              final hoy = DateTime.now();
              final activas = lista.where((s) => s.activa == 1).toList();
              final inactivas = lista.where((s) => s.activa == 0).toList();
              final promosPorVencer = activas.where((s) => s.promoVencePronto(hoy)).toList();
              final totalMes = activas.fold<double>(0, (sum, s) => sum + s.costoMensual);
              final totalAnual = activas.fold<double>(0, (sum, s) => sum + s.costoAnual);
              final mostradas = _vista == 0 ? activas : inactivas;

              return ListView(
                padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
                children: [
                  GCabeceraSecundaria(
                    titulo: 'Suscripciones',
                    tooltipVolver: 'Volver',
                    onVolver: () => Navigator.maybePop(context),
                  ),
                  const SizedBox(height: 8),

                  GHero(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GEtiqueta('Gasto mensual total'),
                        const SizedBox(height: 6),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            formatCOP(totalMes),
                            style: AppTheme.monoStyle(color: AppTheme.heroFg, fontSize: 34, fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${formatCOP(totalAnual)} al año · ${activas.length} ${activas.length == 1 ? 'activa' : 'activas'}',
                          style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 20),
                  GSegmentado(
                    opciones: const ['Activas', 'Inactivas'],
                    seleccionado: _vista,
                    onSelect: (i) => setState(() => _vista = i),
                  ),

                  const SizedBox(height: 16),
                  if (_vista == 0 && promosPorVencer.isNotEmpty) ...[
                    GAviso(
                      icono: Icons.warning_amber_rounded,
                      tono: GTono.alerta,
                      titulo: promosPorVencer.length == 1
                          ? '1 promoción vence en ≤15 días'
                          : '${promosPorVencer.length} promociones vencen en ≤15 días',
                      meta: promosPorVencer
                          .map((s) => '${s.nombre} → ${formatCOP(s.montoFuturo!)}')
                          .join(' · '),
                      onTap: () => _showForm(suscripcion: promosPorVencer.first),
                    ),
                    const SizedBox(height: 12),
                  ],
                  GSeccion(
                    titulo: _vista == 0 ? 'Activas' : 'Vencidas e inactivas',
                    accionLabel: 'Nueva',
                    onAccion: () => _showForm(),
                  ),
                  const SizedBox(height: 8),
                  if (mostradas.isEmpty)
                    GTarjeta(
                      child: Text(
                        _vista == 0 ? 'Sin suscripciones activas. Registra una con «Nueva».' : 'Sin suscripciones inactivas.',
                        style: TextStyle(fontSize: 14, color: AppTheme.textSecondary),
                      ),
                    )
                  else
                    GLista(filas: [
                      for (final s in mostradas)
                        _FilaSuscripcion(
                          suscripcion: s,
                          onEdit: () => _showForm(suscripcion: s),
                          onDelete: () => _confirmDelete(s),
                          onRegistrarCobro: _vista == 0 ? () => _registrarCobro(s) : null,
                        ),
                    ]),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}
