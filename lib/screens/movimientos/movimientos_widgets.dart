part of '../movimientos_screen.dart';

// ── Header ────────────────────────────────────────────────────────────────

class _MovHeader extends StatelessWidget {
  final VoidCallback onFilter;
  const _MovHeader({required this.onFilter});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        top: MediaQuery.of(context).padding.top + 8,
        left: 16,
        right: 16,
        bottom: 8,
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Movimientos',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          GestureDetector(
            onTap: onFilter,
            child: Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppTheme.bgCard,
                borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                border: Border.all(color: AppTheme.borderLight),
              ),
              child: Icon(Icons.tune_rounded, size: 18, color: AppTheme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Period Selector ───────────────────────────────────────────────────────

class _PeriodSelector extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  static const _labels = ['Semana', 'Mes', 'Año'];

  const _PeriodSelector({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Row(
        children: List.generate(_labels.length, (i) {
          final active = i == selected;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i < _labels.length - 1 ? 8 : 0),
              child: GestureDetector(
                onTap: () => onSelect(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: active ? AppTheme.primary : AppTheme.bgCard,
                    borderRadius: BorderRadius.circular(AppTheme.radiusSm),
                    border: Border.all(
                      color: active ? AppTheme.primary : AppTheme.borderLight,
                    ),
                  ),
                  child: Text(
                    _labels[i],
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: active ? Colors.white : AppTheme.textMuted,
                    ),
                  ),
                ),
              ),
            ),
          );
        }),
      ),
    );
  }
}

// ── Resumen Card ─────────────────────────────────────────────────────────

class _ResumenCard extends StatelessWidget {
  final AsyncValue<List<Ingreso>> ingresosAsync;
  final AsyncValue<List<GastoFijo>> gastosAsync;

  const _ResumenCard({
    required this.ingresosAsync,
    required this.gastosAsync,
  });

  @override
  Widget build(BuildContext context) {
    final ingresos = ingresosAsync.value ?? [];
    final gastos   = gastosAsync.value ?? [];
    final totalInc = ingresos.fold<double>(0, (s, i) => s + i.monto);
    final totalExp = gastos.fold<double>(0, (s, g) => s + g.monto);
    final balance  = totalInc - totalExp;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        decoration: BoxDecoration(
          color: AppTheme.bgCard,
          borderRadius: BorderRadius.circular(AppTheme.radiusMd),
          border: Border.all(color: AppTheme.borderSoft),
        ),
        child: Row(
          children: [
            _ResumenItem(label: 'Ingresos', value: totalInc, color: AppTheme.success),
            _Divider(),
            _ResumenItem(label: 'Gastos', value: totalExp, color: AppTheme.danger),
            _Divider(),
            _ResumenItem(label: 'Balance', value: balance, color: AppTheme.textPrimary),
          ],
        ),
      ),
    );
  }
}

class _ResumenItem extends StatelessWidget {
  final String label;
  final double value;
  final Color color;
  const _ResumenItem({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 4),
          FittedBox(
            child: Text(
              formatCOP(value),
              style: AppTheme.monoStyle(
                color: color,
                fontSize: 16,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    width: 1,
    height: 40,
    color: AppTheme.borderSoft,
    margin: const EdgeInsets.symmetric(horizontal: 8),
  );
}

// ── Sobres Carrusel ───────────────────────────────────────────────────────

class _SobresCarrusel extends StatelessWidget {
  final List<Sobre> sobres;
  final VoidCallback? onTap;
  const _SobresCarrusel({required this.sobres, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (sobres.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.bgCardWarm,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.borderSoft),
          ),
          child: Text(
            'Sin sobres configurados. Toca "+ Sobre" para crear uno.',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
          ),
        ),
      );
    }

    return SizedBox(
      height: 145,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: sobres.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (_, i) => GestureDetector(
          onTap: onTap,
          child: _SobreCard(sobre: sobres[i]),
        ),
      ),
    );
  }
}

class _SobreCard extends StatelessWidget {
  final Sobre sobre;
  const _SobreCard({required this.sobre});

  Color _parseColor() {
    try {
      final hex = sobre.color.replaceAll('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return AppTheme.primary;
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _parseColor();
    final pct = sobre.porcentajeUsado;
    final isOverBudget = pct >= 1.0;

    return Container(
      width: 140,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.bgCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOverBudget ? AppTheme.danger.withAlpha(100) : AppTheme.borderSoft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: color.withAlpha(25),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.account_balance_wallet_rounded, color: color, size: 16),
          ),
          const SizedBox(height: 8),
          Text(
            sobre.nombre,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: LinearProgressIndicator(
              value: pct,
              minHeight: 4,
              backgroundColor: AppTheme.borderSoft,
              valueColor: AlwaysStoppedAnimation<Color>(
                isOverBudget ? AppTheme.danger : color,
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            formatCOP(sobre.disponible),
            style: AppTheme.monoStyle(
              color: isOverBudget ? AppTheme.danger : color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            isOverBudget ? 'excedido' : 'de ${formatCOP(sobre.montoAsignado)}',
            style: TextStyle(fontSize: 11, color: AppTheme.textMuted),
          ),
        ],
      ),
    );
  }
}

// ── Section Header ────────────────────────────────────────────────────────

class _SectionHeader extends StatelessWidget {
  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SectionHeader({
    required this.title,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          if (actionLabel != null)
            GestureDetector(
              onTap: onAction,
              child: Text(
                actionLabel!,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Transaction list items ────────────────────────────────────────────────

class _TxDateHeader extends StatelessWidget {
  final String label;
  const _TxDateHeader({required this.label});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: AppTheme.textMuted,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class _TransactionRow extends ConsumerWidget {
  final _TxItem tx;
  const _TransactionRow({required this.tx});

  Color _parseCat() {
    if (tx.color == null) return tx.isIngreso ? AppTheme.success : AppTheme.danger;
    try {
      final hex = tx.color!.replaceAll('#', '');
      return Color(int.parse('FF$hex', radix: 16));
    } catch (_) {
      return tx.isIngreso ? AppTheme.success : AppTheme.danger;
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = AppTheme.legible(_parseCat());
    final bgColor = color.withAlpha(25);

    return InkWell(
      onTap: () {
        if (tx.isIngreso && tx.ingreso != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            builder: (_) => FormIngreso(
              ingreso: tx.ingreso,
              onSave: (_) {
                ref.refrescarDatos();
              },
            ),
          );
        } else if (!tx.isIngreso && tx.gasto != null) {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            backgroundColor: AppTheme.bgCard,
            shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
            builder: (_) => FormGasto(
              gastoExistente: tx.gasto,
              onSave: (_) {
                ref.refrescarDatos();
              },
            ),
          );
        }
      },
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        decoration: BoxDecoration(
          color: Colors.transparent,
          border: Border(bottom: BorderSide(color: AppTheme.borderLight, width: 1)),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                tx.isIngreso ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.nombre,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${tx.isIngreso ? 'Ingreso' : 'Gasto'} · ${tx.categoria}',
                    style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              '${tx.isIngreso ? '+' : '-'}\$${formatCOP(tx.monto).replaceAll('\$', '').trim()}',
              style: AppTheme.monoStyle(
                color: color,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Empty state ───────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final String periodo;
  const _EmptyState({required this.periodo});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.bgCardWarm,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.receipt_long_rounded, color: AppTheme.primary, size: 40),
          ),
          const SizedBox(height: 16),
          Text(
            'Sin movimientos este $periodo',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Usa el botón + para registrar ingresos o gastos',
            style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
            textAlign: TextAlign.center,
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
