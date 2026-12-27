part of '../analytics_screen.dart';

/// Gestión de perfiles de módulos de Analítica.
extension _AnalyticsCategoriasPerfiles on _AnalyticsScreenState {
  // ─── Hoja de Personalización de Módulos ────────────────────────────────────

  void _showCustomizeSheet(BuildContext context, AnalyticsProfileState profileState) {
    final perfil = profileState.perfilActivo;
    final Set<String> selected = Set<String>.from(perfil.modulos);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return FormaCaja(
          clave: 'sheet',
          fondo: AppTheme.bgCard,
          radio: AppTheme.radiusSheet,
          superiorSolo: true,
          child: StatefulBuilder(
          builder: (context, setModal) {
            return DraggableScrollableSheet(
              initialChildSize: 0.85,
              minChildSize: 0.5,
              maxChildSize: 0.95,
              expand: false,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      width: 36, height: 4,
                      decoration: BoxDecoration(color: AppTheme.borderLight, borderRadius: BorderRadius.circular(2)),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Personalizar Vista', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppTheme.textPrimary)),
                            Text('Perfil: ${perfil.nombre}', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
                          ]),
                          TextButton(
                            onPressed: () {
                              ref.read(analyticsProfileProvider.notifier).actualizarModulos(perfil.id, selected.toList());
                              Navigator.pop(context);
                            },
                            child: Text('Guardar', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700, fontSize: 14)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 16),
                    Expanded(
                      child: ListView(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        children: AnalyticsModuleIds.labels.entries.map((entry) {
                          final isActive = selected.contains(entry.key);
                          final emoji = AnalyticsModuleIds.icons[entry.key] ?? '📊';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            decoration: BoxDecoration(
                              color: isActive ? AppTheme.primary.withAlpha(10) : AppTheme.bgCanvas,
                              borderRadius: BorderRadius.circular(AppTheme.radiusCc),
                              border: Border.all(color: isActive ? AppTheme.primary.withAlpha(80) : AppTheme.borderLight, width: isActive ? 1.5 : 1),
                            ),
                            child: ListTile(
                              leading: Text(emoji, style: const TextStyle(fontSize: 22)),
                              title: Text(entry.value, style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13,
                                color: isActive ? AppTheme.primary : AppTheme.textPrimary,
                              )),
                              trailing: Switch.adaptive(
                                value: isActive,
                                activeTrackColor: AppTheme.primary,
                                onChanged: (val) => setModal(() {
                                  if (val) { selected.add(entry.key); } else { selected.remove(entry.key); }
                                }),
                              ),
                              onTap: () => setModal(() {
                                if (isActive) {
                                  selected.remove(entry.key);
                                } else {
                                  selected.add(entry.key);
                                }
                              }),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
        );
      },
    );
  }

  // ─── Hoja de Gestión de Perfiles ───────────────────────────────────────────

  void _showManageProfilesSheet(BuildContext context, AnalyticsProfileState profileState) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return FormaCaja(
          clave: 'sheet',
          fondo: AppTheme.bgCard,
          radio: AppTheme.radiusSheet,
          superiorSolo: true,
          child: Consumer(
          builder: (context, ref, _) {
            final state = ref.watch(analyticsProfileProvider);
            return DraggableScrollableSheet(
              initialChildSize: 0.75,
              minChildSize: 0.4,
              maxChildSize: 0.9,
              expand: false,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 10),
                      width: 36, height: 4,
                      decoration: BoxDecoration(color: AppTheme.borderLight, borderRadius: BorderRadius.circular(2)),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Gestionar Perfiles', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18, color: AppTheme.textPrimary)),
                          TextButton.icon(
                            onPressed: () => _showCreateProfileDialog(context),
                            icon: Icon(Icons.add_rounded, size: 18, color: AppTheme.primary),
                            label: Text('Nuevo', style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.w700)),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 16),
                    Expanded(
                      child: ListView.separated(
                        controller: scrollController,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        itemCount: state.perfiles.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, idx) {
                          final p = state.perfiles[idx];
                          final isActivo = p.id == state.perfilActivoId;
                          return Container(
                            decoration: BoxDecoration(
                              color: isActivo ? AppTheme.primary.withAlpha(12) : AppTheme.bgCanvas,
                              borderRadius: BorderRadius.circular(AppTheme.radiusCc),
                              border: Border.all(color: isActivo ? AppTheme.primary : AppTheme.borderLight, width: isActivo ? 1.5 : 1),
                            ),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                              leading: CircleAvatar(
                                backgroundColor: isActivo ? AppTheme.primary : AppTheme.bgCardLight,
                                child: Text('${idx + 1}', style: TextStyle(color: isActivo ? AppTheme.onPrimary : AppTheme.textMuted, fontWeight: FontWeight.bold, fontSize: 13)),
                              ),
                              title: Text(p.nombre, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: isActivo ? AppTheme.primary : AppTheme.textPrimary)),
                              subtitle: Text('${p.modulos.where(AnalyticsModuleIds.labels.containsKey).length} módulos activos${p.esPorDefecto ? ' · Por defecto' : ''}',
                                  style: TextStyle(fontSize: 11, color: AppTheme.textMuted)),
                              trailing: PopupMenuButton<String>(
                                icon: Icon(Icons.more_vert_rounded, color: AppTheme.textMuted, size: 20),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc)),
                                color: AppTheme.bgCard,
                                onSelected: (action) async {
                                  final notifier = ref.read(analyticsProfileProvider.notifier);
                                  if (action == 'select') {
                                    notifier.seleccionarPerfil(p.id);
                                  } else if (action == 'default') {
                                    await notifier.setPerfilPorDefecto(p.id);
                                  } else if (action == 'rename') {
                                    if (context.mounted) _showRenameDialog(context, p.id, p.nombre);
                                  } else if (action == 'delete') {
                                    if (state.perfiles.length > 1) {
                                      await notifier.eliminarPerfil(p.id);
                                    }
                                  }
                                },
                                itemBuilder: (context) => [
                                  if (!isActivo) const PopupMenuItem(value: 'select', child: Text('Activar este perfil')),
                                  if (!p.esPorDefecto) const PopupMenuItem(value: 'default', child: Text('Marcar como predeterminado')),
                                  const PopupMenuItem(value: 'rename', child: Text('Renombrar')),
                                  if (state.perfiles.length > 1)
                                    PopupMenuItem(value: 'delete', child: Text('Eliminar', style: TextStyle(color: AppTheme.colorGastos))),
                                ],
                              ),
                              onTap: () => ref.read(analyticsProfileProvider.notifier).seleccionarPerfil(p.id),
                            ),
                          );
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: TextButton(
                        onPressed: () => ref.read(analyticsProfileProvider.notifier).restaurarPredeterminados(),
                        child: Text('Restaurar perfiles predeterminados', style: TextStyle(color: AppTheme.textMuted, fontSize: 12)),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
        );
      },
    );
  }

  void _showCreateProfileDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.dashboard_customize_rounded,
          titulo: 'Nuevo perfil',
          contenido: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.textPrimary),
            decoration: GEntrada.texto(hint: 'Ej: Mi Vista Favorita'),
          ),
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Crear',
          onSecundario: () => Navigator.pop(ctx),
          onPrincipal: () async {
            final nombre = controller.text.trim();
            if (nombre.isNotEmpty) {
              await ref.read(analyticsProfileProvider.notifier).crearPerfil(nombre, AnalyticsModuleIds.allIds);
              if (ctx.mounted) Navigator.pop(ctx);
            }
          },
        ),
      ),
    );
  }

  void _showRenameDialog(BuildContext context, String id, String nombreActual) {
    final controller = TextEditingController(text: nombreActual);
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: AppTheme.espacioLg),
        child: GDialogo(
          icono: Icons.edit_rounded,
          titulo: 'Renombrar perfil',
          contenido: TextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(color: AppTheme.textPrimary),
            decoration: GEntrada.texto(hint: 'Nuevo nombre'),
          ),
          textoSecundario: 'Cancelar',
          textoPrincipal: 'Guardar',
          onSecundario: () => Navigator.pop(ctx),
          onPrincipal: () async {
            final nombre = controller.text.trim();
            if (nombre.isNotEmpty) {
              await ref.read(analyticsProfileProvider.notifier).actualizarNombre(id, nombre);
              if (ctx.mounted) Navigator.pop(ctx);
            }
          },
        ),
      ),
    );
  }
}
