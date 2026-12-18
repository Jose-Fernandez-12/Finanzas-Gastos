import 'package:flutter/material.dart';
import '../widgets/estados.dart';
import '../widgets/abrir_al_iniciar.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../core/theme.dart';
import '../core/local_repository.dart';
import '../providers/suscripciones_provider.dart';

import '../models/suscripcion.dart';

part 'suscripciones/suscripciones_widgets.dart';

class SuscripcionesScreen extends ConsumerStatefulWidget {
  /// Si es true, abre el formulario de "nuevo" al entrar (botón Agregar).
  final bool abrirFormulario;

  const SuscripcionesScreen({super.key, this.abrirFormulario = false});
  @override
  ConsumerState<SuscripcionesScreen> createState() => _SuscripcionesScreenState();
}

class _SuscripcionesScreenState extends ConsumerState<SuscripcionesScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _showForm({Suscripcion? suscripcion}) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgCard,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _FormSuscripcion(
        existente: suscripcion,
        onSave: () => ref.refrescarDatos(),
      ),
    );
  }

  void _confirmDelete(Suscripcion s) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Eliminar suscripcion',
            style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('¿Seguro que deseas eliminar "${s.nombre}"?',
            style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await LocalRepository.instance.deleteSuscripcion(s.id);
              if (mounted) ref.refrescarDatos();
            },
            child: const Text('Eliminar', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final asyncData = ref.watch(suscripcionesProvider);

    return AbrirAlIniciar(
      activo: widget.abrirFormulario,
      alIniciar: () => _showForm(),
      child: Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: AppBar(
        title: Text('Suscripciones',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 20, color: AppTheme.textPrimary)),
        backgroundColor: AppTheme.bgCanvas,
        elevation: 0,
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primary,
          labelColor: AppTheme.primary,
          unselectedLabelColor: AppTheme.textSecondary,
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          tabs: const [
            Tab(text: 'Activas'),
            Tab(text: 'Vencidas / Inactivas'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'fab_suscripciones',
        onPressed: () => _showForm(),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nueva'),
        backgroundColor: AppTheme.primary,
        foregroundColor: Colors.white,
      ),
      body: asyncData.when(
        loading: () => const EstadoCargando(),
        error: (err, _) => EstadoError(error: err),
        data: (lista) {
          final activas  = lista.where((s) => s.activa == 1).toList();
          final inactivas = lista.where((s) => s.activa == 0).toList();

          // Banner resumen
          final double totalMes = activas.fold(0, (sum, s) => sum + s.monto);
          final double totalAnual = activas.fold(0, (sum, s) => sum + s.costoAnual);

          return Column(
            children: [
              // --- Banner resumen ---
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: _BannerResumen(totalMes: totalMes, totalAnual: totalAnual, suscripciones: activas),
              ),

              // --- Tabs ---
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _ListaSuscripciones(
                      lista: activas,
                      emptyMsg: 'Sin suscripciones activas',
                      onEdit: (s) => _showForm(suscripcion: s),
                      onDelete: _confirmDelete,
                      onRegistrarCobro: (s) async {
                        await LocalRepository.instance.registrarCobroSuscripcion(s.id);
                        if (mounted) ref.refrescarDatos();
                      },
                    ),
                    _ListaSuscripciones(
                      lista: inactivas,
                      emptyMsg: 'Sin suscripciones inactivas',
                      onEdit: (s) => _showForm(suscripcion: s),
                      onDelete: _confirmDelete,
                      onRegistrarCobro: null,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
    );
  }
}
