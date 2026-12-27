import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme.dart';
import 'core/filtro_movimientos.dart';
import 'core/importar_bd_channel.dart';
import 'core/notification_listener_channel.dart';
import 'core/transaction_classifier.dart';
import 'screens/importar_bd_dialog.dart';
import 'screens/dashboard_screen.dart';
import 'screens/movimientos_screen.dart';
import 'screens/finanzas_screen.dart';
import 'screens/mas_screen.dart';
import 'screens/ingresos_screen.dart';
import 'screens/gastos_screen.dart';
import 'screens/tarjetas/tarjetas_screen.dart';
import 'screens/ahorros_screen.dart';
import 'screens/suscripciones_screen.dart';
import 'screens/cuentas_cobrar_screen.dart';
import 'screens/notificaciones/gasto_detectado_dialog.dart';
import 'widgets/custom_bottom_nav.dart';
import 'widgets/forma_g.dart';
import 'widgets/quick_add_sheet.dart';

import 'core/notification_service.dart';
import 'providers/tema_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await initializeDateFormatting('es', null);

  await TemaNotifier.cargar();
  await TemaVisualNotifier.cargar();

  // Mostrar la app cuanto antes; notificaciones, permisos y agenda de alertas van después,
  // para no dejar la pantalla en blanco mientras se consulta la base de datos.
  runApp(
    const ProviderScope(
      child: FinanzasApp(),
    ),
  );
  unawaited(_tareasDeArranque());
}

Future<void> _tareasDeArranque() async {
  final notifService = NotificationService.instance;
  await notifService.init();
  await notifService.requestPermissions();
  await notifService.checkAndNotifyUpcomingPayments();
}

/// Último modo pintado: si cambia (preferencia, sistema o sistema de diseño),
/// hay que repintar el árbol entero (ver [repintarTodo]).
bool? _oscuroPintado;

class FinanzasApp extends ConsumerWidget {
  const FinanzasApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Observa paleta/sistema: al cambiar, MaterialApp recibe los temas nuevos.
    ref.watch(temaVisualProvider);
    return MaterialApp(
      title: 'Mis Finanzas',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ref.watch(temaModoEfectivoProvider),
      debugShowCheckedModeBanner: false,
      home: const MainNavigation(),
      // Rutas para el QuickAddSheet
      routes: {
        '/ingresos/nuevo':         (_) => const IngresosScreen(abrirFormulario: true),
        '/gastos/nuevo':           (_) => const GastosScreen(abrirFormulario: true),
        '/tarjetas/nueva-compra':  (_) => const TarjetasScreen(abrirFormulario: true),
        '/suscripciones/nueva':    (_) => const SuscripcionesScreen(abrirFormulario: true),
        '/ahorros/nueva':          (_) => const AhorrosScreen(abrirFormulario: true),
        '/cuentas-cobrar/nuevo':   (_) => const CuentasCobrarScreen(abrirFormulario: true),
      },
      builder: (context, child) {
        // Los colores de AppTheme leen este valor. Si cambia, se repinta el
        // árbol sin remontarlo (así no se pierde la pila de rutas).
        final oscuro = Theme.of(context).brightness == Brightness.dark;
        AppTheme.oscuro = oscuro;
        if (_oscuroPintado != null && _oscuroPintado != oscuro) repintarTodo();
        _oscuroPintado = oscuro;
        return FondoRaiz(child: child ?? const SizedBox.shrink());
      },
    );
  }
}

class MainNavigation extends ConsumerStatefulWidget {
  const MainNavigation({super.key});
  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> with WidgetsBindingObserver {
  /// Indices mapeados a pantallas reales (FAB en pos. 2 no tiene pantalla)
  /// 0=Inicio, 1=Movimientos, 2=Finanzas, 3=Mas
  int _currentIndex = 0;

  late final List<Widget> _screens = [
    DashboardScreen(
      onNavigate: (i) => setState(() => _currentIndex = i),
    ),
    const MovimientosScreen(),
    const FinanzasScreen(),
    const MasScreen(),
  ];

  // ── Mapeo index de pantalla → contexto del FAB ─────────────
  static const _fabContexts = [
    QuickAddContext.inicio,
    QuickAddContext.movimientos,
    QuickAddContext.finanzas,
    QuickAddContext.mas,
  ];

  // ── Transacciones detectadas ─────────────────────────────────
  bool _isShowingDialog = false;
  StreamSubscription<Map<String, dynamic>>? _transaccionesSub;

  // ── Importación de BD por "Abrir con" ────────────────────────
  bool _isShowingImportDialog = false;
  StreamSubscription<void>? _importSub;

  static const _prefBateriaPedida = 'bateria_exencion_pedida';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _listenForPendingImports();
      await _checkPendingImportFile();
      final canal = NotificationListenerChannel.instance;
      if (!canal.disponible) return;
      await canal.fetchActiveNotifications();
      await _pedirExencionBateriaUnaVez();
      _checkPendingTransactions();
      _listenForRealTimeTransactions();
    });
  }

  /// Pide la exención de optimización de batería solo la primera vez;
  /// antes se pedía en cada arranque mientras el usuario no la aceptara.
  Future<void> _pedirExencionBateriaUnaVez() async {
    final canal = NotificationListenerChannel.instance;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_prefBateriaPedida) ?? false) return;
    if (!await canal.isIgnoringBatteryOptimizations()) {
      await canal.requestIgnoreBatteryOptimizations();
    }
    await prefs.setBool(_prefBateriaPedida, true);
  }

  @override
  void dispose() {
    _importSub?.cancel();
    _transaccionesSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingImportFile();
      if (NotificationListenerChannel.instance.disponible) {
        _checkPendingTransactions();
      }
    }
  }

  void _listenForPendingImports() {
    if (!ImportarBdChannel.instance.disponible) return;
    _importSub = ImportarBdChannel.instance.onArchivoRecibido.listen((_) {
      if (mounted) _checkPendingImportFile();
    });
  }

  Future<void> _checkPendingImportFile() async {
    if (_isShowingImportDialog || !ImportarBdChannel.instance.disponible) return;
    final pendiente = await ImportarBdChannel.instance.getPendingImportFile();
    if (!mounted || pendiente == null) return;
    _isShowingImportDialog = true;
    try {
      if (pendiente.tieneError) {
        await mostrarErrorLecturaImportacion(
          context,
          mensaje: pendiente.error!,
          nombreArchivo: pendiente.nombreMostrar,
        );
      } else if (pendiente.tieneArchivo) {
        await mostrarDialogoImportarBd(
          context,
          rutaArchivo: pendiente.ruta!,
          nombreArchivo: pendiente.nombreMostrar,
          esArchivoTemporal: true,
        );
      }
    } finally {
      _isShowingImportDialog = false;
    }
  }

  Future<void> _checkPendingTransactions() async {
    if (_isShowingDialog) return;
    final pending = await NotificationListenerChannel.instance.getPendingTransactions();
    if (!mounted || _isShowingDialog || pending.isEmpty) return;
    _isShowingDialog = true;
    // Avisos de pagos rechazados que se guardaron antes de tener el filtro.
    final primero = pending.first;
    if (FiltroMovimientos.esPagoRechazado('${primero['titulo']} ${primero['cuerpo']} ${primero['comercio']}')) {
      await NotificationListenerChannel.instance.dismissPendingTransaction(0);
      _isShowingDialog = false;
      return _checkPendingTransactions();
    }
    _showGastoDetectado(primero, 0);
  }

  void _listenForRealTimeTransactions() {
    _transaccionesSub = NotificationListenerChannel.instance.transactionStream.listen((data) {
      if (mounted) _checkPendingTransactions();
    });
  }

  Future<void> _showGastoDetectado(Map<String, dynamic> rawData, int index) async {
    final classification = await TransactionClassifier.classify(rawData);
    if (!mounted) {
      _isShowingDialog = false;
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => GastoDetectadoDialog(
        rawData: rawData,
        pendingIndex: index >= 0 ? index : 0,
        classification: classification,
        onDone: () {
          _isShowingDialog = false;
          _checkPendingTransactions();
        },
      ),
    ).then((_) {
      if (_isShowingDialog) {
        _isShowingDialog = false;
        _checkPendingTransactions();
      }
    });
  }

  // ── Build ────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final importVersion = ref.watch(bdImportadaVersionProvider);
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: KeyedSubtree(
        key: ValueKey(importVersion),
        child: IndexedStack(
          index: _currentIndex,
          children: _screens,
        ),
      ),
      bottomNavigationBar: CustomBottomNav(
        currentIndex: _currentIndex,
        onTabSelected: (i) {
          setState(() => _currentIndex = i);
        },
        onFabTap: () => showQuickAddSheet(context, _fabContexts[_currentIndex]),
      ),
    );
  }
}
