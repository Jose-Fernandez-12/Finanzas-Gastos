part of '../movimientos_screen.dart';

const _mesesLargos = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
  'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
];
const _diasLargos = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];

/// Fecha larga y capitalizada, como el tablero: «Viernes, 18 de diciembre».
String fechaLarga(DateTime d) {
  final s = '${_diasLargos[d.weekday - 1]}, ${d.day} de ${_mesesLargos[d.month - 1]}';
  return s[0].toUpperCase() + s.substring(1);
}

// ── Resumen del mes: dos tarjetas de estadística (.od-grid 2) ───────────────

class _ResumenMovimientos extends StatelessWidget {
  final double entradas;
  final double salidas;

  const _ResumenMovimientos({required this.entradas, required this.salidas});

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: GEstadistica(
              etiqueta: 'Entradas',
              valor: '+${formatCOP(entradas)}',
              color: AppTheme.posColor,
              tamano: 18,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: GEstadistica(
              etiqueta: 'Salidas',
              valor: formatCOP(salidas),
              tamano: 18,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Encabezado de grupo (.group-h) ───────────────────────────────────────────

class _TxDateHeader extends StatelessWidget {
  final String label;
  final bool primero;
  const _TxDateHeader({required this.label, this.primero = false});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(4, primero ? 0 : 16, 4, 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: AppTheme.cuerpo.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
        ),
      ),
    );
  }
}

// ── Fila de movimiento (.li con .kind, .amt y eliminar bare) ─────────────────

class _TransactionRow extends ConsumerWidget {
  final _TxItem tx;
  const _TransactionRow({required this.tx});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = tx.isIngreso ? AppTheme.posColor : AppTheme.textPrimary;

    return GFila(
      leading: GIcono(
        tx.esPagoTarjeta
            ? Icons.credit_card_rounded
            : tx.isIngreso ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        tono: tx.isIngreso ? GTono.entrada : GTono.neutral,
      ),
      titulo: tx.nombre,
      meta: '${tx.esPagoTarjeta ? 'Pago de tarjeta' : tx.isIngreso ? 'Ingreso' : 'Gasto'} · ${tx.categoria}',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          GCifra(
            '${tx.isIngreso ? '+' : '−'}${formatCOP(tx.monto)}',
            color: color,
            tamano: 15,
            peso: FontWeight.w700,
          ),
          if (!tx.esPagoTarjeta) IconButton(
            tooltip: 'Eliminar ${tx.nombre}',
            visualDensity: VisualDensity.compact,
            onPressed: () => _eliminar(context, ref),
            icon: Icon(Icons.delete_outline_rounded, color: AppTheme.textMuted, size: 20),
          ),
        ],
      ),
      onTap: tx.esPagoTarjeta ? null : () => _editar(context, ref),
    );
  }

  void _editar(BuildContext context, WidgetRef ref) {
    final Widget? hoja = tx.isIngreso && tx.ingreso != null
        ? FormIngreso(ingreso: tx.ingreso, onSave: (_) => ref.refrescarDatos())
        : (!tx.isIngreso && tx.gasto != null)
            ? FormGasto(gastoExistente: tx.gasto, onSave: (_) => ref.refrescarDatos())
            : null;
    if (hoja == null) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => hoja,
    );
  }

  Future<void> _eliminar(BuildContext context, WidgetRef ref) async {
    final ok = await mostrarConfirmarBorrado(
      context,
      titulo: '¿Eliminar este movimiento?',
      detalle: '${tx.nombre} · ${formatCOP(tx.monto)}',
    );
    if (ok != true) return;
    if (tx.isIngreso && tx.ingreso != null) {
      await LocalRepository.instance.deleteIngreso(tx.ingreso!.id);
    } else if (!tx.isIngreso && tx.gasto != null) {
      await LocalRepository.instance.deleteGastoFijo(tx.gasto!.id);
    }
    ref.refrescarDatos();
  }
}

// ── Estado vacío (textos del tablero por filtro) ─────────────────────────────

class _EmptyState extends StatelessWidget {
  final String filtro;
  final int tipo;
  const _EmptyState({required this.filtro, required this.tipo});

  @override
  Widget build(BuildContext context) {
    final (titulo, mensaje) = switch (tipo) {
      1 => ('Sin ingresos este mes', 'Cuando registres un ingreso aparecerá aquí.'),
      2 => ('Sin gastos este mes', 'Cuando registres un gasto aparecerá aquí.'),
      3 => ('Sin pagos de tarjeta', 'Cuando pagues una cuota o hagas un abono aparecerá aquí.'),
      _ => ('Sin movimientos', 'Registra tu primer ingreso o gasto con el botón Agregar.'),
    };
    return GTarjeta(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.swap_horiz_rounded, color: AppTheme.textMuted, size: 40),
          const SizedBox(height: 12),
          Text(titulo, textAlign: TextAlign.center, style: AppTheme.tituloSeccion),
          const SizedBox(height: 6),
          Text(mensaje, textAlign: TextAlign.center, style: AppTheme.cuerpoSecundario),
        ],
      ),
    );
  }
}

// ── Data models (privados) ────────────────────────────────────────────────

class _DateHeader {
  final String label;
  const _DateHeader({required this.label});
}

class _TxItem {
  final String id;
  final String nombre;
  final String categoria;
  final double monto;
  final String fecha;
  final bool isIngreso;
  final bool esPagoTarjeta;
  final String? color;
  final Ingreso? ingreso;
  final GastoFijo? gasto;

  const _TxItem({
    required this.id,
    required this.nombre,
    required this.categoria,
    required this.monto,
    required this.fecha,
    required this.isIngreso,
    this.esPagoTarjeta = false,
    this.color,
    this.ingreso,
    this.gasto,
  });
}
