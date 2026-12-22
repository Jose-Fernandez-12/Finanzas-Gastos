import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/tema_provider.dart';
import '../core/theme.dart';
import '../core/notification_listener_channel.dart';
import '../widgets/diseno_g.dart';
import 'apariencia_screen.dart';
import 'notificaciones/notification_logs_screen.dart';

import 'dart:io';
import 'package:path/path.dart' hide context;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:share_plus/share_plus.dart';
import 'package:file_picker/file_picker.dart';

/// Configuración · sistema G (tablero Open Design): apariencia, captura de
/// notificaciones, datos y zona de peligro.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _permissionGranted = false;
  bool _loggingEnabled = false;
  bool _loadingPerms = true;

  @override
  void initState() {
    super.initState();
    _checkPermissions();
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
      builder: (c) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Borrar todos los datos?', style: TextStyle(color: AppTheme.textPrimary)),
        content: Text(
          'Esto eliminara la base de datos actual y restaurara los datos de prueba originales la proxima vez que abras la app. La app se cerrara.',
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.negColor, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Si, borrar todo'),
          ),
        ],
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
      if (result != null && result.files.single.path != null) {
        final backupPath = result.files.single.path!;

        if (!mounted) return;
        final conf = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
            backgroundColor: AppTheme.bgCard,
            title: Text('¿Importar copia de seguridad?', style: TextStyle(color: AppTheme.textPrimary)),
            content: Text('Esto reemplazará todos tus datos actuales con los del archivo seleccionado. La app se cerrará para aplicar los cambios.', style: TextStyle(color: AppTheme.textSecondary)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: AppTheme.onPrimary),
                onPressed: () => Navigator.pop(c, true),
                child: const Text('Importar'),
              ),
            ],
          ),
        );

        if (conf == true) {
          Directory dir = await getApplicationDocumentsDirectory();
          String targetPath = join(dir.path, 'finanzas.db');

          await deleteDatabase(targetPath);
          await File(backupPath).copy(targetPath);

          exit(0);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al importar: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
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
