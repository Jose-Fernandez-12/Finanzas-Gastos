import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'nivel_riesgo.dart';

/// Paleta de colores y tema principal de la app (Gradient Design System — Finanzas)
class AppTheme {
  // ──────────────────────────────────────────────────────────────
  // ACENTO PRINCIPAL  (purpura #7C3AED — unico acento de la app)
  // ──────────────────────────────────────────────────────────────
  static const Color primary     = Color(0xFF7C3AED); // Purpura principal
  static const Color primaryDark = Color(0xFF6D28D9); // Purpura profundo
  static const Color primaryMid  = Color(0xFF990FFA); // Purpura medio (gradiente)
  static const Color primaryLight= Color(0xFFA855F7); // Purpura claro (gradiente)

  /// Alias para compatibilidad con codigo existente que usaba `accent`
  static const Color accent      = primary;
  static const Color secondary   = Color(0xFF0D9488); // Teal (uso puntual)

  // ──────────────────────────────────────────────────────────────
  // COLORES SEMANTICOS FINANCIEROS
  // ──────────────────────────────────────────────────────────────
  static const Color colorIngresos    = Color(0xFF10B981); // Green
  static const Color colorGastos      = Color(0xFFEF4444); // Red
  static const Color colorDeudas      = Color(0xFFF59E0B); // Amber
  static const Color colorAhorros     = Color(0xFF3B82F6); // Blue
  static const Color colorMora        = Color(0xFFEF4444);
  static const Color colorAlDia       = Color(0xFF10B981);
  static const Color colorCancelado   = Color(0xFF6B7280);

  // Semaforo rapido
  static const Color success = Color(0xFF10B981);
  static const Color warn    = Color(0xFFF59E0B);
  static const Color danger  = Color(0xFFEF4444);

  // ──────────────────────────────────────────────────────────────
  // ESCALA DE RIESGO CREDITICIO
  // ──────────────────────────────────────────────────────────────
  static const Color riesgoBajo     = Color(0xFF10B981);
  static const Color riesgoModerado = Color(0xFFF59E0B);
  static const Color riesgoAlto     = Color(0xFFEF4444);
  static const Color riesgoCritico  = Color(0xFFDC2626);

  // ──────────────────────────────────────────────────────────────
  // FONDOS Y SUPERFICIES  (tinte lila suave)
  // ──────────────────────────────────────────────────────────────
  // Estos colores cambian con el modo oscuro, por eso son getters y no
  // constantes. [oscuro] lo fija el `builder` de MaterialApp según el tema
  // activo, y el árbol completo se reconstruye al cambiar.
  static bool oscuro = false;

  static Color get bgCanvas    => oscuro ? const Color(0xFF120E19) : const Color(0xFFF7F3FF); // Fondo general
  static Color get bgCard      => oscuro ? const Color(0xFF1C1727) : const Color(0xFFFFFFFF); // Superficie
  static Color get bgCardWarm  => oscuro ? const Color(0xFF261F35) : const Color(0xFFEFE7FF); // Superficie lila
  static Color get bgCardLight => bgCardWarm; // Alias de bgCardWarm
  static Color get surfaceColor=> bgCardWarm; // Inputs y hover

  // Alias de compatibilidad
  static Color get bgDark => bgCanvas;

  // ──────────────────────────────────────────────────────────────
  // BORDES
  // ──────────────────────────────────────────────────────────────
  static Color get borderLight => oscuro ? const Color(0xFF3A3049) : const Color(0xFFDDD2F2); // Borde general
  static Color get borderSoft  => oscuro ? const Color(0xFF2C2439) : const Color(0xFFEEE6FB); // Borde suave (cards)

  // ──────────────────────────────────────────────────────────────
  // TEXTO  (contraste ≥ 4.5:1 sobre todos los fondos, en ambos modos)
  // ──────────────────────────────────────────────────────────────
  static Color get textPrimary   => oscuro ? const Color(0xFFF3EEFB) : const Color(0xFF191225);
  static Color get textSecondary => oscuro ? const Color(0xFFC9BEDB) : const Color(0xFF443856);
  static Color get textMuted     => oscuro ? const Color(0xFFA398B6) : const Color(0xFF6B5E7E);

  /// Acento para texto/enlaces: el púrpura base tiene poco contraste en oscuro.
  static Color get primaryTexto  => oscuro ? const Color(0xFFA78BFA) : primary;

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
      Color(0xFF7C3AED),
      Color(0xFF990FFA),
      Color(0xFFA855F7),
    ],
    stops: [0.0, 0.5, 1.0],
  );

  /// Gradiente por defecto para tarjetas sin color válido
  static const LinearGradient cardDefaultGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [
      Color(0xFF7C3AED),
      Color(0xFF990FFA),
      Color(0xFFC084FC),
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
      colorScheme: (modoOscuro ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary:   primary,
        secondary: secondary,
        surface:   bgCard,
        onSurface: textPrimary,
        error:     colorGastos,
      ),
      textTheme: GoogleFonts.interTextTheme(base.textTheme).apply(
        bodyColor:    textPrimary,
        displayColor: textPrimary,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bgCanvas,
        elevation:       0,
        centerTitle:     false,
        iconTheme:       IconThemeData(color: textPrimary),
        titleTextStyle:  GoogleFonts.inter(
          color:      textPrimary,
          fontSize:   20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
      ),
      cardTheme: CardThemeData(
        color:        bgCard,
        elevation:    0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: borderSoft, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled:          true,
        fillColor:       bgCardWarm,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:   BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:   BorderSide(color: borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide:   const BorderSide(color: primary, width: 2),
        ),
        labelStyle:   TextStyle(color: textSecondary),
        hintStyle:    TextStyle(color: textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          textStyle: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15),
          elevation: 0,
        ),
      ),
      floatingActionButtonTheme: const FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: Colors.white,
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: bgCard,
        indicatorColor: Color(0x197C3AED), // ~10% opacidad del primary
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
    return GoogleFonts.jetBrainsMono(
      color:         color ?? textPrimary,
      fontSize:      fontSize ?? 16,
      fontWeight:    fontWeight ?? FontWeight.w600,
      letterSpacing: letterSpacing ?? -0.5,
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
      fontSize: 12, fontWeight: FontWeight.w700, color: textSecondary, letterSpacing: 0.4);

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
  static const double radiusSm  = 12.0;
  static const double radiusMd  = 20.0;
  static const double radiusLg  = 32.0;
  static const double radiusPill = 999.0;
}
