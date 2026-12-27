import 'package:flutter/material.dart';

import '../core/design_overrides_datos.dart';
import '../core/forma_sistema.dart';
import '../core/theme.dart';
import 'forma_g.dart';

/// Primitivas visuales del sistema G · iOS nativo (tablero de Open Design,
/// paleta Mandarina y teal). Las pantallas se arman con estas piezas para que
/// todas compartan jerarquía, radios, bordes y espaciado.
///
/// Reglas del sistema:
///  - Fondo gris agrupado; tarjetas y héroe BLANCOS con borde fino y sin sombra.
///  - Cifras principales en color de texto, no en color de marca.
///  - Etiquetas en mayúsculas pequeñas, títulos de sección en 18/600.

/// Cabecera de pantalla raíz: eyebrow (contexto) + título grande.
class GCabecera extends StatelessWidget {
  final String? eyebrow;
  final String titulo;
  final Widget? accion;

  /// Por defecto aporta 16 de margen lateral. Dentro de un ListView que ya
  /// tiene padding lateral, pásale `EdgeInsets.only(top: 8, bottom: 12)`.
  final EdgeInsetsGeometry padding;

  const GCabecera({
    super.key,
    this.eyebrow,
    required this.titulo,
    this.accion,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 12),
  });

  @override
  Widget build(BuildContext context) {
    final tip = FormaSistema.activa?.tipografia;
    final topSpec = FormaSistema.superficie('top');
    final h1Size = tip?.h1FontSize ?? 28.0;
    final h1Texto = (tip?.h1Mayusculas ?? false) ? titulo.toUpperCase() : titulo;
    final h1Track = tip?.h1LetterSpacingEm != null ? h1Size * tip!.h1LetterSpacingEm! : null;
    final eyebrowColor = tip?.topEyebrowColor != null
        ? FormaSistema.color(tip!.topEyebrowColor!)
        : AppTheme.textMuted;
    final eyebrowWeight = tip?.topEyebrowWeight == 700 ? FontWeight.w700 : FontWeight.w500;
    final fila = Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null)
                Text(eyebrow!, style: TextStyle(fontSize: 14, fontWeight: eyebrowWeight, color: eyebrowColor)),
              Semantics(
                header: true,
                child: Text(
                  h1Texto,
                  // Título `.h1` del tablero: familia de display del sistema (Fraunces en d, 32px en m, mayúsculas en p).
                  style: AppTheme.display.copyWith(
                    fontSize: h1Size,
                    letterSpacing: h1Track,
                    height: 1.15,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
        ?accion,
      ],
    );
    if (topSpec != null) {
      final fondo = topSpec.fondo != null ? FormaSistema.color(topSpec.fondo!) : AppTheme.accentSoft;
      final bordeAbajo = topSpec.bordeAbajo;
      return Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: topSpec.padding ?? const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: BoxDecoration(
          color: fondo,
          border: bordeAbajo == null
              ? null
              : Border(
                  bottom: BorderSide(
                    color: bordeAbajo.color != null ? FormaSistema.color(bordeAbajo.color!) : AppTheme.primary,
                    width: bordeAbajo.ancho,
                  ),
                ),
        ),
        child: fila,
      );
    }
    return Padding(padding: padding, child: fila);
  }
}

/// Cabecera de pantalla secundaria: flecha de regreso + título centrado.
class GCabeceraSecundaria extends StatelessWidget {
  final String titulo;
  final VoidCallback onVolver;
  final String tooltipVolver;
  final Widget? accion;

  const GCabeceraSecundaria({
    super.key,
    required this.titulo,
    required this.onVolver,
    this.tooltipVolver = 'Volver',
    this.accion,
  });

  @override
  Widget build(BuildContext context) {
    // Sin margen lateral propio: las pantallas la aportan con su ListView (16).
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 8),
      child: Row(
        children: [
          GIconoBoton(icono: Icons.arrow_back_ios_new_rounded, onTap: onVolver, tooltip: tooltipVolver),
          Expanded(
            child: Text(
              titulo,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
            ),
          ),
          accion ?? const SizedBox(width: 44),
        ],
      ),
    );
  }
}

/// Botón cuadrado de 44 pt con borde fino (acción de cabecera).
class GIconoBoton extends StatelessWidget {
  final IconData icono;
  final VoidCallback onTap;
  final String? tooltip;
  final bool conPunto;

  const GIconoBoton({super.key, required this.icono, required this.onTap, this.tooltip, this.conPunto = false});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip ?? '',
      child: Semantics(
        button: true,
        label: tooltip,
        child: Material(
          color: AppTheme.bgCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            side: BorderSide(color: AppTheme.borderLight),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppTheme.radiusSm),
            onTap: onTap,
            child: SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Icon(icono, size: 22, color: AppTheme.textPrimary),
                  if (conPunto)
                    Positioned(
                      top: 9,
                      right: 10,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: AppTheme.negColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: AppTheme.bgCard, width: 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Superficie de tarjeta. Radio, borde, sombra y color salen del sistema activo
/// (G: borde fino sin sombra; brutalista: borde de 2 px y sombra dura).
class GTarjeta extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;

  const GTarjeta({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  @override
  Widget build(BuildContext context) {
    return _SuperficieTokens(
      color: AppTheme.bgCard,
      padding: padding,
      onTap: onTap,
      child: child,
    );
  }
}

/// Héroe: en G/iOS es una tarjeta blanca con cifra protagonista; en los demás
/// sistemas es un bloque del color de marca (`hero-bg`) con texto `hero-fg`.
class GHero extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const GHero({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (AppTheme.heroBlanco) {
      return GTarjeta(padding: const EdgeInsets.all(20), onTap: onTap, child: child);
    }
    return _SuperficieTokens(
      clave: 'hero',
      color: AppTheme.heroBg,
      padding: const EdgeInsets.all(20),
      onTap: onTap,
      colorTexto: AppTheme.heroFg,
      child: child,
    );
  }
}

/// Caja de superficie con la forma del sistema activo. [clave] elige el componente
/// del tablero (`card`, `hero`, `notice`…): sus reglas se aplican por encima de la base.
class _SuperficieTokens extends StatelessWidget {
  final String clave;
  final Color color;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? colorTexto;
  final Widget child;

  const _SuperficieTokens({
    this.clave = 'card',
    required this.color,
    required this.padding,
    required this.child,
    this.onTap,
    this.colorTexto,
  });

  @override
  Widget build(BuildContext context) {
    // Base: `.card` del tablero (radio --r-lg, borde 1px, sombra --shadow-card).
    final radioBase = FormaSistema.activa == null
        ? (AppTheme.tarjeta.radioCero ? 0.0 : AppTheme.radiusLg)
        : AppTheme.radiusLg;
    final sombraBase = FormaSistema.activa == null
        ? AppTheme.sombraTarjeta
        : FormaSistema.sombras(FormaSistema.sombraCard);
    final spec = FormaSistema.superficie(clave);
    final radio = spec?.radio ?? radioBase;
    final contenido = Padding(padding: spec?.padding ?? padding, child: child);
    Widget interior = onTap == null
        ? contenido
        : InkWell(onTap: onTap, borderRadius: BorderRadius.circular(radio), child: contenido);
    if (colorTexto != null) {
      interior = _TintaHero(
        texto: colorTexto!,
        muted: AppTheme.heroMuted,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: colorTexto),
          child: IconTheme.merge(data: IconThemeData(color: colorTexto), child: interior),
        ),
      );
    }
    return FormaCaja(
      clave: clave,
      fondo: color,
      radio: radio,
      bordeAncho: AppTheme.bordeTarjeta,
      bordeColor: AppTheme.borderLight,
      sombrasBase: sombraBase,
      child: Material(type: MaterialType.transparency, child: interior),
    );
  }
}

/// Tinta del héroe de color: [GEtiqueta] y [GCifra] la usan si no reciben color.
class _TintaHero extends InheritedWidget {
  final Color texto;
  final Color muted;

  const _TintaHero({required this.texto, required this.muted, required super.child});

  static _TintaHero? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TintaHero>();

  @override
  bool updateShouldNotify(_TintaHero oldWidget) => oldWidget.texto != texto || oldWidget.muted != muted;
}

/// Etiqueta sobre una cifra. Mayúsculas y tipografía según el sistema activo.
class GEtiqueta extends StatelessWidget {
  final String texto;
  final Color? color;

  const GEtiqueta(this.texto, {super.key, this.color});

  @override
  Widget build(BuildContext context) {
    final tinta = _TintaHero.maybeOf(context);
    final tip = FormaSistema.activa?.tipografia;
    final c = color ?? tinta?.muted ?? AppTheme.textMuted;
    final base = (tip?.labelUsaFontNum ?? false)
        ? AppTheme.monoStyle(color: c, fontSize: 11, fontWeight: FontWeight.w600)
        : AppTheme.etiqueta.copyWith(color: c);
    final estilo = tip?.labelLetterSpacingEm != null
        ? base.copyWith(letterSpacing: 11.0 * tip!.labelLetterSpacingEm!)
        : base;
    return Text(
      AppTheme.sistema.labelMayusculas ? texto.toUpperCase() : texto,
      style: estilo,
    );
  }
}

/// Título de sección (18/600) con acción opcional a la derecha.
class GSeccion extends StatelessWidget {
  final String titulo;
  final String? accionLabel;
  final VoidCallback? onAccion;
  final EdgeInsetsGeometry padding;

  const GSeccion({
    super.key,
    required this.titulo,
    this.accionLabel,
    this.onAccion,
    this.padding = const EdgeInsets.fromLTRB(4, 0, 4, 0),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(titulo,
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: AppTheme.textPrimary, letterSpacing: -0.3)),
            ),
          ),
          if (accionLabel != null)
            TextButton(
              onPressed: onAccion,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 44),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                foregroundColor: AppTheme.primaryTexto,
              ),
              child: Text(accionLabel!, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.primaryTexto)),
            ),
        ],
      ),
    );
  }
}

/// Lista agrupada de G: contenedor blanco, filas separadas por una línea.
class GLista extends StatelessWidget {
  final List<Widget> filas;

  const GLista({super.key, required this.filas});

  @override
  Widget build(BuildContext context) {
    // `.list` del tablero: borde 1px, radio --r-lg, sombra --shadow-card.
    // `.li + .li`: separador sólido, o discontinuo en el sistema O (`separadores`).
    final sep = FormaSistema.activa?.separadores;
    final colorSep = sep?.color != null ? FormaSistema.color(sep!.color!) : AppTheme.borderSoft;
    final hijos = <Widget>[];
    for (var i = 0; i < filas.length; i++) {
      if (i > 0) {
        hijos.add(sep?.estilo == EstiloBorde.discontinuo
            ? SeparadorDiscontinuo(color: colorSep)
            : Divider(height: 1, thickness: 1, color: colorSep));
      }
      hijos.add(filas[i]);
    }
    return FormaCaja(
      clave: 'list',
      fondo: AppTheme.bgCard,
      radio: AppTheme.radiusLg,
      bordeAncho: 1,
      bordeColor: AppTheme.borderLight,
      sombrasBase: FormaSistema.sombras(FormaSistema.sombraCard),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: hijos),
    );
  }
}

/// Tono de un icono de fila.
enum GTono { neutral, entrada, salida, tarjeta, alerta }

/// Icono cuadrado de 40 pt con tinte suave (`.kind` del tablero).
class GIcono extends StatelessWidget {
  final IconData icono;
  final GTono tono;
  final double tamano;

  const GIcono(this.icono, {super.key, this.tono = GTono.neutral, this.tamano = 40});

  @override
  Widget build(BuildContext context) {
    final (fondo, color) = switch (tono) {
      GTono.neutral => (AppTheme.bgCardWarm, AppTheme.textSecondary),
      GTono.entrada => (AppTheme.posSoft, AppTheme.posColor),
      GTono.salida => (AppTheme.negSoft, AppTheme.negColor),
      GTono.tarjeta => (AppTheme.accentSoft, AppTheme.primaryTexto),
      GTono.alerta => (AppTheme.warnSoft, AppTheme.warnColor),
    };
    return Container(
      width: tamano,
      height: tamano,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
      child: Icon(icono, size: tamano * 0.5, color: color),
    );
  }
}

/// Fila de lista de G: icono + título/meta + valor o chevron. Altura mínima 64.
class GFila extends StatelessWidget {
  final Widget? leading;
  final String titulo;
  final String? meta;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool chevron;

  const GFila({
    super.key,
    this.leading,
    required this.titulo,
    this.meta,
    this.trailing,
    this.onTap,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final padH = FormaSistema.activa?.separadores?.paddingHorizontalLi ?? 16.0;
    final fila = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 64),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: padH, vertical: 12),
        child: Row(
          children: [
            if (leading != null) ...[leading!, const SizedBox(width: 12)],
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(titulo,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: AppTheme.textPrimary)),
                  if (meta != null)
                    Text(meta!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 14, color: AppTheme.textMuted)),
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (chevron) ...[
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, size: 20, color: AppTheme.textMuted),
            ],
          ],
        ),
      ),
    );
    if (onTap == null) return fila;
    return Material(
      color: Colors.transparent,
      child: InkWell(onTap: onTap, child: fila),
    );
  }
}

/// Cifra de G: número tabular, sin color de marca salvo que se indique.
class GCifra extends StatelessWidget {
  final String texto;
  final Color? color;
  final double tamano;
  final FontWeight peso;

  const GCifra(this.texto, {super.key, this.color, this.tamano = 16, this.peso = FontWeight.w600});

  @override
  Widget build(BuildContext context) {
    return Text(
      texto,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: AppTheme.monoStyle(
        color: color ?? _TintaHero.maybeOf(context)?.texto ?? AppTheme.textPrimary,
        fontSize: tamano,
        fontWeight: peso,
      ),
    );
  }
}

/// Píldora de estado (`.pill`).
class GPildora extends StatelessWidget {
  final String texto;
  final GTono tono;
  final IconData? icono;

  const GPildora(this.texto, {super.key, this.tono = GTono.neutral, this.icono});

  @override
  Widget build(BuildContext context) {
    final (fondo, color) = switch (tono) {
      GTono.neutral => (AppTheme.bgCardWarm, AppTheme.textSecondary),
      GTono.entrada => (AppTheme.posSoft, AppTheme.posColor),
      GTono.salida => (AppTheme.negSoft, AppTheme.negColor),
      GTono.tarjeta => (AppTheme.accentSoft, AppTheme.primaryTexto),
      GTono.alerta => (AppTheme.warnSoft, AppTheme.warnColor),
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
      decoration: BoxDecoration(color: fondo, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icono != null) ...[Icon(icono, size: 14, color: color), const SizedBox(width: 4)],
          Text(texto, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
        ],
      ),
    );
  }
}

/// Barra de progreso de 6 pt (`.bar`). [valor] entre 0 y 1.
class GBarra extends StatelessWidget {
  final double valor;
  final Color? color;
  final String? semantica;

  const GBarra({super.key, required this.valor, this.color, this.semantica});

  @override
  Widget build(BuildContext context) {
    final v = valor.clamp(0.0, 1.0);
    final spec = FormaSistema.superficie('bar');
    final alto = spec?.altura ?? 6;
    return Semantics(
      label: semantica,
      value: semantica == null ? null : '${(v * 100).round()}%',
      child: ClipRRect(
        borderRadius: BorderRadius.circular(spec?.radio ?? 999),
        child: LinearProgressIndicator(
          value: v,
          minHeight: alto,
          color: color ?? AppTheme.primary,
          backgroundColor: AppTheme.bgCardWarm,
        ),
      ),
    );
  }
}

/// Barra partida del reparto (`.split`) con leyenda debajo.
class GReparto extends StatelessWidget {
  final List<(double, Color)> partes;

  const GReparto({super.key, required this.partes});

  @override
  Widget build(BuildContext context) {
    final visibles = partes.where((p) => p.$1 > 0).toList();
    final total = visibles.fold<double>(0, (a, p) => a + p.$1);
    return ClipRRect(
      borderRadius: BorderRadius.circular(999),
      child: SizedBox(
        height: 10,
        child: Row(
          children: [
            if (visibles.isEmpty) Expanded(child: Container(color: AppTheme.bgCardWarm)),
            for (final p in visibles) ...[
              Expanded(flex: (p.$1 / total * 10000).round().clamp(1, 10000), child: Container(color: p.$2)),
              if (p != visibles.last) const SizedBox(width: 3),
            ],
          ],
        ),
      ),
    );
  }
}

/// Control segmentado (`.seg`): pista gris con la opción activa en blanco.
class GSegmentado extends StatelessWidget {
  final List<String> opciones;
  final int seleccionado;
  final ValueChanged<int> onSelect;

  const GSegmentado({super.key, required this.opciones, required this.seleccionado, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppTheme.bgCardWarm, borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
      child: Row(
        children: [
          for (var i = 0; i < opciones.length; i++)
            Expanded(
              child: Semantics(
                button: true,
                selected: i == seleccionado,
                child: _OpcionSegmentada(
                  texto: opciones[i],
                  seleccionada: i == seleccionado,
                  onTap: () => onSelect(i),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Opción de un segmentado. La activa lleva la forma `seg-activo` del sistema.
class _OpcionSegmentada extends StatelessWidget {
  final String texto;
  final bool seleccionada;
  final VoidCallback onTap;

  const _OpcionSegmentada({required this.texto, required this.seleccionada, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final contenido = Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppTheme.radiusSm),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 40),
          alignment: Alignment.center,
          child: Text(
            texto,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: seleccionada ? AppTheme.textPrimary : AppTheme.textSecondary,
            ),
          ),
        ),
      ),
    );
    if (!seleccionada) return contenido;
    return FormaCaja(
      clave: 'seg-activo',
      fondo: AppTheme.bgCard,
      radio: AppTheme.radiusSm,
      sombrasBase: AppTheme.oscuro
          ? const []
          : [BoxShadow(color: AppTheme.sombra(30), offset: const Offset(0, 1), blurRadius: 2)],
      child: contenido,
    );
  }
}

/// Chip de filtro (`.chip`): seleccionado = fondo de acento.
class GChip extends StatelessWidget {
  final String texto;
  final bool seleccionado;
  final VoidCallback onTap;

  const GChip({super.key, required this.texto, required this.seleccionado, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: seleccionado,
      child: FormaCaja(
        clave: seleccionado ? 'chip-activo' : 'chip',
        fondo: seleccionado ? FormaSistema.color(const ColorRef.token('chip-on-bg')) : AppTheme.bgCard,
        radio: 999,
        bordeAncho: 1,
        bordeColor: seleccionado ? FormaSistema.color(const ColorRef.token('chip-on-bg')) : AppTheme.borderStrong,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Text(
                texto,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: seleccionado ? FormaSistema.color(const ColorRef.token('chip-on-fg')) : AppTheme.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Aviso de una línea (`.notice`): blanco con borde reforzado y chevron.
class GAviso extends StatelessWidget {
  final IconData icono;
  final GTono tono;
  final String titulo;
  final String? meta;
  final VoidCallback onTap;

  const GAviso({
    super.key,
    required this.icono,
    required this.titulo,
    required this.onTap,
    this.meta,
    this.tono = GTono.neutral,
  });

  @override
  Widget build(BuildContext context) {
    return FormaCaja(
      clave: 'notice',
      fondo: AppTheme.bgCard,
      radio: AppTheme.radiusMd,
      bordeAncho: 1,
      bordeColor: AppTheme.borderStrong,
      sombrasBase: FormaSistema.sombras(FormaSistema.sombraCard),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          child: GFila(
            leading: GIcono(icono, tono: tono),
            titulo: titulo,
            meta: meta,
            chevron: true,
          ),
        ),
      ),
    );
  }
}

/// Estadística en tarjeta blanca: etiqueta, cifra y nota.
class GEstadistica extends StatelessWidget {
  final String etiqueta;
  final String valor;
  final String? nota;
  final Color? color;
  final double tamano;
  final VoidCallback? onTap;

  const GEstadistica({
    super.key,
    required this.etiqueta,
    required this.valor,
    this.nota,
    this.color,
    this.tamano = 22,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          GEtiqueta(etiqueta),
          const SizedBox(height: 6),
          GCifra(valor, color: color ?? AppTheme.textPrimary, tamano: tamano),
          if (nota != null) ...[
            const SizedBox(height: 4),
            Text(nota!, style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
          ],
        ],
      ),
    );
  }
}
