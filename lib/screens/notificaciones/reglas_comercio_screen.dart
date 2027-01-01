import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/dao/cuentas_dao.dart';
import '../../core/dao/reglas_comercio_dao.dart';
import '../../core/local_repository.dart';
import '../../core/theme.dart';
import '../../providers/datos_version_provider.dart';
import '../../widgets/dialogo_g.dart';
import '../../widgets/diseno_g.dart';
import '../../widgets/estados.dart';

/// Gestión de reglas aprendidas de comercios/remitentes (`reglas_comercio`).
class ReglasComercioScreen extends ConsumerStatefulWidget {
  const ReglasComercioScreen({super.key});

  @override
  ConsumerState<ReglasComercioScreen> createState() => _ReglasComercioScreenState();
}

class _ReglasComercioScreenState extends ConsumerState<ReglasComercioScreen> {
  List<Map<String, dynamic>> _reglas = const [];
  Map<int, String> _categoriasGasto = const {};
  Map<int, String> _categoriasIngreso = const {};
  Map<int, String> _cuentas = const {};
  bool _cargando = true;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final results = await Future.wait([
        ReglasComercioDao.instance.listar(),
        LocalRepository.instance.getCategoriasGasto(),
        LocalRepository.instance.getCategoriasIngreso(),
        CuentasDao.cuentasConSaldo(),
      ]);
      if (!mounted) return;
      final catsG = List<Map<String, dynamic>>.from(
        (results[1] as Map<String, dynamic>)['data'] ?? const [],
      );
      final catsI = List<Map<String, dynamic>>.from(
        (results[2] as Map<String, dynamic>)['data'] ?? const [],
      );
      final cuentas = results[3] as List<Map<String, dynamic>>;

      setState(() {
        _reglas = results[0] as List<Map<String, dynamic>>;
        _categoriasGasto = {
          for (final c in catsG) (c['id'] as num).toInt(): '${c['nombre']}',
        };
        _categoriasIngreso = {
          for (final c in catsI) (c['id'] as num).toInt(): '${c['nombre']}',
        };
        _cuentas = {
          for (final c in cuentas) (c['id'] as num).toInt(): '${c['nombre']}',
        };
        _cargando = false;
        _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _cargando = false;
        _error = e;
      });
    }
  }

  String _etiquetaTipo(String tipoRaw) {
    final tipo = tipoRaw.toLowerCase();
    if (tipo == 'ingreso') return 'Ingreso';
    if (tipo == 'credito') return 'Tarjeta';
    return 'Gasto';
  }

  GTono _tonoTipo(String tipoRaw) {
    final tipo = tipoRaw.toLowerCase();
    if (tipo == 'ingreso') return GTono.entrada;
    if (tipo == 'credito') return GTono.tarjeta;
    return GTono.salida;
  }

  String _metaRegla(Map<String, dynamic> r) {
    final tipoRaw = '${r['tipo'] ?? 'gasto'}';
    final esIngreso = tipoRaw.toLowerCase() == 'ingreso';
    final catId = (r['categoria_id'] as num?)?.toInt();
    final cuentaId = (r['cuenta_id'] as num?)?.toInt();
    final esFijo = r['es_fijo'] == 1;

    final catNombre = catId == null
        ? null
        : (esIngreso ? _categoriasIngreso[catId] : _categoriasGasto[catId]);
    final cuentaNombre = cuentaId == null ? null : _cuentas[cuentaId];

    return [
      _etiquetaTipo(tipoRaw),
      ?catNombre,
      ?cuentaNombre,
      if (esFijo) 'Fijo' else if (r['es_fijo'] == 0) 'Variable',
    ].join(' · ');
  }

  Future<void> _confirmarEliminar(Map<String, dynamic> regla) async {
    final patron = '${regla['patron'] ?? ''}';
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: 'Eliminar regla',
      detalle: '¿Dejar de clasificar automáticamente "$patron"?',
    );
    if (ok != true || !mounted) return;
    await ReglasComercioDao.instance.eliminar((regla['id'] as num).toInt());
    if (!mounted) return;
    ref.refrescarDatos();
    await _cargar();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Regla "$patron" eliminada')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        color: AppTheme.primary,
        onRefresh: _cargar,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(
            16,
            MediaQuery.of(context).padding.top + 4,
            16,
            32,
          ),
          children: [
            GCabeceraSecundaria(
              titulo: 'Reglas aprendidas',
              onVolver: () => Navigator.maybePop(context),
              accion: GIconoBoton(
                icono: Icons.refresh_rounded,
                tooltip: 'Actualizar',
                onTap: _cargar,
              ),
            ),
            const SizedBox(height: 8),
            GHero(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const GEtiqueta('Automatización de comercios'),
                  const SizedBox(height: 6),
                  Text(
                    '${_reglas.length} ${_reglas.length == 1 ? 'regla activa' : 'reglas activas'}',
                    style: AppTheme.monoStyle(
                      color: AppTheme.heroFg,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Se aplican automáticamente al detectar avisos bancarios.',
                    style: TextStyle(fontSize: 14, color: AppTheme.heroMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (_cargando)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: EstadoCargando(),
              )
            else if (_error != null)
              EstadoError(error: _error, onReintentar: _cargar)
            else if (_reglas.isEmpty)
              const EstadoVacio(
                icono: Icons.auto_awesome_outlined,
                mensaje: 'Aún no hay reglas aprendidas. Cuando clasifiques comercios o avisos, aparecerán aquí.',
              )
            else ...[
              const GSeccion(titulo: 'Comercios y remitentes'),
              const SizedBox(height: 8),
              GLista(
                filas: [
                  for (final r in _reglas)
                    GFila(
                      leading: GIcono(
                        Icons.rule_rounded,
                        tono: _tonoTipo('${r['tipo'] ?? 'gasto'}'),
                      ),
                      titulo: '${r['patron'] ?? ''}',
                      meta: _metaRegla(r),
                      trailing: IconButton(
                        tooltip: 'Eliminar regla',
                        icon: Icon(Icons.delete_outline_rounded, color: AppTheme.negColor, size: 20),
                        onPressed: () => _confirmarEliminar(r),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
