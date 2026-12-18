part of '../presupuesto_base_cero_screen.dart';

// ---------------------------------------------------------------------------
// Sobre Card (visual premium tipo "sobre de correo")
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

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderLight),
        boxShadow: [
          BoxShadow(
            color: color.withAlpha(10),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header del sobre
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [color.withAlpha(20), color.withAlpha(8)],
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
              ),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(16),
                topRight: Radius.circular(16),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, color: color, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    sobre.nombre,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatCOP(sobre.montoAsignado),
                      style: AppTheme.monoStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    Text(
                      'presupuestado',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
                    ),
                  ],
                ),
                PopupMenuButton<String>(
                  icon: Icon(Icons.more_vert_rounded, size: 20, color: AppTheme.textMuted),
                  onSelected: (val) {
                    if (val == 'edit') onEdit();
                    if (val == 'delete') onDelete();
                  },
                  itemBuilder: (ctx) => [
                    const PopupMenuItem(value: 'edit', child: Text('Editar Presupuesto')),
                    const PopupMenuItem(value: 'delete', child: Text('Eliminar Sobre', style: TextStyle(color: Colors.red))),
                  ],
                ),
              ],
            ),
          ),

          // Cuerpo del sobre
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
            child: Column(
              children: [
                // Barra de progreso
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: sobre.porcentajeUsado,
                    backgroundColor: AppTheme.bgCardWarm,
                    valueColor: AlwaysStoppedAnimation(
                      sobre.porcentajeUsado > 0.9 ? const Color(0xFFEF4444) : color,
                    ),
                    minHeight: 6,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Gastado: ${formatCOP(sobre.gastado)}',
                      style: TextStyle(fontSize: 11, color: AppTheme.textMuted, fontWeight: FontWeight.w500),
                    ),
                    Text(
                      'Disponible: ${formatCOP(sobre.disponible)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: sobre.disponible < 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: onRegistrarGasto,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Registrar Gasto', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: color,
                          side: BorderSide(color: color.withAlpha(80)),
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      onPressed: onVerHistorial,
                      icon: const Icon(Icons.receipt_long_rounded, size: 18),
                      tooltip: 'Ver movimientos',
                      style: IconButton.styleFrom(
                        backgroundColor: AppTheme.bgCardWarm,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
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
                  return const Center(
                    child: Text('No hay gastos registrados en este sobre aún.', style: TextStyle(color: Colors.grey)),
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
                        backgroundColor: isDirecto ? Colors.blue.withAlpha(20) : Colors.orange.withAlpha(20),
                        child: Icon(
                          isDirecto ? Icons.shopping_bag_outlined : Icons.repeat,
                          color: isDirecto ? Colors.blue : Colors.orange,
                          size: 18,
                        ),
                      ),
                      title: Text(item.concepto, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                      subtitle: Text(
                        '${item.fecha.split("T")[0]} • ${isDirecto ? "Directo" : "Gasto / Tarjeta"}',
                        style: const TextStyle(fontSize: 11, color: Colors.grey),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            formatCOP(item.monto),
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent, fontSize: 14),
                          ),
                          if (isDirecto)
                            IconButton(
                              icon: const Icon(Icons.delete_outline, color: Colors.grey, size: 18),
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
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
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
                  onTap: () => setState(() => _selectedIndex = i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: selected ? color.withAlpha(20) : AppTheme.bgCardWarm,
                      borderRadius: BorderRadius.circular(12),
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

          // Monto
          TextField(
            controller: _montoController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: 'Monto a asignar',
              prefixText: '\$ ',
              filled: true,
              fillColor: AppTheme.bgCardWarm,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: AppTheme.borderLight)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: AppTheme.primary, width: 2)),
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
                );
                await SobresRepository.crear(sobre);
                widget.onCreado();
                if (!context.mounted) return;
                Navigator.pop(context);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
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
