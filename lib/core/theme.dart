import 'dart:ui' show FontFeature;

import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

import 'nivel_riesgo.dart';

/// Paleta de colores y tema principal de la app.
/// Versión de prueba: paleta «Mandarina y teal» + forma «iOS nativo» (tablero de Open Design).
class AppTheme {
  // ──────────────────────────────────────────────────────────────
  // ACENTO PRINCIPAL  (mandarina #F2630C)
  // ──────────────────────────────────────────────────────────────
  static const Color primary     = Color(0xFFF2630C); // Mandarina
  static const Color primaryDark = Color(0xFFD85405); // Mandarina profundo
  static const Color primaryMid  = Color(0xFFFF7A22); // Mandarina medio (gradiente)
  static const Color primaryLight= Color(0xFFFF8A3D); // Mandarina claro (gradiente)

  /// Alias para compatibilidad con codigo existente que usaba `accent`
  static const Color accent      = primary;
  static const Color secondary   = Color(0xFF00938D); // Teal (acento de la paleta)

  // ──────────────────────────────────────────────────────────────
  // COLORES SEMANTICOS FINANCIEROS
  // ──────────────────────────────────────────────────────────────
  // Salen de la misma familia que la marca: verde teal, coral/frambuesa y dorado.
  static const Color colorIngresos    = Color(0xFF00916C); // Verde teal
  static const Color colorGastos      = Color(0xFFF0325C); // Frambuesa
  static const Color colorDeudas      = Color(0xFFE8A100); // Dorado
  static const Color colorAhorros     = Color(0xFF00938D); // Teal
  static const Color colorMora        = Color(0xFFF0325C);
  static const Color colorAlDia       = Color(0xFF00916C);
  static const Color colorCancelado   = Color(0xFF7A6C64);

  // Semaforo rapido
  static const Color success = Color(0xFF00916C);
  static const Color warn    = Color(0xFFE8A100);
  static const Color danger  = Color(0xFFF0325C);

  // ──────────────────────────────────────────────────────────────
  // ESCALA DE RIESGO CREDITICIO
  // ──────────────────────────────────────────────────────────────
  static const Color riesgoBajo     = Color(0xFF00916C);
  static const Color riesgoModerado = Color(0xFFE8A100);
  static const Color riesgoAlto     = Color(0xFFF0325C);
  static const Color riesgoCritico  = Color(0xFFC2184A);

  // ──────────────────────────────────────────────────────────────
  // FONDOS Y SUPERFICIES  (tinte lila suave)
  // ──────────────────────────────────────────────────────────────
  // Estos colores cambian con el modo oscuro, por eso son getters y no
  // constantes. [oscuro] lo fija el `builder` de MaterialApp según el tema
  // activo, y el árbol completo se reconstruye al cambiar.
  static bool oscuro = false;

  // iOS: gris agrupado de fondo y tarjetas blancas encima
  static Color get bgCanvas    => oscuro ? const Color(0xFF140E0A) : const Color(0xFFF1EDEA); // Fondo agrupado
  static Color get bgCard      => oscuro ? const Color(0xFF1F1712) : const Color(0xFFFFFFFF); // Superficie
  static Color get bgCardWarm  => oscuro ? const Color(0xFF2B211A) : const Color(0xFFEFEBE8); // Superficie 2
  static Color get bgCardLight => bgCardWarm; // Alias de bgCardWarm
  static Color get surfaceColor=> bgCardWarm; // Inputs y hover

  // Alias de compatibilidad
  static Color get bgDark => bgCanvas;

  // ──────────────────────────────────────────────────────────────
  // BORDES
  // ──────────────────────────────────────────────────────────────
  static Color get borderLight => oscuro ? const Color(0xFF3A2C23) : const Color(0xFFE0D8D2); // Borde general
  static Color get borderSoft  => oscuro ? const Color(0xFF2B211A) : const Color(0xFFEAE4DF); // Borde suave (cards)

  // ──────────────────────────────────────────────────────────────
  // TEXTO  (contraste ≥ 4.5:1 sobre todos los fondos, en ambos modos)
  // ──────────────────────────────────────────────────────────────
  static Color get textPrimary   => oscuro ? const Color(0xFFFBF1EA) : const Color(0xFF1F1611);
  static Color get textSecondary => oscuro ? const Color(0xFFE0CFC3) : const Color(0xFF4A3A32);
  static Color get textMuted     => oscuro ? const Color(0xFFB09C8F) : const Color(0xFF6B5A50);

  /// Acento para texto/enlaces: la mandarina base necesita un tono más profundo
  /// sobre blanco y uno más claro sobre oscuro para pasar contraste 4,5:1.
  static Color get primaryTexto  => oscuro ? const Color(0xFFFFB183) : const Color(0xFFB44200);

  // ──────────────────────────────────────────────────────────────
  // TINTAS SEMÁNTICAS (sistema G · paleta Mandarina, tablero Open Design)
  // ──────────────────────────────────────────────────────────────
  static Color get accentSoft => oscuro ? const Color(0x2EFF8A3D) : const Color(0xFFFFE6D4);
  static Color get posColor   => oscuro ? const Color(0xFF2CE0B4) : const Color(0xFF00765F);
  static Color get posSoft    => oscuro ? const Color(0x2E2CE0B4) : const Color(0xFFD4F5EC);
  static Color get negColor   => oscuro ? const Color(0xFFFF7A96) : const Color(0xFFC2184A);
  static Color get negSoft    => oscuro ? const Color(0x2EFF7A96) : const Color(0xFFFFE1E8);
  static Color get warnColor  => oscuro ? const Color(0xFFFFC24D) : const Color(0xFF8F5B00);
  static Color get warnSoft   => oscuro ? const Color(0x2EFFC24D) : const Color(0xFFFDEED4);
  static Color get borderStrong => oscuro ? const Color(0xFF554134) : const Color(0xFFCBC0B8);

  /// Texto e icono sobre el acento mandarina (contraste ≥ 4,5:1; el blanco no pasa).
  static const Color onPrimary = Color(0xFF2B1000);

  /// Segmentos del reparto del ingreso (hero de Inicio).
  static Color get segGastos => oscuro ? const Color(0xFFFF7A96) : const Color(0xFFFF7A5C);
  static Color get segCuotas => oscuro ? const Color(0xFFFFC24D) : const Color(0xFFFFC24D);
  static Color get segLibre  => oscuro ? const Color(0xFF2CE0B4) : const Color(0xFF2CE0B4);

  // Color de marca especial
  static const Color brandWhatsapp = Color(0xFF25D366);

  // ──────────────────────────────────────────────────────────────
  // GRADIENTES
  // ──────────────────────────────────────────────────────────────

  /// Gradiente hero de la app (health card, hero cards)
  static const LinearGradient heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFD85405),
      Color(0xFFF2630C),
      Color(0xFFFF8A3D),
    ],
    stops: [0.0, 0.5, 1.0],
  );

  /// Gradiente por defecto para tarjetas sin color válido
  static const LinearGradient cardDefaultGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFFD85405),
      Color(0xFFF2630C),
      Color(0xFFFFA367),
    ],
    stops: [0.0, 0.6, 1.0],
  );

  // ──────────────────────────────────────────────────────────────
  // SOMBRAS
  // ──────────────────────────────────────────────────────────────

  /// Sombra del FAB central
  static List<BoxShadow> get fabShadow => [
    BoxShadow(
      color: primary.withAlpha(89), // ~35% opacidad
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  // ──────────────────────────────────────────────────────────────
  // TEMA MATERIAL
  // ──────────────────────────────────────────────────────────────

  /// Tema claro principal (Gradient Design System)
  static ThemeData get lightTheme => _construirTema(false);

  /// Tema oscuro con la misma identidad púrpura.
  static ThemeData get darkTheme => _construirTema(true);

  static ThemeData _construirTema(bool modoOscuro) {
    final previo = oscuro;
    oscuro = modoOscuro; // los getters de color leen este valor mientras se arma el tema
    try {
      return _temaActual(modoOscuro);
    } finally {
      oscuro = previo;
    }
  }

  static ThemeData _temaActual(bool modoOscuro) {
    final base = modoOscuro ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
    return base.copyWith(
      brightness: modoOscuro ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bgCanvas,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        // iOS: deslizamiento lateral nativo en todas las plataformas
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS:     CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS:   CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux:   CupertinoPageTransitionsBuilder(),
      }),
      colorScheme: (modoOscuro ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary:   primary,
        secondary: secondary,
        surface:   bgCard,
        onSurface: textPrimary,
        error:     colorGastos,
      ),
      // Tipografía del sistema (como iOS): sin fuentes descargadas
      textTheme: base.textTheme.apply(
        bodyColor:    textPrimary,
        displayColor: textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgCanvas,
        elevation:       0,
        centerTitle:     false,
        iconTheme:       IconThemeData(color: textPrimary),
        titleTextStyle:  TextStyle(
          color:      textPrimary,
          fontSize:   20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
        ),
      ),
      cardTheme: CardThemeData(
        color:        bgCard,
        elevation:    0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: borderSoft, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled:          true,
        fillColor:       bgCardWarm,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   BorderSide(color: borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide:   const BorderSide(color: primary, width: 2),
        ),
        labelStyle:   TextStyle(color: textSecondary),
        hintStyle:    TextStyle(color: textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: const Color(0xFF2B1000),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          elevation: 0,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Color(0xFF2B1000),
        shape: CircleBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: bgCard,
        indicatorColor: const Color(0x1FF2630C), // ~12% opacidad del primary
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, letterSpacing: -0.2),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor:      bgCard,
        selectedItemColor:    primary,
        unselectedItemColor:  textMuted,
        type:                 BottomNavigationBarType.fixed,
        elevation:            0,
      ),
      dividerTheme: DividerThemeData(
        color: borderSoft,
        thickness: 1,
      ),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // UTILIDADES
  // ──────────────────────────────────────────────────────────────

  /// Estilo tipografico JetBrains Mono para cifras y montos monetarios
  static TextStyle monoStyle({
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
  }) {
    // iOS: la misma fuente del sistema, con cifras de ancho fijo para alinear montos
    return TextStyle(
      color:         color ?? textPrimary,
      fontSize:      fontSize ?? 16,
      fontWeight:    fontWeight ?? FontWeight.w600,
      letterSpacing: letterSpacing ?? -0.4,
      fontFeatures:  const [FontFeature.tabularFigures()],
    );
  }

  /// Gradiente para las tarjetas de credito basado en color hex
  static LinearGradient cardGradient(String hex) {
    final color = _hexToColor(hex);
    return LinearGradient(
      begin: Alignment.topLeft,
      end:   Alignment.bottomRight,
      colors: [color, color.withAlpha(200)],
    );
  }

  static Color _hexToColor(String hex) {
    hex = hex.replaceAll('#', '');
    if (hex.length == 6) hex = 'FF$hex';
    return Color(int.parse(hex, radix: 16));
  }

  /// Ajusta un color de marca/categoría usado como texto o icono para que se
  /// lea sobre el fondo actual (p. ej. la RappiCard negra en modo oscuro).
  static Color legible(Color c) {
    final l = c.computeLuminance();
    if (oscuro && l < 0.12) return Color.lerp(c, Colors.white, 0.65)!;
    if (!oscuro && l > 0.8) return Color.lerp(c, Colors.black, 0.45)!;
    return c;
  }

  /// Color segun nivel de riesgo
  static Color colorPorRiesgo(String nivel) => NivelRiesgo.parse(nivel).color;

  // ──────────────────────────────────────────────────────────────
  // ESCALA TIPOGRAFICA
  // Usar estos estilos en lugar de `fontSize:` sueltos. Hoy conviven ~20
  // tamaños distintos; la idea es migrar pantalla a pantalla a esta escala.
  // ──────────────────────────────────────────────────────────────

  /// Cifra protagonista de una pantalla (28).
  static TextStyle get display => TextStyle(
      fontSize: 28, fontWeight: FontWeight.w800, color: textPrimary, letterSpacing: -0.5);

  /// Título de pantalla (20).
  static TextStyle get titulo => TextStyle(
      fontSize: 20, fontWeight: FontWeight.w700, color: textPrimary, letterSpacing: -0.3);

  /// Título de sección o tarjeta (16).
  static TextStyle get tituloSeccion => TextStyle(
      fontSize: 16, fontWeight: FontWeight.w700, color: textPrimary);

  /// Acción secundaria junto a un título ("Ver todo") (13).
  static TextStyle get accionSeccion => TextStyle(
      fontSize: 13, fontWeight: FontWeight.w600, color: primaryTexto);

  /// Texto normal (14).
  static TextStyle get cuerpo => TextStyle(
      fontSize: 14, fontWeight: FontWeight.w400, color: textPrimary);

  /// Texto de apoyo (13).
  static TextStyle get cuerpoSecundario => TextStyle(
      fontSize: 13, fontWeight: FontWeight.w500, color: textSecondary);

  /// Etiqueta en mayúsculas sobre una cifra (12). Tamaño mínimo para texto
  /// informativo; evitar 10–11 salvo en la barra de navegación.
  static TextStyle get etiqueta => TextStyle(
      fontSize: 12, fontWeight: FontWeight.w600, color: textSecondary, letterSpacing: 0.4);

  // ──────────────────────────────────────────────────────────────
  // ESPACIADO
  // ──────────────────────────────────────────────────────────────
  static const double espacioXs = 4.0;
  static const double espacioSm = 8.0;
  static const double espacioMd = 12.0;
  static const double espacioLg = 16.0;
  static const double espacioXl = 24.0;

  /// Margen lateral estándar de las pantallas.
  static const double margenPantalla = espacioLg;

  // ──────────────────────────────────────────────────────────────
  // RADIOS DE BORDE ESTANDAR
  // ──────────────────────────────────────────────────────────────
  static const double radiusSm  = 10.0;
  static const double radiusMd  = 14.0;
  static const double radiusLg  = 22.0;
  static const double radiusPill = 999.0;
}
