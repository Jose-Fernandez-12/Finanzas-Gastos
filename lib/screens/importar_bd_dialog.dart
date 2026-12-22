import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../core/database_service.dart';
import '../core/formatters.dart';
import '../core/importar_bd_channel.dart';
import '../core/importar_bd_service.dart';
import '../core/theme.dart';
import '../providers/ahorros_provider.dart';
import '../providers/cuentas_cobrar_provider.dart';
import '../providers/dashboard_provider.dart';
import '../providers/datos_version_provider.dart';
import '../providers/logros_provider.dart';
import '../providers/suscripciones_provider.dart';
import '../providers/tarjetas_provider.dart';
import '../providers/virtual_assistant_provider.dart';

/// Incrementa cuando se reemplaza la base completa para reconstruir también
/// pantallas con estado local (p. ej. saldos de cuentas en Finanzas).
class BdImportadaVersion extends Notifier<int> {
  @override
  int build() => 0;

  void marcarImportada() => state++;
}

final bdImportadaVersionProvider =
    NotifierProvider<BdImportadaVersion, int>(BdImportadaVersion.new);

/// Abre la hoja inferior de validación, vista previa y confirmación para
/// importar una base SQLite.
///
/// Si [esArchivoTemporal] es true (por ejemplo, copiado desde Android "Abrir con"
/// en `cacheDir`), el archivo temporal se elimina automáticamente al cerrar el
/// flujo para no dejar residuos.
Future<bool> mostrarDialogoImportarBd(
  BuildContext context, {
  required String rutaArchivo,
  String? nombreArchivo,
  bool esArchivoTemporal = false,
}) async {
  try {
    final resultado = await showModalBottomSheet<ResultadoImportacionBd>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ImportarBdDialog(
        rutaArchivo: rutaArchivo,
        nombreArchivo: nombreArchivo ?? p.basename(rutaArchivo),
      ),
    );

    if (resultado != null && resultado.exito && context.mounted) {
      final nombreRespaldo = resultado.rutaRespaldo != null
          ? p.basename(resultado.rutaRespaldo!)
          : null;
      final detalleRespaldo = nombreRespaldo != null
          ? ' Respaldo guardado: $nombreRespaldo'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppTheme.success,
          behavior: SnackBarBehavior.floating,
          content: Text('${resultado.mensaje}$detalleRespaldo'),
          duration: const Duration(seconds: 5),
        ),
      );
      return true;
    }
    return false;
  } finally {
    if (esArchivoTemporal) {
      await ImportarBdChannel.instance.eliminarTemporal(rutaArchivo);
    }
  }
}

/// Muestra un aviso claro cuando Android entrega un archivo que no se pudo leer
/// antes siquiera de llegar al validador SQLite.
Future<void> mostrarErrorLecturaImportacion(
  BuildContext context, {
  required String mensaje,
  String? nombreArchivo,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _ContenedorHoja(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EncabezadoHoja(
            icono: Icons.error_outline_rounded,
            colorIcono: AppTheme.danger,
            titulo: 'No se pudo abrir el archivo',
            subtitulo: nombreArchivo,
          ),
          const SizedBox(height: AppTheme.espacioLg),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.espacioMd),
            decoration: BoxDecoration(
              color: AppTheme.danger.withAlpha(20),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppTheme.danger.withAlpha(70)),
            ),
            child: Text(
              mensaje,
              style: AppTheme.cuerpo.copyWith(color: AppTheme.textPrimary),
            ),
          ),
          const SizedBox(height: AppTheme.espacioLg),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Entendido'),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Hoja inferior que valida una base SQLite, muestra su resumen frente a los
/// datos actuales, advierte del reemplazo y ejecuta la importación segura.
class ImportarBdDialog extends ConsumerStatefulWidget {
  final String rutaArchivo;
  final String nombreArchivo;

  const ImportarBdDialog({
    super.key,
    required this.rutaArchivo,
    required this.nombreArchivo,
  });

  @override
  ConsumerState<ImportarBdDialog> createState() => _ImportarBdDialogState();
}

class _ImportarBdDialogState extends ConsumerState<ImportarBdDialog> {
  bool _analizando = true;
  bool _importando = false;

  ResultadoValidacionBd? _validacion;
  ResumenBd? _resumenEntrante;
  ResumenBd? _resumenActual;
  String? _carpetaRespaldos;
  String? _errorGeneral;

  @override
  void initState() {
    super.initState();
    _analizar();
  }

  Future<void> _analizar() async {
    final servicio = ImportarBdService.instance;
    try {
      final validacion = await servicio.validar(widget.rutaArchivo);
      if (!mounted) return;

      if (!validacion.esValida) {
        setState(() {
          _validacion = validacion;
          _analizando = false;
        });
        return;
      }

      final resultados = await Future.wait<Object?>([
        servicio.resumen(widget.rutaArchivo),
        servicio.resumenActual(),
        servicio.obtenerRutaCarpetaRespaldos(),
      ]);

      if (!mounted) return;
      setState(() {
        _validacion = validacion;
        _resumenEntrante = resultados[0] as ResumenBd;
        _resumenActual = resultados[1] as ResumenBd;
        _carpetaRespaldos = resultados[2] as String;
        _analizando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorGeneral = 'No se pudo analizar el archivo: $e';
        _analizando = false;
      });
    }
  }

  Future<void> _confirmarImportacion() async {
    if (_importando) return;
    setState(() {
      _importando = true;
      _errorGeneral = null;
    });

    final resultado =
        await ImportarBdService.instance.importar(widget.rutaArchivo);
    if (!mounted) return;

    if (resultado.exito) {
      _refrescarEstadoGlobal();
      Navigator.of(context).pop(resultado);
      return;
    }

    setState(() {
      _importando = false;
      _errorGeneral = resultado.mensaje;
    });
  }

  void _refrescarEstadoGlobal() {
    ref.refrescarDatos();
    ref.read(bdImportadaVersionProvider.notifier).marcarImportada();
    ref.invalidate(dashboardProvider);
    ref.invalidate(tarjetasProvider);
    ref.invalidate(comprasActivasProvider);
    ref.invalidate(todasLasComprasProvider);
    ref.invalidate(ahorrosProvider);
    ref.invalidate(cuentasCobrarProvider);
    ref.invalidate(suscripcionesProvider);
    ref.invalidate(logrosProvider);
    ref.invalidate(virtualAssistantProvider);
  }

  String _formatearTamano(int bytes) {
    if (bytes <= 0) return '0 B';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB';
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_importando,
      child: _ContenedorHoja(
        child: _analizando
            ? _buildCargando()
            : (_validacion != null && !_validacion!.esValida)
                ? _buildInvalida(_validacion!)
                : (_resumenEntrante == null || _resumenActual == null)
                    ? _buildErrorInesperado()
                    : _buildConfirmacion(),
      ),
    );
  }

  Widget _buildCargando() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTheme.espacioXl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: AppTheme.primary),
          const SizedBox(height: AppTheme.espacioLg),
          Text('Verificando base de datos...', style: AppTheme.tituloSeccion),
          const SizedBox(height: AppTheme.espacioXs),
          Text(
            widget.nombreArchivo,
            style: AppTheme.cuerpoSecundario,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildInvalida(ResultadoValidacionBd validacion) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _EncabezadoHoja(
          icono: Icons.gpp_bad_rounded,
          colorIcono: AppTheme.danger,
          titulo: 'Archivo no válido',
          subtitulo: widget.nombreArchivo,
        ),
        const SizedBox(height: AppTheme.espacioLg),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(AppTheme.espacioMd),
          decoration: BoxDecoration(
            color: AppTheme.danger.withAlpha(20),
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            border: Border.all(color: AppTheme.danger.withAlpha(70)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.error_outline_rounded,
                  color: AppTheme.danger, size: 20),
              const SizedBox(width: AppTheme.espacioSm),
              Expanded(
                child: Text(
                  validacion.error ??
                      'El archivo no es una base de datos compatible.',
                  style: AppTheme.cuerpo,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: AppTheme.espacioSm),
        Text(
          'Tus datos actuales no se modificaron.',
          style: AppTheme.cuerpoSecundario,
        ),
        const SizedBox(height: AppTheme.espacioLg),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorInesperado() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _EncabezadoHoja(
          icono: Icons.error_outline_rounded,
          colorIcono: AppTheme.danger,
          titulo: 'No se pudo preparar la importación',
          subtitulo: widget.nombreArchivo,
        ),
        const SizedBox(height: AppTheme.espacioLg),
        Text(
          _errorGeneral ?? 'Ocurrió un error inesperado al leer el archivo.',
          style: AppTheme.cuerpo,
        ),
        const SizedBox(height: AppTheme.espacioLg),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar'),
          ),
        ),
      ],
    );
  }

  Widget _buildConfirmacion() {
    final entrante = _resumenEntrante!;
    final actual = _resumenActual!;
    final validacion = _validacion!;

    final filas = <_FilaComparacion>[
      _FilaComparacion('Ingresos', '${entrante.ingresos}', '${actual.ingresos}'),
      _FilaComparacion(
          'Gastos fijos', '${entrante.gastosFijos}', '${actual.gastosFijos}'),
      _FilaComparacion('Tarjetas', '${entrante.tarjetas}', '${actual.tarjetas}'),
      _FilaComparacion('Compras tarjeta', '${entrante.comprasTarjeta}',
          '${actual.comprasTarjeta}'),
      if (entrante.cuentas != null || actual.cuentas != null)
        _FilaComparacion(
          'Cuentas',
          entrante.cuentas != null ? '${entrante.cuentas}' : 'No incluye',
          actual.cuentas != null ? '${actual.cuentas}' : '0',
        ),
      if (entrante.movimientosCuenta != null ||
          actual.movimientosCuenta != null)
        _FilaComparacion(
          'Movimientos cuenta',
          entrante.movimientosCuenta != null
              ? '${entrante.movimientosCuenta}'
              : 'No incluye',
          actual.movimientosCuenta != null ? '${actual.movimientosCuenta}' : '0',
        ),
      if (entrante.bolsillosAhorro > 0 || actual.bolsillosAhorro > 0)
        _FilaComparacion('Bolsillos ahorro', '${entrante.bolsillosAhorro}',
            '${actual.bolsillosAhorro}'),
      if (entrante.cuentasCobrar > 0 || actual.cuentasCobrar > 0)
        _FilaComparacion('Cuentas por cobrar', '${entrante.cuentasCobrar}',
            '${actual.cuentasCobrar}'),
      if (entrante.suscripciones > 0 || actual.suscripciones > 0)
        _FilaComparacion('Suscripciones', '${entrante.suscripciones}',
            '${actual.suscripciones}'),
      _FilaComparacion(
        'Último ingreso',
        entrante.fechaUltimoIngreso != null
            ? formatFecha(entrante.fechaUltimoIngreso)
            : 'Sin registros',
        actual.fechaUltimoIngreso != null
            ? formatFecha(actual.fechaUltimoIngreso)
            : 'Sin registros',
      ),
    ];

    final rutaRespaldoVisible = _carpetaRespaldos != null
        ? '${_carpetaRespaldos!}/finanzas_YYYYMMDD_HHMMSS.db'
        : 'respaldos/finanzas_YYYYMMDD_HHMMSS.db';

    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _EncabezadoHoja(
            icono: Icons.storage_rounded,
            colorIcono: AppTheme.primary,
            titulo: 'Importar base de datos',
            subtitulo:
                '${widget.nombreArchivo} · ${_formatearTamano(validacion.tamanoBytes)}',
          ),
          if (validacion.requiereMigracion) ...[
            const SizedBox(height: AppTheme.espacioMd),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTheme.espacioMd),
              decoration: BoxDecoration(
                color: AppTheme.bgCardWarm,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.upgrade_rounded,
                      size: 18, color: AppTheme.primaryTexto),
                  const SizedBox(width: AppTheme.espacioSm),
                  Expanded(
                    child: Text(
                      'Base de versión anterior (v${validacion.userVersion}). '
                      'Se migrará automáticamente a v${DatabaseService.schemaVersion} al importar.',
                      style: AppTheme.cuerpoSecundario,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: AppTheme.espacioLg),

          // Comparación Archivo vs. Datos actuales
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.espacioMd),
            decoration: BoxDecoration(
              color: AppTheme.bgCanvas,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text('CONCEPTO', style: AppTheme.etiqueta),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'ARCHIVO',
                        textAlign: TextAlign.right,
                        style: AppTheme.etiqueta
                            .copyWith(color: AppTheme.primaryTexto),
                      ),
                    ),
                    Expanded(
                      flex: 3,
                      child: Text(
                        'ACTUAL',
                        textAlign: TextAlign.right,
                        style: AppTheme.etiqueta,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppTheme.espacioSm),
                Divider(height: 1, color: AppTheme.borderSoft),
                const SizedBox(height: AppTheme.espacioXs),
                for (final fila in filas)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(fila.etiqueta, style: AppTheme.cuerpo),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            fila.entrante,
                            textAlign: TextAlign.right,
                            style: AppTheme.monoStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.primaryTexto,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 3,
                          child: Text(
                            fila.actual,
                            textAlign: TextAlign.right,
                            style: AppTheme.monoStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          const SizedBox(height: AppTheme.espacioMd),

          // Advertencia de reemplazo
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.espacioMd),
            decoration: BoxDecoration(
              color: AppTheme.danger.withAlpha(20),
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppTheme.danger.withAlpha(75)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: AppTheme.danger, size: 20),
                const SizedBox(width: AppTheme.espacioSm),
                Expanded(
                  child: Text(
                    'Esta acción REEMPLAZARÁ todos tus datos actuales con los del archivo seleccionado.',
                    style: AppTheme.cuerpo.copyWith(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: AppTheme.espacioSm),

          // Información de respaldo automático
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(AppTheme.espacioMd),
            decoration: BoxDecoration(
              color: AppTheme.bgCardWarm,
              borderRadius: BorderRadius.circular(AppTheme.radiusSm),
              border: Border.all(color: AppTheme.borderLight),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.shield_outlined,
                    color: AppTheme.success, size: 20),
                const SizedBox(width: AppTheme.espacioSm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Respaldo automático antes de reemplazar',
                        style: AppTheme.cuerpo
                            .copyWith(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: AppTheme.espacioXs),
                      Text(
                        'Se guardará una copia de seguridad en:\n$rutaRespaldoVisible\n'
                        'Se conservan los ${ImportarBdService.maxRespaldos} respaldos más recientes. '
                        'Si algo falla, tus datos se restauran automáticamente.',
                        style: AppTheme.cuerpoSecundario.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (_errorGeneral != null) ...[
            const SizedBox(height: AppTheme.espacioMd),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(AppTheme.espacioMd),
              decoration: BoxDecoration(
                color: AppTheme.danger.withAlpha(24),
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppTheme.danger),
              ),
              child: Text(
                _errorGeneral!,
                style: AppTheme.cuerpo.copyWith(color: AppTheme.danger),
              ),
            ),
          ],

          const SizedBox(height: AppTheme.espacioLg),

          // Botones de acción
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed:
                      _importando ? null : () => Navigator.of(context).pop(),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: AppTheme.borderLight),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    ),
                  ),
                  child: Text(
                    'Cancelar',
                    style: TextStyle(
                      color: AppTheme.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppTheme.espacioMd),
              Expanded(
                child: ElevatedButton(
                  onPressed: _importando ? null : _confirmarImportacion,
                  child: _importando
                      ? SizedBox(
                          height: 18,
                          width: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Theme.of(context).colorScheme.onPrimary,
                          ),
                        )
                      : const Text('Importar'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _FilaComparacion {
  final String etiqueta;
  final String entrante;
  final String actual;
  const _FilaComparacion(this.etiqueta, this.entrante, this.actual);
}

class _ContenedorHoja extends StatelessWidget {
  final Widget child;
  const _ContenedorHoja({required this.child});

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.88;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(
            AppTheme.espacioLg,
            AppTheme.espacioMd,
            AppTheme.espacioLg,
            AppTheme.espacioLg,
          ),
          decoration: BoxDecoration(
            color: AppTheme.bgCard,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppTheme.radiusMd),
            ),
            border: Border(
              top: BorderSide(color: AppTheme.borderLight),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: AppTheme.espacioMd),
                decoration: BoxDecoration(
                  color: AppTheme.borderLight,
                  borderRadius: BorderRadius.circular(AppTheme.radiusPill),
                ),
              ),
              Flexible(child: child),
            ],
          ),
        ),
      ),
    );
  }
}

class _EncabezadoHoja extends StatelessWidget {
  final IconData icono;
  final Color colorIcono;
  final String titulo;
  final String? subtitulo;

  const _EncabezadoHoja({
    required this.icono,
    required this.colorIcono,
    required this.titulo,
    this.subtitulo,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorIcono.withAlpha(24),
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
          ),
          child: Icon(icono, color: colorIcono, size: 22),
        ),
        const SizedBox(width: AppTheme.espacioMd),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: AppTheme.tituloSeccion),
              if (subtitulo != null && subtitulo!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  subtitulo!,
                  style: AppTheme.cuerpoSecundario,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
