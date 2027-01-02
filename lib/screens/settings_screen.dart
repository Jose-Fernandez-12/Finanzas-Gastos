import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/datos_version_provider.dart';
import '../providers/tema_provider.dart';
import '../core/importar_bd_service.dart';
import '../core/theme.dart';
import '../core/notification_listener_channel.dart';
import '../widgets/diseno_g.dart';
import '../widgets/dialogo_g.dart';
import 'apariencia_screen.dart';
import 'notificaciones/notification_logs_screen.dart';
import 'notificaciones/reglas_comercio_screen.dart';
import 'importar_bd_dialog.dart';

import 'dart:io';
import 'package:path/path.dart' hide context;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

/// Configuración · sistema G (tablero Open Design): apariencia, captura de
/// notificaciones, reglas aprendidas, datos, respaldos y zona de peligro.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _permissionGranted = false;
  bool _loggingEnabled = false;
  bool _loadingPerms = true;
  List<File> _respaldos = const [];
  bool _loadingRespaldos = true;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _cargarRespaldos();
  }

  Future<void> _cargarRespaldos() async {
    try {
      final lista = await ImportarBdService.instance.listarRespaldos();
      if (mounted) {
        setState(() {
          _respaldos = lista;
          _loadingRespaldos = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingRespaldos = false);
    }
  }

  String _etiquetaRespaldo(File f) {
    final nombre = basename(f.path);
    final match = RegExp(r'^finanzas_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})').firstMatch(nombre);
    if (match == null) return nombre;
    return '${match.group(3)}/${match.group(2)}/${match.group(1)} · ${match.group(4)}:${match.group(5)}';
  }

  String _tamanoLegible(File f) {
    try {
      final bytes = f.lengthSync();
      if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
      if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
      return '$bytes B';
    } catch (_) {
      return '';
    }
  }

  Future<void> _restaurarRespaldo(File file) async {
    final etiqueta = _etiquetaRespaldo(file);
    final conf = await showDialog<bool>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.restore_rounded,
          titulo: '¿Restaurar respaldo?',
          detalle: 'Se reemplazará la base actual por la copia del $etiqueta. Antes se guardará un respaldo de seguridad automático.',
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Restaurar',
          onSecundario: () => Navigator.pop(c, false),
          onPrincipal: () => Navigator.pop(c, true),
        ),
      ),
    );
    if (conf != true || !mounted) return;

    final resultado = await ImportarBdService.instance.importar(file.path);
    if (!mounted) return;
    if (resultado.exito) {
      ref.read(bdImportadaVersionProvider.notifier).marcarImportada();
      ref.refrescarDatos();
      await _cargarRespaldos();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: resultado.exito ? AppTheme.success : AppTheme.negColor,
        content: Text(resultado.mensaje),
      ),
    );
  }

  Future<void> _checkPermissions() async {
    final granted = await NotificationListenerChannel.instance.isPermissionGranted();
    final logging = await NotificationListenerChannel.instance.isLoggingEnabled();
    if (mounted) {
      setState(() {
        _permissionGranted = granted;
        _loggingEnabled    = logging;
        _loadingPerms      = false;
      });
    }
  }

  Future<void> _borrarDatos(BuildContext context) async {
    final conf = await showDialog<bool>(
      context: context,
      builder: (c) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.warning_amber_rounded,
          peligro: true,
          titulo: '¿Borrar todos los datos?',
          detalle: 'Esto eliminará la base de datos actual y restaurará los datos de prueba originales la próxima vez que abras la app. La app se cerrará.',
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Sí, borrar todo',
          onSecundario: () => Navigator.pop(c, false),
          onPrincipal: () => Navigator.pop(c, true),
        ),
      ),
    );

    if (conf == true) {
      Directory dir = await getApplicationDocumentsDirectory();
      String path = join(dir.path, 'finanzas.db');
      await deleteDatabase(path);
      exit(0);
    }
  }

  Future<void> _exportData() async {
    try {
      Directory dir = await getApplicationDocumentsDirectory();
      String path = join(dir.path, 'finanzas.db');
      if (await File(path).exists()) {
        await Share.shareXFiles(
          [XFile(path)],
          text: 'Copia de seguridad de Mis Finanzas (finanzas.db)',
        );
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No hay base de datos para exportar')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al exportar: $e')));
      }
    }
  }

  Future<void> _importData() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );
      if (result == null || result.files.isEmpty) return;
      final archivo = result.files.single;
      final backupPath = archivo.path;
      if (backupPath == null || backupPath.isEmpty || !mounted) return;

      await mostrarDialogoImportarBd(
        context,
        rutaArchivo: backupPath,
        nombreArchivo: archivo.name,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al seleccionar archivo: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
        children: [
          GCabeceraSecundaria(
            titulo: 'Configuración',
            tooltipVolver: 'Volver',
            onVolver: () => Navigator.maybePop(context),
          ),

          // ─── Apariencia ─────────────────────────────────────────
          const SizedBox(height: 16),
          GSeccion(titulo: 'Apariencia'),
          const SizedBox(height: 8),
          const _SelectorTema(),
          const SizedBox(height: 10),
          const EntradaAparienciaTile(),

          // ─── Captura automática ─────────────────────────────────
          const SizedBox(height: 20),
          GSeccion(titulo: 'Captura automática'),
          const SizedBox(height: 8),
          GTarjeta(
            padding: EdgeInsets.zero,
            child: _loadingPerms
                ? Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2)))
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FilaInterruptor(
                        titulo: _permissionGranted ? 'Acceso activo' : 'Sin acceso',
                        meta: _permissionGranted
                            ? 'Las notificaciones de pago serán detectadas'
                            : 'Otorga el permiso para detectar gastos',
                        valor: _permissionGranted,
                        onChanged: (val) async {
                          // Siempre abrir la configuración, para apagar o prender.
                          await NotificationListenerChannel.instance.openPermissionSettings();
                          await Future.delayed(const Duration(seconds: 1));
                          _checkPermissions();
                        },
                      ),
                      if (_permissionGranted) ...[
                        Divider(height: 1, color: AppTheme.borderSoft),
                        _FilaInterruptor(
                          titulo: 'Guardar log de notificaciones',
                          meta: 'Registra el texto crudo de cada notificación de pago',
                          valor: _loggingEnabled,
                          onChanged: (val) async {
                            await NotificationListenerChannel.instance.setLoggingEnabled(val);
                            setState(() => _loggingEnabled = val);
                          },
                        ),
                        Divider(height: 1, color: AppTheme.borderSoft),
                        GFila(
                          leading: const GIcono(Icons.list_alt_rounded),
                          titulo: 'Ver log de notificaciones',
                          meta: 'Captura cruda y registro manual',
                          chevron: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const NotificationLogsScreen()),
                          ),
                        ),
                        Divider(height: 1, color: AppTheme.borderSoft),
                        GFila(
                          leading: const GIcono(Icons.document_scanner_rounded, tono: GTono.tarjeta),
                          titulo: 'Escanear notificaciones actuales',
                          meta: 'Busca pagos pendientes en la barra de notificaciones',
                          chevron: true,
                          onTap: () async {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Escaneando notificaciones...')),
                            );
                            await NotificationListenerChannel.instance.fetchActiveNotifications();
                            // Esperar a que el lado nativo cree las transacciones pendientes.
                            await Future.delayed(const Duration(milliseconds: 1000));
                            final pending = await NotificationListenerChannel.instance.getPendingTransactions();
                            if (pending.isEmpty && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('No se encontraron notificaciones de pagos pendientes.')),
                              );
                            } else if (context.mounted) {
                              // El Inicio procesa las pendientes: volvemos a la raíz.
                              Navigator.of(context).popUntil((route) => route.isFirst);
                            }
                          },
                        ),
                      ],
                      Divider(height: 1, color: AppTheme.borderSoft),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Apps soportadas', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary)),
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final a in const ['Google Pay', 'Nu', 'Bancolombia', 'Rappi Pay', 'Nequi', 'Davivienda'])
                                  GPildora(a, tono: GTono.neutral),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),

          // ─── Reglas aprendidas ──────────────────────────────────
          const SizedBox(height: 12),
          GLista(
            filas: [
              GFila(
                leading: const GIcono(Icons.auto_fix_high_rounded, tono: GTono.tarjeta),
                titulo: 'Reglas aprendidas',
                meta: 'Comercios y categorías automáticas',
                chevron: true,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ReglasComercioScreen()),
                ),
              ),
            ],
          ),

          // ─── Tus datos ──────────────────────────────────────────
          const SizedBox(height: 20),
          GSeccion(titulo: 'Tus datos'),
          const SizedBox(height: 8),
          GTarjeta(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Exporta tu base de datos para guardarla en otro lugar o impórtala si cambiaste de dispositivo o reinstalaste la app.',
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 14, height: 1.5),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: _estiloSecundario(),
                        icon: const Icon(Icons.upload_file_rounded, size: 18),
                        label: const Text('Exportar'),
                        onPressed: _exportData,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: _estiloSecundario(),
                        icon: const Icon(Icons.download_rounded, size: 18),
                        label: const Text('Importar'),
                        onPressed: _importData,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // ─── Respaldos locales ──────────────────────────────────
          const SizedBox(height: 20),
          GSeccion(titulo: 'Respaldos locales'),
          const SizedBox(height: 8),
          if (_loadingRespaldos)
            GTarjeta(
              child: Center(
                child: CircularProgressIndicator(color: AppTheme.primary, strokeWidth: 2),
              ),
            )
          else if (_respaldos.isEmpty)
            GTarjeta(
              child: Text(
                'Aún no hay respaldos automáticos locales. Se crean antes de cada importación.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 14),
              ),
            )
          else
            GLista(
              filas: [
                for (final f in _respaldos)
                  GFila(
                    leading: const GIcono(Icons.history_rounded, tono: GTono.neutral),
                    titulo: _etiquetaRespaldo(f),
                    meta: _tamanoLegible(f),
                    trailing: Text(
                      'Restaurar',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.primaryTexto,
                      ),
                    ),
                    onTap: () => _restaurarRespaldo(f),
                  ),
              ],
            ),

          // ─── Zona de peligro ────────────────────────────────────
          const SizedBox(height: 20),
          GSeccion(titulo: 'Zona de peligro'),
          const SizedBox(height: 8),
          GTarjeta(
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: AppTheme.negColor,
                minimumSize: const Size.fromHeight(48),
                side: BorderSide(color: AppTheme.borderStrong),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
              ),
              icon: const Icon(Icons.delete_forever_rounded),
              label: const Text('Borrar todos los datos', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
              onPressed: () => _borrarDatos(context),
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle _estiloSecundario() => OutlinedButton.styleFrom(
        foregroundColor: AppTheme.textPrimary,
        minimumSize: const Size(0, 48),
        side: BorderSide(color: AppTheme.borderStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
      );
}

/// Fila con interruptor (título, nota y switch).
class _FilaInterruptor extends StatelessWidget {
  final String titulo;
  final String meta;
  final bool valor;
  final ValueChanged<bool> onChanged;

  const _FilaInterruptor({required this.titulo, required this.meta, required this.valor, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return GFila(
      titulo: titulo,
      meta: meta,
      trailing: Switch(
        value: valor,
        activeTrackColor: AppTheme.primary.withAlpha(120),
        activeThumbColor: AppTheme.primary,
        onChanged: onChanged,
      ),
    );
  }
}

/// Selector Sistema / Claro / Oscuro con el segmentado de G.
class _SelectorTema extends ConsumerWidget {
  const _SelectorTema();

  static const _modos = [ThemeMode.system, ThemeMode.light, ThemeMode.dark];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final modo = ref.watch(temaProvider);
    return GSegmentado(
      opciones: const ['Sistema', 'Claro', 'Oscuro'],
      seleccionado: _modos.indexOf(modo),
      onSelect: (i) => ref.read(temaProvider.notifier).cambiar(_modos[i]),
    );
  }
}
