part of '../movimientos_screen.dart';

// ── Resumen del periodo: entradas y salidas ───────────────────────────────

class _ResumenMovimientos extends StatelessWidget {
  final double entradas;
  final double salidas;
  final double balance;

  const _ResumenMovimientos({required this.entradas, required this.salidas, required this.balance});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IntrinsicHeight(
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
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Balance del periodo: ${balance < 0 ? '−' : ''}${formatCOP(balance.abs())}',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ),
      ],
    );
  }
}

// ── Encabezado de grupo por día ───────────────────────────────────────────

class _TxDateHeader extends StatelessWidget {
  final String label;
  const _TxDateHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
      child: Semantics(
        header: true,
        child: Text(
          label,
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppTheme.textSecondary),
        ),
      ),
    );
  }
}

// ── Fila de movimiento ────────────────────────────────────────────────────

class _TransactionRow extends ConsumerWidget {
  final _TxItem tx;
  const _TransactionRow({required this.tx});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = tx.isIngreso ? AppTheme.posColor : AppTheme.textPrimary;

    return GFila(
      leading: GIcono(
        tx.isIngreso ? Icons.trending_up_rounded : Icons.trending_down_rounded,
        tono: tx.isIngreso ? GTono.entrada : GTono.neutral,
      ),
      titulo: tx.nombre,
      meta: '${tx.isIngreso ? 'Ingreso' : 'Gasto'} · ${tx.categoria}',
      trailing: GCifra('${tx.isIngreso ? '+' : '−'}${formatCOP(tx.monto)}', color: color, tamano: 15, peso: FontWeight.w700),
      onTap: () {
        if (tx.isIngreso && tx.ingreso != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
            builder: (_) => FormIngreso(
              ingreso: tx.ingreso,
              onSave: (_) => ref.refrescarDatos(),
            ),
          );
        } else if (!tx.isIngreso && tx.gasto != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppTheme.radiusSheet))),
            builder: (_) => FormGasto(
              gastoExistente: tx.gasto,
              onSave: (_) => ref.refrescarDatos(),
            ),
          );
        }
      },
    );
  }
}

// ── Estado vacío ──────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String periodo;
  const _EmptyState({required this.periodo});

  @override
  Widget build(BuildContext context) {
    return GTarjeta(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.receipt_long_rounded, color: AppTheme.textMuted, size: 40),
          const SizedBox(height: 12),
          Text(
            'Sin movimientos este $periodo',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppTheme.textPrimary),
          ),
          const SizedBox(height: 6),
          Text(
            'Usa el botón Agregar para registrar ingresos o gastos.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: AppTheme.textMuted),
          ),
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
    this.color,
    this.ingreso,
    this.gasto,
  });
}
