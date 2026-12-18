import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferencia de tema: seguir al sistema, claro u oscuro. Se guarda en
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
