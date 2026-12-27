import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/design_tokens_modelo.dart';
import '../core/theme.dart';
import '../providers/tema_provider.dart';
import '../widgets/diseno_g.dart';

/// Configuración → Apariencia: paleta, diseño, modo y vista previa.
/// Cada cambio se aplica en caliente a toda la app y se guarda.
class AparienciaScreen extends ConsumerWidget {
  const AparienciaScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eleccion = ref.watch(temaVisualProvider);
    final notifier = ref.read(temaVisualProvider.notifier);
    final modo = ref.watch(temaProvider);
    final paletas = AppTheme.todasLasPaletas;
    final sistemas = AppTheme.todosLosSistemas;
    final sistemaActivo = AppTheme.sistemaPorId(eleccion.sistemaId);
    final forzadoOscuro = sistemaActivo.siempreOscuro;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        scrolledUnderElevation: 0,
        // Con el fondo transparente, AppBar no sabe si es claro u oscuro.
        systemOverlayStyle: AppTheme.oscuro ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        title: const Text('Apariencia'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const GEtiqueta('Vista previa'),
          const SizedBox(height: 8),
          const _VistaPrevia(),
          const SizedBox(height: 24),

          const GEtiqueta('Modo'),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(value: ThemeMode.system, label: Text('Sistema'), icon: Icon(Icons.brightness_auto_rounded)),
              ButtonSegment(value: ThemeMode.light, label: Text('Claro'), icon: Icon(Icons.light_mode_rounded)),
              ButtonSegment(value: ThemeMode.dark, label: Text('Oscuro'), icon: Icon(Icons.dark_mode_rounded)),
            ],
            selected: {modo},
            onSelectionChanged: forzadoOscuro
                ? null
                : (s) => ref.read(temaProvider.notifier).cambiar(s.first),
          ),
          if (forzadoOscuro)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'El diseño «${sistemaActivo.nombre}» usa siempre modo oscuro.',
                style: AppTheme.cuerpoSecundario,
              ),
            ),
          const SizedBox(height: 24),

          const GEtiqueta('Paleta'),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 4,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 0.85,
            children: [
              for (final p in paletas)
                _TarjetaPaleta(
                  paleta: p,
                  seleccionada: p.id == eleccion.paletaId,
                  onTap: () => notifier.elegirPaleta(p.id),
                ),
            ],
          ),
          const SizedBox(height: 24),

          // Vidrio es el diseño de la app; los demás quedan a mano, plegados.
          GTarjeta(
            padding: EdgeInsets.zero,
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                title: Text('Diseño', style: AppTheme.cuerpo),
                subtitle: Text(sistemaActivo.nombre, style: AppTheme.cuerpoSecundario),
                children: [
                  for (final s in sistemas) ...[
                    Divider(height: 1, color: AppTheme.borderSoft),
                    _FilaSistema(
                      sistema: s,
                      seleccionado: s.id == eleccion.sistemaId,
                      onTap: () => notifier.elegirSistema(s.id),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          OutlinedButton.icon(
            icon: const Icon(Icons.restart_alt_rounded),
            label: const Text('Restablecer (Bermellón + Vidrio)'),
            onPressed: () => notifier.restablecer(),
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/// Fila de Configuración que abre [AparienciaScreen] y muestra la elección actual.
class EntradaAparienciaTile extends ConsumerWidget {
  const EntradaAparienciaTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eleccion = ref.watch(temaVisualProvider);
    final paleta = AppTheme.paletaPorId(eleccion.paletaId);
    final sistema = AppTheme.sistemaPorId(eleccion.sistemaId);
    return GTarjeta(
      padding: EdgeInsets.zero,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const AparienciaScreen()),
      ),
      child: ListTile(
        leading: Icon(Icons.palette_outlined, color: AppTheme.primary),
        title: Text('Paleta y diseño', style: AppTheme.cuerpo),
        subtitle: Text('${paleta.nombre} · ${sistema.nombre}', style: AppTheme.cuerpoSecundario),
        trailing: Icon(Icons.chevron_right_rounded, color: AppTheme.textMuted),
      ),
    );
  }
}

class _TarjetaPaleta extends StatelessWidget {
  final PaletaTokens paleta;
  final bool seleccionada;
  final VoidCallback onTap;

  const _TarjetaPaleta({required this.paleta, required this.seleccionada, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Las dos luces de la paleta: el acento y el segundo halo del fondo.
    final marca = paleta.oscuro['accent'] ?? AppTheme.primary;
    final halo = paleta.oscuro['ch-2'] ?? marca;
    return Semantics(
      button: true,
      selected: seleccionada,
      label: 'Paleta ${paleta.nombre}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppTheme.radiusMd),
        child: Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(
            color: AppTheme.bgCard,
            borderRadius: BorderRadius.circular(AppTheme.radiusMd),
            border: Border.all(
              color: seleccionada ? AppTheme.textPrimary : AppTheme.borderLight,
              width: seleccionada ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topRight,
                    end: Alignment.bottomLeft,
                    colors: [marca, marca, halo],
                    stops: const [0, 0.35, 1],
                  ),
                ),
                child: seleccionada
                    ? Icon(
                        Icons.check_rounded,
                        color: Colors.black87,
                        size: 20,
                      )
                    : null,
              ),
              const SizedBox(height: 6),
              Text(
                paleta.nombre,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTheme.etiqueta.copyWith(fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaSistema extends StatelessWidget {
  final SistemaTokens sistema;
  final bool seleccionado;
  final VoidCallback onTap;

  const _FilaSistema({required this.sistema, required this.seleccionado, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(child: Text(sistema.nombre, style: AppTheme.cuerpo)),
            if (seleccionado) Icon(Icons.check_circle_rounded, color: AppTheme.primary, size: 20),
          ],
        ),
      ),
    );
  }
}

/// Muestra en vivo los tokens activos: héroe, cifra, etiqueta, tarjeta y botón.
class _VistaPrevia extends StatelessWidget {
  const _VistaPrevia();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTheme.radiusLg),
        border: Border.all(color: AppTheme.borderLight),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GHero(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GEtiqueta('Disponible', color: AppTheme.heroBlanco ? AppTheme.textMuted : AppTheme.heroMuted),
                const SizedBox(height: 4),
                Text(
                  '\$ 1.250.000',
                  style: AppTheme.display.copyWith(color: AppTheme.heroBlanco ? AppTheme.textPrimary : AppTheme.heroNum),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          GTarjeta(
            child: Row(
              children: [
                Expanded(child: Text('Gastos del mes', style: AppTheme.cuerpo)),
                Text('\$ 480.000', style: AppTheme.monoStyle(color: AppTheme.colorGastos, fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: ElevatedButton(onPressed: () {}, child: const Text('Acción')),
              ),
              const SizedBox(width: 8),
              Text('Ahorro', style: AppTheme.etiqueta.copyWith(color: AppTheme.posColor)),
            ],
          ),
        ],
      ),
    );
  }
}
