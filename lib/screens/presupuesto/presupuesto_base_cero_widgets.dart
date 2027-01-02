part of '../presupuesto_base_cero_screen.dart';

// ---------------------------------------------------------------------------
// Sobre (sistema G): tarjeta blanca con icono tintado, barra de gasto y acciones
// ---------------------------------------------------------------------------
class _SobreCard extends StatelessWidget {
  final Sobre sobre;
  final Map<String, IconData> iconMap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onRegistrarGasto;
  final VoidCallback onVerHistorial;

  const _SobreCard({
    required this.sobre,
    required this.iconMap,
    required this.onEdit,
    required this.onDelete,
    required this.onRegistrarGasto,
    required this.onVerHistorial,
  });

  Color _parseColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    final color = _parseColor(sobre.color);
    final icon = iconMap[sobre.icono] ?? Icons.account_balance_wallet_rounded;
    final excedido = sobre.disponible < 0;
    final pct = sobre.porcentajeUsado.clamp(0.0, 1.0);

    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: color.withAlpha(36), borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      sobre.nombre,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${formatCOP(sobre.gastado)} de ${formatCOP(sobre.montoAsignado)}',
                      style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
                    ),
                    Text(
                      sobre.categoriaNombre == null
                          ? 'Solo gastos anotados a mano'
                          : 'Automático: gastos de ${sobre.categoriaNombre}',
                      style: TextStyle(fontSize: 12, color: AppTheme.textMuted),
                    ),
                  ],
                ),
              ),
              if (excedido)
                const GPildora('Excedido', tono: GTono.salida, icono: Icons.error_outline_rounded)
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    GCifra(formatCOP(sobre.disponible), tamano: 15, peso: FontWeight.w700),
                    Text('disponible', style: TextStyle(fontSize: 12, color: AppTheme.textMuted)),
                  ],
                ),
              PopupMenuButton<String>(
                tooltip: 'Opciones',
                icon: Icon(Icons.more_vert_rounded, size: 20, color: AppTheme.textMuted),
                color: AppTheme.bgCard,
                onSelected: (val) {
                  if (val == 'edit') onEdit();
                  if (val == 'delete') onDelete();
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(value: 'edit', child: Text('Editar sobre')),
                  PopupMenuItem(value: 'delete', child: Text('Eliminar sobre', style: TextStyle(color: AppTheme.negColor))),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          GBarra(
            valor: pct,
            color: excedido ? AppTheme.negColor : color,
            semantica: 'Gastado de ${sobre.nombre}',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onRegistrarGasto,
                  icon: const Icon(Icons.remove_rounded, size: 18),
                  label: const Text('Registrar gasto', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.textPrimary,
                    minimumSize: const Size(0, 44),
                    side: BorderSide(color: AppTheme.borderStrong),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                onPressed: onVerHistorial,
                icon: const Icon(Icons.list_rounded, size: 20),
                tooltip: 'Ver movimientos',
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.bgCardWarm,
                  minimumSize: const Size(44, 44),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HistorialSobreSheet extends StatefulWidget {
  final Sobre sobre;
  final VoidCallback onUpdate;

  const _HistorialSobreSheet({
    required this.sobre,
    required this.onUpdate,
  });

  @override
  State<_HistorialSobreSheet> createState() => _HistorialSobreSheetState();
}

class _HistorialSobreSheetState extends State<_HistorialSobreSheet> {
  late Future<List<SobreGasto>> _futureGastos;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload({bool notifyParent = false}) {
    setState(() {
      _futureGastos = SobresRepository.obtenerHistorialSobre(widget.sobre.id!);
    });
    if (notifyParent) {
      widget.onUpdate();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.7),
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Movimientos: ${widget.sobre.nombre}',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const Divider(),
          Expanded(
            child: FutureBuilder<List<SobreGasto>>(
              future: _futureGastos,
              builder: (ctx, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final list = snapshot.data ?? [];
                if (list.isEmpty) {
                  return Center(
                    child: Text('No hay gastos registrados en este sobre aún.', style: TextStyle(color: AppTheme.textMuted)),
                  );
                }
                return ListView.separated(
                  itemCount: list.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (ctx, i) {
                    final item = list[i];
                    final isDirecto = item.origen == 'directo';
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        backgroundColor: isDirecto ? AppTheme.chart(2).withAlpha(20) : AppTheme.warnColor.withAlpha(20),
                        child: Icon(
                          isDirecto ? Icons.shopping_bag_outlined : Icons.repeat,
                          color: isDirecto ? AppTheme.chart(2) : AppTheme.warnColor,
                          size: 18,
                        ),
                      ),
                      title: Text(item.concepto, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      subtitle: Text(
                        '${item.fecha.split("T")[0]} • ${isDirecto ? "Anotado en el sobre" : "De tus gastos"}',
                        style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatCOP(item.monto),
                            style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.negColor, fontSize: 14),
                          ),
                          if (isDirecto)
                            IconButton(
                              icon: Icon(Icons.delete_outline, color: AppTheme.textMuted, size: 18),
                              onPressed: () async {
                                await SobresRepository.eliminarGastoDirecto(item.id!);
                                _reload(notifyParent: true);
                              },
                            ),
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Bottom Sheet para crear un nuevo sobre
// ---------------------------------------------------------------------------
class _CrearSobreSheet extends StatefulWidget {
  final List<_SobrePlantilla> plantillas;
  final Map<String, IconData> iconMap;
  final String mesReferencia;
  final VoidCallback onCreado;

  const _CrearSobreSheet({
    required this.plantillas,
    required this.iconMap,
    required this.mesReferencia,
    required this.onCreado,
  });

  @override
  State<_CrearSobreSheet> createState() => _CrearSobreSheetState();
}

class _CrearSobreSheetState extends State<_CrearSobreSheet> {
  int _selectedIndex = 0;
  List<Map<String, dynamic>> _categorias = const [];
  int? _categoriaId;

  @override
  void initState() {
    super.initState();
    _cargarCategorias().then((c) {
      if (mounted) setState(() { _categorias = c; _proponerCategoria(); });
    });
  }

  void _proponerCategoria() =>
      _categoriaId = DatabaseService.categoriaDeSobre(widget.plantillas[_selectedIndex].nombre, _categorias);

  final _montoController = TextEditingController();

  @override
  void dispose() {
    _montoController.dispose();
    super.dispose();
  }

  Color _parseColor(String hex) {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.only(
        top: 20,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppTheme.radiusSheet),
          topRight: Radius.circular(AppTheme.radiusSheet),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppTheme.textMuted,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'CREAR NUEVO SOBRE',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, letterSpacing: 0.5, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 16),

          // Grid de plantillas
          SizedBox(
            height: 120,
            child: GridView.builder(
              scrollDirection: Axis.horizontal,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 0.55,
              ),
              itemCount: widget.plantillas.length,
              itemBuilder: (_, i) {
                final p = widget.plantillas[i];
                final selected = _selectedIndex == i;
                final color = _parseColor(p.color);
                final icon = widget.iconMap[p.icono] ?? Icons.more_horiz_rounded;

                return GestureDetector(
                  onTap: () => setState(() { _selectedIndex = i; _proponerCategoria(); }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: selected ? color.withAlpha(20) : AppTheme.bgCardWarm,
                      borderRadius: BorderRadius.circular(AppTheme.radiusMd),
                      border: Border.all(
                        color: selected ? color : AppTheme.borderLight,
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 16, color: selected ? color : AppTheme.textMuted),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            p.nombre,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                              color: selected ? color : AppTheme.textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 16),

          _SelectorCategoria(
            key: ValueKey((_selectedIndex, _categorias.length)),
            categorias: _categorias,
            valor: _categoriaId,
            onChanged: (v) => _categoriaId = v,
          ),
          const SizedBox(height: 16),

          // Monto
          TextField(
            controller: _montoController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Monto a asignar',
              prefixText: '\$ ',
              filled: true,
              fillColor: AppTheme.bgCardWarm,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.borderLight)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppTheme.radiusMd), borderSide: BorderSide(color: AppTheme.primary, width: 2)),
            ),
          ),
          const SizedBox(height: 16),

          // Botón
          SizedBox(
            width: double.infinity,
            height: 48,
            child: ElevatedButton(
              onPressed: () async {
                final monto = double.tryParse(_montoController.text) ?? 0;
                final plantilla = widget.plantillas[_selectedIndex];
                final sobre = Sobre(
                  nombre: plantilla.nombre,
                  montoAsignado: monto,
                  color: plantilla.color,
                  icono: plantilla.icono,
                  mesReferencia: widget.mesReferencia,
                  categoriaId: _categoriaId,
                );
                await SobresRepository.crear(sobre);
                widget.onCreado();
                if (!context.mounted) return;
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.onPrimary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusCc)),
              ),
              child: const Text('CREAR SOBRE', style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.5)),
            ),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Plantilla base para categorías de sobres
// ---------------------------------------------------------------------------
class _SobrePlantilla {
  final String nombre;
  final String color;
  final String icono;
  const _SobrePlantilla(this.nombre, this.color, this.icono);
}

Future<List<Map<String, dynamic>>> _cargarCategorias() =>
    DatabaseService.instance.query('SELECT * FROM categorias_gasto WHERE activa = 1 ORDER BY id');

/// Tarjeta destacada para clonar sobres del mes anterior cuando el mes actual está vacío.
class _CopiarMesAnteriorCard extends StatefulWidget {
  final String mesAnteriorLabel;
  final int cantidadPrevios;
  final Future<void> Function(bool conRollover) onCopiar;

  const _CopiarMesAnteriorCard({
    required this.mesAnteriorLabel,
    required this.cantidadPrevios,
    required this.onCopiar,
  });

  @override
  State<_CopiarMesAnteriorCard> createState() => _CopiarMesAnteriorCardState();
}

class _CopiarMesAnteriorCardState extends State<_CopiarMesAnteriorCard> {
  bool _conRollover = true;
  bool _copiando = false;

  @override
  Widget build(BuildContext context) {
    final etiquetaMes = widget.mesAnteriorLabel;
    return GTarjeta(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              const GIcono(Icons.content_copy_rounded, tono: GTono.entrada),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Copiar sobres de $etiquetaMes',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${widget.cantidadPrevios} ${widget.cantidadPrevios == 1 ? 'sobre disponible' : 'sobres disponibles'} con sus categorías.',
                      style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
              value: _conRollover,
              onChanged: _copiando ? null : (v) => setState(() => _conRollover = v),
              title: Text('Con rollover del saldo positivo', style: AppTheme.cuerpo),
              subtitle: Text(
                'Suma lo que sobró en cada sobre del mes anterior.',
                style: AppTheme.cuerpoSecundario,
              ),
              activeThumbColor: AppTheme.primary,
              contentPadding: EdgeInsets.zero,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimary,
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppTheme.radiusSm + 2)),
            ),
            onPressed: _copiando
                ? null
                : () async {
                    setState(() => _copiando = true);
                    try {
                      await widget.onCopiar(_conRollover);
                    } finally {
                      if (mounted) setState(() => _copiando = false);
                    }
                  },
            icon: _copiando
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.onPrimary),
                  )
                : const Icon(Icons.copy_all_rounded, size: 20),
            label: Text(
              'Copiar sobres de $etiquetaMes',
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// Categoría cuyos gastos descuentan solos del sobre.
class _SelectorCategoria extends StatelessWidget {
  final List<Map<String, dynamic>> categorias;
  final int? valor;
  final ValueChanged<int?> onChanged;
  const _SelectorCategoria({super.key, required this.categorias, required this.valor, required this.onChanged});

  @override
  Widget build(BuildContext context) => GCampo(
        etiqueta: 'Descontar automáticamente los gastos de',
        child: DropdownButtonFormField<int?>(
          initialValue: valor,
          isExpanded: true,
          decoration: GEntrada.texto(),
          dropdownColor: AppTheme.bgCard,
          style: TextStyle(color: AppTheme.textPrimary),
          items: [
            const DropdownMenuItem<int?>(value: null, child: Text('Ninguna: los anoto a mano')),
            for (final c in categorias) DropdownMenuItem<int?>(value: c['id'] as int, child: Text('${c['nombre']}')),
          ],
          onChanged: onChanged,
        ),
      );
}
