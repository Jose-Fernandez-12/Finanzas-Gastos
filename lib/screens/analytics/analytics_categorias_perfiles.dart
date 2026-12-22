part of '../analytics_screen.dart';

/// Gastos por categoría y gestión de perfiles de módulos de Analítica.
extension _AnalyticsCategoriasPerfiles on _AnalyticsScreenState {
  // ─── Categorías ─────────────────────────────────────────────────────────────

  Widget _buildCategoriasCard() {
    if (_gastosDelMes.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(color: AppTheme.bgCard, borderRadius: BorderRadius.circular(AppTheme.radiusCc), border: Border.all(color: AppTheme.borderLight)),
        child: Center(child: Text('Sin gastos registrados para analizar este mes.', style: TextStyle(color: AppTheme.textSecondary))),
      );
    }

    final Map<String, double> categorySums = {};
    final Map<String, String> categoryColors = {};
    double totalExpenses = 0.0;

    for (var item in _gastosDelMes) {
      final catName = item['categoria_nombre']?.toString() ?? 'Otros';
      final amount = (item['monto'] as num?)?.toDouble() ?? 0.0;
      final colorHex = item['categoria_color']?.toString() ?? '#9CA3AF';
      categorySums[catName] = (categorySums[catName] ?? 0.0) + amount;
      categoryColors[catName] = colorHex;
      totalExpenses += amount;
    }

    final sortedCategories = categorySums.entries.toList()..sort((a, b) => b.value.compareTo(a.value));

    final List<PieChartSectionData> sections = [];
    for (int i = 0; i < sortedCategories.length; i++) {
      final entry = sortedCategories[i];
      final color = hexToColor(categoryColors[entry.key]!);
      sections.add(PieChartSectionData(color: color, value: entry.value, radius: 18, showTitle: false));
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(AppTheme.radiusCc),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [BoxShadow(color: AppTheme.sombra(5), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 180,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(PieChartData(sections: sections, centerSpaceRadius: 64, sectionsSpace: 2, startDegreeOffset: -90)),
                Column(mainAxisSize: MainAxisSize.min, children: [
                  Text('Total', style: TextStyle(color: AppTheme.textSecondary, fontSize: 12, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 4),
                  Text(formatCOP(totalExpenses), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 18, fontWeight: FontWeight.w700)),
                ]),
              ],
            ),
          ),
          const SizedBox(height: 20),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: sortedCategories.length,
            separatorBuilder: (_, _) => Divider(height: 18, color: AppTheme.borderLight),
            itemBuilder: (context, index) {
              final entry = sortedCategories[index];
              final color = hexToColor(categoryColors[entry.key]!);
              final pct = totalExpenses > 0 ? (entry.value / totalExpenses * 100) : 0.0;
              return Row(
                children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                  const SizedBox(width: 10),
                  Expanded(child: Text(entry.key, style: TextStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600))),
                  Text(formatCOP(entry.value), style: AppTheme.monoStyle(color: AppTheme.textPrimary, fontSize: 13, fontWeight: FontWeight.w600)),
                  const SizedBox(width: 14),
                  SizedBox(width: 36, child: Text('${pct.toStringAsFixed(0)}%',
                      textAlign: TextAlign.right, style: TextStyle(color: AppTheme.textSecondary, fontSize: 11, fontWeight: FontWeight.w500))),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ─── Helper Widgets ─────────────────────────────────────────────────────────

  Widget _buildBadge(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withAlpha(20), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
      child: Text(label, style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700)),
    );
  }

  // ─── Hoja de Personalización de Módulos ────────────────────────────────────

  void _showCustomizeSheet(BuildContext context, AnalyticsProfileState profileState) {
    final perfil = profileState.perfilActivo;
    final Set<String> selected = Set<String>.from(perfil.modulos);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
      builder: (context) {
        return StatefulBuilder(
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
        );
      },
    );
  }

  // ─── Hoja de Gestión de Perfiles ───────────────────────────────────────────

  void _showManageProfilesSheet(BuildContext context, AnalyticsProfileState profileState) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.bgCard,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
      builder: (context) {
        return Consumer(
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
                              subtitle: Text('${p.modulos.length} módulos activos${p.esPorDefecto ? ' · Por defecto' : ''}',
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
        );
      },
    );
  }

  void _showCreateProfileDialog(BuildContext context) {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
        title: Text('Nuevo Perfil', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nombre del perfil', hintText: 'Ej: Mi Vista Favorita'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              final nombre = controller.text.trim();
              if (nombre.isNotEmpty) {
                await ref.read(analyticsProfileProvider.notifier).crearPerfil(nombre, AnalyticsModuleIds.allIds);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('Crear'),
          ),
        ],
      ),
    );
  }

  void _showRenameDialog(BuildContext context, String id, String nombreActual) {
    final controller = TextEditingController(text: nombreActual);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.bgCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusLg)),
        title: Text('Renombrar Perfil', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.textPrimary)),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Nuevo nombre'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          ElevatedButton(
            onPressed: () async {
              final nombre = controller.text.trim();
              if (nombre.isNotEmpty) {
                await ref.read(analyticsProfileProvider.notifier).actualizarNombre(id, nombre);
                if (context.mounted) Navigator.pop(context);
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}
