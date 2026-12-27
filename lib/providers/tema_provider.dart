import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';

/// Preferencia de modo: seguir al sistema, claro u oscuro. Se guarda en
/// SharedPreferences y se lee antes de arrancar para no parpadear.
class TemaNotifier extends Notifier<ThemeMode> {
  static const _clave = 'tema_modo';

  /// Valor leído en `main()` antes de `runApp`.
  static ThemeMode inicial = ThemeMode.system;

  static Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    inicial = ThemeMode.values.firstWhere(
      (m) => m.name == prefs.getString(_clave),
      orElse: () => ThemeMode.system,
    );
  }

  @override
  ThemeMode build() => inicial;

  Future<void> cambiar(ThemeMode modo) async {
    state = modo;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave, modo.name);
  }
}

final temaProvider = NotifierProvider<TemaNotifier, ThemeMode>(TemaNotifier.new);

/// Elección visual: paleta (`'7'`, `'9'`..`'18'`) + sistema de diseño (`'actual'`, `'a'`..`'q'`).
class EleccionTema {
  final String paletaId;
  final String sistemaId;
  const EleccionTema({required this.paletaId, required this.sistemaId});

  static const porDefecto = EleccionTema(
    paletaId: AppTheme.paletaPorDefecto,
    sistemaId: AppTheme.sistemaPorDefecto,
  );

  EleccionTema copyWith({String? paletaId, String? sistemaId}) => EleccionTema(
        paletaId: paletaId ?? this.paletaId,
        sistemaId: sistemaId ?? this.sistemaId,
      );

  @override
  bool operator ==(Object other) =>
      other is EleccionTema && other.paletaId == paletaId && other.sistemaId == sistemaId;

  @override
  int get hashCode => Object.hash(paletaId, sistemaId);
}

/// Paleta y sistema elegidos. Se persisten en SharedPreferences y se aplican a
/// [AppTheme] en el mismo instante en que cambian.
class TemaVisualNotifier extends Notifier<EleccionTema> {
  static const _clavePaleta = 'tema_paleta';
  static const _claveSistema = 'tema_sistema';
  static const _claveVersion = 'tema_version';

  /// 2: Vidrio pasa a ser el diseño de la app y se retiran las paletas 1–6 y 8.
  static const _version = 2;

  /// Valor leído en `main()` antes de `runApp`.
  static EleccionTema inicial = EleccionTema.porDefecto;

  static Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    // Una sola vez: quien ya tenía otro diseño guardado pasa a Vidrio. Después
    // puede volver a elegir el que quiera y se respeta.
    if ((prefs.getInt(_claveVersion) ?? 1) < _version) {
      await prefs.remove(_claveSistema);
      await prefs.setInt(_claveVersion, _version);
    }
    inicial = EleccionTema(
      paletaId: _validarPaleta(prefs.getString(_clavePaleta)),
      sistemaId: _validarSistema(prefs.getString(_claveSistema)),
    );
  }

  /// Un id guardado que ya no existe en los datos cae al valor por defecto.
  static String _validarPaleta(String? id) =>
      id != null && AppTheme.paletaPorId(id).id == id ? id : AppTheme.paletaPorDefecto;

  static String _validarSistema(String? id) =>
      id != null && AppTheme.sistemaPorId(id).id == id ? id : AppTheme.sistemaPorDefecto;

  @override
  EleccionTema build() {
    AppTheme.activar(inicial.paletaId, inicial.sistemaId);
    return inicial;
  }

  Future<void> elegirPaleta(String id) => _aplicar(state.copyWith(paletaId: id));

  Future<void> elegirSistema(String id) => _aplicar(state.copyWith(sistemaId: id));

  Future<void> restablecer() => _aplicar(EleccionTema.porDefecto);

  Future<void> _aplicar(EleccionTema nueva) async {
    if (nueva == state) return;
    AppTheme.activar(nueva.paletaId, nueva.sistemaId);
    state = nueva;
    repintarTodo();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clavePaleta, nueva.paletaId);
    await prefs.setString(_claveSistema, nueva.sistemaId);
  }
}

final temaVisualProvider =
    NotifierProvider<TemaVisualNotifier, EleccionTema>(TemaVisualNotifier.new);

/// Los colores de [AppTheme] son getters que se leen durante `build`. Al cambiar
/// de tema, marca TODO el árbol como sucio para que cada widget vuelva a leerlos.
/// No se remonta nada: el estado de pantallas y la pila de rutas se conservan.
void repintarTodo() {
  WidgetsBinding.instance.addPostFrameCallback((_) {
    final raiz = WidgetsBinding.instance.rootElement;
    if (raiz == null) return;
    void visitar(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visitar);
    }

    visitar(raiz);
  });
  WidgetsBinding.instance.scheduleFrame();
}

final temaModoEfectivoProvider = Provider<ThemeMode>((ref) {
  // Los sistemas con modo forzado (siempreOscuro) ignoran la preferencia de modo.
  ref.watch(temaVisualProvider);
  if (AppTheme.sistema.siempreOscuro) return ThemeMode.dark;
  return ref.watch(temaProvider);
});
