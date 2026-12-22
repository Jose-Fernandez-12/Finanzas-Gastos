import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/notification_listener_channel.dart';
import '../../core/theme.dart';
import '../../core/formatters.dart';
import '../../core/transaction_classifier.dart';
import '../../widgets/diseno_g.dart';
import 'gasto_detectado_dialog.dart';

/// Log de notificaciones · sistema G (tablero Open Design): lista de capturas
/// crudas con su estado y acciones para registrar, copiar o limpiar.
class NotificationLogsScreen extends StatefulWidget {
  const NotificationLogsScreen({super.key});

  @override
  State<NotificationLogsScreen> createState() => _NotificationLogsScreenState();
}

class _NotificationLogsScreenState extends State<NotificationLogsScreen> {
  List<Map<String, dynamic>> _logs = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadLogs();
  }

  Future<void> _loadLogs() async {
    setState(() => _loading = true);
    final logs = await NotificationListenerChannel.instance.getRawLogs();
    if (mounted) setState(() { _logs = logs; _loading = false; });
  }

  Future<void> _clearLogs() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        title: Text('Limpiar logs', style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.bold)),
        content: Text('Se eliminaran todos los registros de notificaciones capturadas.',
            style: TextStyle(color: AppTheme.textSecondary)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.negColor, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Limpiar'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await NotificationListenerChannel.instance.clearRawLogs();
      await _loadLogs();
    }
  }

  void _copyLog(Map<String, dynamic> log) {
    final text = '''
App: ${log['app_label'] ?? ''}
Titulo: ${log['titulo'] ?? ''}
Cuerpo: ${log['cuerpo'] ?? ''}
Monto: ${log['monto_detectado'] ?? 'No detectado'}
Comercio: ${log['comercio_detectado'] ?? 'No detectado'}
Tipo: ${log['tipo_tarjeta'] ?? ''}
Fecha: ${log['timestamp'] ?? ''}
''';
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: const Text('Log copiado al portapapeles'), backgroundColor: AppTheme.posColor),
    );
  }

  void _registerFromLog(Map<String, dynamic> log) async {
    final texto = '${log['titulo'] ?? ''} ${log['cuerpo'] ?? ''}';
    double? monto = (log['monto_detectado'] as num?)?.toDouble();
    if (monto == null || monto <= 0) {
      final match = RegExp(r'(?:recibiste|llegó|transferencia|abono|consignación|\$|COP[\s$]*)\s*([\d.,]+)', caseSensitive: false).firstMatch(texto);
      if (match != null) {
        final raw = match.group(1) ?? '';
        final clean = raw.replaceAll(RegExp(r'\.(?=\d{3}(?:\D|$))'), '').replaceAll(',', '.').replaceAll(RegExp(r'\.(?=\d{3}\b)'), '');
        final lim = raw.replaceAll('.', '').replaceAll(',', '');
        monto = double.tryParse(lim) ?? double.tryParse(clean) ?? 0.0;
      }
    }

    String comercio = (log['comercio_detectado'] as String? ?? '').trim();
    if (comercio.isEmpty) {
      final rem = RegExp(r'(?:dinero|transferencia)\s+de\s+(.+?)(?:\s+con|\s*\.|$)', caseSensitive: false).firstMatch(texto);
      if (rem != null) {
        comercio = rem.group(1)!.trim();
      } else {
        comercio = (log['app_label'] as String? ?? 'Notificación').trim();
      }
    }

    String tipo = (log['tipo_tarjeta'] as String? ?? '').trim().toLowerCase();
    if (tipo.isEmpty || tipo == 'desconocido') {
      if (texto.toLowerCase().contains('recibiste') || texto.toLowerCase().contains('llegó dinero')) {
        tipo = 'ingreso';
      } else if (texto.toLowerCase().contains('crédito') || texto.toLowerCase().contains('credito')) {
        tipo = 'credito';
      } else {
        tipo = 'debito';
      }
    }

    final rawData = {
      'app_label': log['app_label'] ?? 'App',
      'package_name': log['package_name'] ?? '',
      'titulo': log['titulo'] ?? '',
      'cuerpo': log['cuerpo'] ?? '',
      'monto': monto ?? 0.0,
      'comercio': comercio,
      'tipo_tarjeta': tipo,
      'timestamp': log['timestamp'] ?? '',
    };

    final classification = await TransactionClassifier.classify(rawData);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => GastoDetectadoDialog(
        rawData: rawData,
        classification: classification,
        pendingIndex: -1,
        onDone: () => _loadLogs(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 4, 16, 32),
        children: [
          GCabeceraSecundaria(
            titulo: 'Log de notificaciones',
            tooltipVolver: 'Volver',
            onVolver: () => Navigator.maybePop(context),
            accion: GIconoBoton(
              icono: Icons.refresh_rounded,
              tooltip: 'Refrescar',
              onTap: _loadLogs,
            ),
          ),
          const SizedBox(height: 8),
          if (_loading)
            Padding(
              padding: EdgeInsets.only(top: 60),
              child: Center(child: CircularProgressIndicator(color: AppTheme.primary)),
            )
          else if (_logs.isEmpty)
            GTarjeta(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.inbox_rounded, size: 40, color: AppTheme.textMuted),
                  const SizedBox(height: 12),
                  Text('No hay logs capturados',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary)),
                  const SizedBox(height: 6),
                  Text('Las notificaciones de tus bancos aparecerán aquí cuando lleguen.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                ],
              ),
            )
          else ...[
            Row(
              children: [
                Expanded(
                  child: Text('${_logs.length} notificaciones capturadas',
                      style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                ),
                TextButton(
                  onPressed: _clearLogs,
                  child: Text('Limpiar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.negColor)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            for (final log in _logs) ...[
              _LogCard(
                log: log,
                onCopy: () => _copyLog(log),
                onRegister: () => _registerFromLog(log),
              ),
              const SizedBox(height: 12),
            ],
          ],
        ],
      ),
    );
  }
}

class _LogCard extends StatelessWidget {
  final Map<String, dynamic> log;
  final VoidCallback onCopy;
  final VoidCallback onRegister;

  const _LogCard({required this.log, required this.onCopy, required this.onRegister});

  @override
  Widget build(BuildContext context) {
    final parseado    = (log['parseado'] as bool?) ?? false;
    final appLabel    = log['app_label']  as String? ?? 'Desconocida';
    final titulo      = log['titulo']     as String? ?? '';
    final cuerpo      = log['cuerpo']     as String? ?? '';
    final monto       = log['monto_detectado'];
    final comercio    = log['comercio_detectado'] as String?;
    final tipoTarjeta = log['tipo_tarjeta']       as String?;
    final timestamp   = log['timestamp']           as String? ?? '';
    final ingreso     = tipoTarjeta == 'ingreso';

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              GPildora(parseado ? 'Parseada' : 'No reconocida',
                  tono: parseado ? GTono.entrada : GTono.neutral,
                  icono: parseado ? Icons.check_circle_rounded : Icons.help_outline_rounded),
              const SizedBox(width: 8),
              Expanded(
                child: Text(appLabel, maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppTheme.textSecondary, fontSize: 13, fontWeight: FontWeight.w600)),
              ),
              Text(timestamp.length > 16 ? timestamp.substring(5, 16) : timestamp,
                  style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
            ],
          ),
          const SizedBox(height: 10),
          if (titulo.isNotEmpty)
            Text(titulo, style: TextStyle(color: AppTheme.textPrimary, fontWeight: FontWeight.w600, fontSize: 15)),
          if (cuerpo.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(cuerpo, style: TextStyle(color: AppTheme.textSecondary, fontSize: 14)),
          ],
          if (parseado) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (monto != null)
                  GPildora(formatCOP((monto as num).toDouble()), tono: ingreso ? GTono.entrada : GTono.salida),
                if (comercio != null && comercio.isNotEmpty)
                  GPildora(comercio, tono: GTono.neutral, icono: ingreso ? Icons.person_rounded : Icons.store_rounded),
                if (tipoTarjeta != null && tipoTarjeta.isNotEmpty)
                  GPildora(tipoTarjeta, tono: GTono.tarjeta),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRegister,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                  label: const Text('Registrar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    minimumSize: const Size(0, 44),
                    side: BorderSide(color: AppTheme.borderStrong),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Copiar log',
                onPressed: onCopy,
                icon: const Icon(Icons.copy_rounded, size: 20),
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.bgCardWarm,
                  minimumSize: const Size(44, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
