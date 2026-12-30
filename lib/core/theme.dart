import 'package:flutter/material.dart';

import 'design_tokens_datos.dart' as datos;
import 'design_tokens_modelo.dart';
import '../widgets/transicion_pagina.dart';
import 'nivel_riesgo.dart';

/// Paleta de colores y tema principal de la app.
///
/// Los colores salen de la PALETA activa; la tipografía, los radios y las sombras,
/// de Vidrio, el diseño de la app.
class AppTheme {
  // ──────────────────────────────────────────────────────────────
  // SELECCIÓN ACTIVA
  // ──────────────────────────────────────────────────────────────
  static const String paletaPorDefecto = '7'; // Bermellón

  static PaletaTokens _paleta = paletaPorId(paletaPorDefecto);
  static const SistemaTokens _sistema = datos.kVidrio;

  /// Paleta activa (la fija [activar]).
  static PaletaTokens get paleta => _paleta;

  /// Cambia la paleta activa. Quien llama debe repintar el árbol.
  static void activar(String paletaId) {
    _paleta = paletaPorId(paletaId);
    _coloresClaro.clear();
    _coloresOscuro.clear();
  }

  static PaletaTokens paletaPorId(String id) {
    final lista = datos.kPaletas;
    for (final p in lista) {
      if (p.id == id) return p;
    }
    return lista.firstWhere((p) => p.id == paletaPorDefecto, orElse: () => lista.first);
  }

  /// Todas las paletas disponibles.
  static List<PaletaTokens> get todasLasPaletas => datos.kPaletas;

  /// Fuentes de la app. En tests se desactivan.
  static bool usarFuentes = true;

  /// Modo oscuro efectivo. Lo fija el `builder` de MaterialApp según el tema activo.
  static bool oscuro = false;

  /// Valor de un token en el modo activo (cae al claro si falta en oscuro). En
  /// claro, Vidrio cambia algunos por otro token de la paleta (`aliasClaro`).
  static Color _c(String clave) => (oscuro ? _coloresOscuro : _coloresClaro)[clave] ??= _resolver(clave);

  /// Colores ya resueltos del tema activo: cada widget pide varios por
  /// construcción y resolverlos analiza texto CSS. Se vacían al cambiar de tema.
  static final Map<String, Color> _coloresClaro = {};
  static final Map<String, Color> _coloresOscuro = {};

  static Color _resolver(String clave) {
    if (!oscuro) return _paleta.claro[_sistema.aliasClaro[clave] ?? clave] ?? const Color(0xFFFF00FF);
    return _paleta.oscuro[clave] ?? _paleta.claro[clave] ?? const Color(0xFFFF00FF);
  }

  // ──────────────────────────────────────────────────────────────
  // ACENTO PRINCIPAL
  // ──────────────────────────────────────────────────────────────
  static Color get primary     => _c('accent');
  static Color get primaryDark => _c('accent-hover');
  static Color get primaryMid  => primary;
  static Color get primaryLight => Color.lerp(primary, Colors.white, 0.2)!;

  /// Alias para compatibilidad con codigo existente que usaba `accent`
  static Color get accent      => primary;
  static Color get secondary   => _c('ch-2');

  // ──────────────────────────────────────────────────────────────
  // GRÁFICAS (ch-1..ch-6, barra, resaltado y rejilla de la paleta)
  // ──────────────────────────────────────────────────────────────
  /// Serie `i` (1..6) de la paleta activa, para `fl_chart` y leyendas.
  static Color chart(int i) => _c('ch-${i.clamp(1, 6)}');
  static Color get chartBar => _c('ch-bar');
  static Color get chartHi  => _c('ch-hi');
  static Color get grid     => _c('grid');

  /// Sombra neutra: tinta de la paleta en claro, negro en oscuro (no se tiñe).
  static Color sombra(int alpha) => (oscuro ? const Color(0xFF000000) : _c('text')).withAlpha(alpha);

  // ──────────────────────────────────────────────────────────────
  // COLORES SEMANTICOS FINANCIEROS
  // ──────────────────────────────────────────────────────────────
  static Color get colorIngresos  => posColor;
  static Color get colorGastos    => negColor;
  static Color get colorDeudas    => warnColor;
  static Color get colorAhorros   => _c('ch-2');
  static Color get colorMora      => negColor;
  static Color get colorAlDia     => posColor;
  static Color get colorCancelado => textMuted;

  // Semaforo rapido
  static Color get success => posColor;
  static Color get warn    => warnColor;
  static Color get danger  => negColor;

  // ──────────────────────────────────────────────────────────────
  // ESCALA DE RIESGO CREDITICIO
  // ──────────────────────────────────────────────────────────────
  static Color get riesgoBajo     => posColor;
  static Color get riesgoModerado => warnColor;
  static Color get riesgoAlto     => negColor;
  static Color get riesgoCritico  => _c('neg-strong');

  // ──────────────────────────────────────────────────────────────
  // FONDOS Y SUPERFICIES
  // ──────────────────────────────────────────────────────────────
  static Color get bgCanvas     => oscuro ? _c('bg') : (_paleta.pasos['p-bg-paper'] ?? _c('bg'));
  static Color get bgCard       => _c('surface');
  static Color get bgCardWarm   => _c('surface-2');
  static Color get bgCardLight  => bgCardWarm; // Alias de bgCardWarm
  static Color get surfaceColor => bgCardWarm; // Inputs y hover

  // Alias de compatibilidad
  static Color get bgDark => bgCanvas;

  // ──────────────────────────────────────────────────────────────
  // BORDES
  // ──────────────────────────────────────────────────────────────
  static Color get borderLight  => _c('border');
  static Color get borderSoft   => Color.lerp(_c('border'), bgCard, 0.5)!;
  static Color get borderStrong => Color.lerp(_c('border'), textPrimary, 0.3)!;

  /// Grosor del borde de tarjeta.
  static double get bordeTarjeta => _sistema.bordeTarjeta;

  // ──────────────────────────────────────────────────────────────
  // TEXTO
  // ──────────────────────────────────────────────────────────────
  static Color get textPrimary   => _c('text');
  static Color get textSecondary => _c('text-2');
  static Color get textMuted     => _c('muted');

  /// Acento para texto/enlaces (la paleta ya trae el tono con contraste suficiente).
  static Color get primaryTexto  => _c('accent-text');

  // ──────────────────────────────────────────────────────────────
  // TINTAS SEMÁNTICAS
  // ──────────────────────────────────────────────────────────────
  static Color get accentSoft => _c('accent-soft');
  static Color get posColor   => _c('pos');
  static Color get posSoft    => _c('pos-soft');
  static Color get negColor   => _c('neg');
  static Color get negSoft    => _c('neg-soft');
  static Color get warnColor  => _c('warn');
  static Color get warnSoft   => _c('warn-soft');

  /// Texto e icono sobre el acento (contraste ≥ 4,5:1 según la paleta).
  static Color get onPrimary => _c('on-accent');

  /// Segmentos del reparto del ingreso (hero de Inicio).
  static Color get segGastos => _c('seg-1');
  static Color get segCuotas => _c('seg-2');
  static Color get segLibre  => _c('seg-3');

  // Color de marca especial
  static const Color brandWhatsapp = Color(0xFF25D366);

  // ──────────────────────────────────────────────────────────────
  // HÉROE  (cristal claro en claro; superficie oscura en oscuro)
  // ──────────────────────────────────────────────────────────────
  static Color get heroBg    => _c('hero-bg');
  static Color get heroFg    => _c('hero-fg');
  static Color get heroMuted => _c('hero-muted');
  static Color get heroNum   => _c('hero-num');
  static Color get heroTrack => _c('hero-track');

  // ──────────────────────────────────────────────────────────────
  // GRADIENTES
  // ──────────────────────────────────────────────────────────────

  /// Gradiente hero de la app (health card, hero cards)
  static LinearGradient get heroGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryDark, primary, primaryLight],
    stops: const [0.0, 0.5, 1.0],
  );

  /// Gradiente por defecto para tarjetas sin color válido
  static LinearGradient get cardDefaultGradient => LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryDark, primary, Color.lerp(primary, Colors.white, 0.35)!],
    stops: const [0.0, 0.6, 1.0],
  );

  // ──────────────────────────────────────────────────────────────
  // FORMA: radios, sombras, FAB
  // ──────────────────────────────────────────────────────────────
  static double get radiusSm   => _sistema.rSm;
  static double get radiusMd   => _sistema.rMd;
  static double get radiusLg   => _sistema.rLg;
  static double get radiusBtn  => _sistema.rBtn;
  static double get radiusSheet => _sistema.rSheet;
  static double get radiusCc   => _sistema.rCc;
  static const double radiusPill = 999.0;

  /// Desplazamiento vertical del FAB (negativo = sube por encima de la barra).
  static double get fabLift => _sistema.fabLift;

  // ──────────────────────────────────────────────────────────────
  // TEMA MATERIAL
  // ──────────────────────────────────────────────────────────────

  /// Tema claro principal
  static ThemeData get lightTheme => _construirTema(false);

  /// Tema oscuro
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
    final radioBoton = BorderRadius.circular(radiusBtn);
    final radioSm = BorderRadius.circular(radiusSm);
    return base.copyWith(
      brightness: modoOscuro ? Brightness.dark : Brightness.light,
      scaffoldBackgroundColor: bgCanvas,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {
        // iOS: deslizamiento lateral nativo en todas las plataformas, con la
        // página nueva opaca (si no, se cruzaba con la de atrás).
        TargetPlatform.android: TransicionPaginaOpaca(),
        TargetPlatform.iOS:     TransicionPaginaOpaca(),
        TargetPlatform.macOS:   TransicionPaginaOpaca(),
        TargetPlatform.windows: TransicionPaginaOpaca(),
        TargetPlatform.linux:   TransicionPaginaOpaca(),
      }),
      colorScheme: (modoOscuro ? const ColorScheme.dark() : const ColorScheme.light()).copyWith(
        primary:   primary,
        onPrimary: onPrimary,
        secondary: secondary,
        secondaryContainer: accentSoft,
        onSecondaryContainer: primaryTexto,
        surface:   bgCard,
        onSurface: textPrimary,
        error:     colorGastos,
      ),
      textTheme: _textTheme(base.textTheme),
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
          borderRadius: BorderRadius.circular(radiusMd),
          side: BorderSide(color: borderSoft, width: 1),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled:          true,
        fillColor:       bgCardWarm,
        border: OutlineInputBorder(
          borderRadius: radioSm,
          borderSide:   BorderSide(color: borderLight),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: radioSm,
          borderSide:   BorderSide(color: borderSoft),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: radioSm,
          borderSide:   BorderSide(color: primary, width: 2),
        ),
        labelStyle:   TextStyle(color: textSecondary),
        hintStyle:    TextStyle(color: textMuted),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: radioBoton),
          textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
          elevation: 0,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: primary,
        foregroundColor: onPrimary,
        shape: const CircleBorder(),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: 64,
        backgroundColor: bgCard,
        indicatorColor: primary.withAlpha(31), // ~12% opacidad del primary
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
  // TIPOGRAFÍA
  // ──────────────────────────────────────────────────────────────

  /// Las familias están declaradas en pubspec.yaml: listas desde el primer fotograma.
  static TextStyle _fuente(TextStyle estilo, String familia) =>
      usarFuentes ? estilo.copyWith(fontFamily: familia) : estilo;

  static FontWeight _peso(int w) => FontWeight.values[((w ~/ 100) - 1).clamp(0, 8)];

  static TextTheme _textTheme(TextTheme t0) {
    final t = t0.apply(bodyColor: textPrimary, displayColor: textPrimary);
    TextStyle? fam(TextStyle? s, String f) => s == null ? null : _fuente(s, f);
    final fd = _sistema.fontDisplay;
    final fb = _sistema.fontBody;
    return t.copyWith(
      displayLarge:  fam(t.displayLarge, fd),
      displayMedium: fam(t.displayMedium, fd),
      displaySmall:  fam(t.displaySmall, fd),
      headlineLarge: fam(t.headlineLarge, fd),
      headlineMedium: fam(t.headlineMedium, fd),
      headlineSmall: fam(t.headlineSmall, fd),
      titleLarge:    fam(t.titleLarge, fb),
      titleMedium:   fam(t.titleMedium, fb),
      titleSmall:    fam(t.titleSmall, fb),
      bodyLarge:     fam(t.bodyLarge, fb),
      bodyMedium:    fam(t.bodyMedium, fb),
      bodySmall:     fam(t.bodySmall, fb),
      labelLarge:    fam(t.labelLarge, fb),
      labelMedium:   fam(t.labelMedium, fb),
      labelSmall:    fam(t.labelSmall, fb),
    );
  }

  // ──────────────────────────────────────────────────────────────
  // UTILIDADES
  // ──────────────────────────────────────────────────────────────

  /// Estilo tipografico para cifras y montos monetarios (familia numérica).
  static TextStyle monoStyle({
    Color? color,
    double? fontSize,
    FontWeight? fontWeight,
    double? letterSpacing,
  }) {
    final size = fontSize ?? 16;
    return _fuente(
      TextStyle(
        color:         color ?? textPrimary,
        fontSize:      size,
        fontWeight:    fontWeight ?? _peso(_sistema.numWeight),
        letterSpacing: letterSpacing ?? _sistema.numTrack * size,
        fontFeatures:  const [FontFeature.tabularFigures()],
      ),
      _sistema.fontNum,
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
  static TextStyle get display => _fuente(TextStyle(
      fontSize: 28, fontWeight: _peso(_sistema.displayWeight), color: textPrimary,
      letterSpacing: _sistema.displayTrack * 28), _sistema.fontDisplay);

  /// Título de pantalla (20).
  static TextStyle get titulo => _fuente(TextStyle(
      fontSize: 20, fontWeight: _peso(_sistema.h2Weight), color: textPrimary,
      letterSpacing: _sistema.displayTrack * 20), _sistema.fontDisplay);

  /// Título de sección o tarjeta (16).
  static TextStyle get tituloSeccion => _fuente(TextStyle(
      fontSize: 16, fontWeight: _peso(_sistema.h2Weight), color: textPrimary), _sistema.fontDisplay);

  /// Acción secundaria junto a un título ("Ver todo") (13).
  static TextStyle get accionSeccion => _fuente(TextStyle(
      fontSize: 13, fontWeight: FontWeight.w600, color: primaryTexto), _sistema.fontBody);

  /// Texto normal (14).
  static TextStyle get cuerpo => _fuente(TextStyle(
      fontSize: 14, fontWeight: FontWeight.w400, color: textPrimary), _sistema.fontBody);

  /// Texto de apoyo (13).
  static TextStyle get cuerpoSecundario => _fuente(TextStyle(
      fontSize: 13, fontWeight: FontWeight.w500, color: textSecondary), _sistema.fontBody);

  /// Etiqueta sobre una cifra (12). Las mayúsculas las aplica el widget. Tamaño mínimo para texto informativo.
  static TextStyle get etiqueta => _fuente(TextStyle(
      fontSize: 12, fontWeight: _peso(_sistema.labelWeight), color: textSecondary,
      letterSpacing: _sistema.labelTrack * 12), _sistema.fontBody);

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
}
