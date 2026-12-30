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

/// Id de la paleta elegida. Se guarda en SharedPreferences y se aplica a
/// [AppTheme] en el mismo instante en que cambia.
class PaletaNotifier extends Notifier<String> {
  static const _clave = 'tema_paleta';

  /// Valor leído en `main()` antes de `runApp`.
  static String inicial = AppTheme.paletaPorDefecto;

  static Future<void> cargar() async {
    final prefs = await SharedPreferences.getInstance();
    // Un id guardado que ya no existe cae a la paleta por defecto.
    inicial = AppTheme.paletaPorId(prefs.getString(_clave) ?? AppTheme.paletaPorDefecto).id;
    // De cuando se podía elegir otro diseño además de la paleta.
    await prefs.remove('tema_sistema');
    await prefs.remove('tema_version');
  }

  @override
  String build() {
    AppTheme.activar(inicial);
    return inicial;
  }

  Future<void> elegir(String id) async {
    if (id == state) return;
    AppTheme.activar(id);
    state = id;
    repintarTodo();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_clave, id);
  }
}

final paletaProvider = NotifierProvider<PaletaNotifier, String>(PaletaNotifier.new);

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
