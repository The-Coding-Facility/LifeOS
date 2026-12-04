import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../finance_math.dart';
import '../model.dart';
import '../providers.dart';
import 'common.dart';

/// Diagramm-Kachel: Ausgaben je Monat (Breit 6, Groß 12 Monate).
class ExpensesTrendTile extends ConsumerWidget {
  const ExpensesTrendTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final entries = ref.watch(financeEntriesProvider).value ?? const <FinanceEntry>[];
    final months = monthTotals(entries, today: today, months: size == TileSize.large ? 12 : 6);
    final finished = months.take(months.length - 1).toList();
    final average = finished.isEmpty
        ? 0
        : (finished.fold<int>(0, (sum, m) => sum + m.expenseCents) / finished.length).round();
    return DashboardCard(
      title: 'Ausgaben je Monat',
      icon: Icons.bar_chart,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: BarChartView(
              height: null,
              formatValue: formatEuroShort,
              groups: [
                for (final m in months)
                  BarGroup(
                    label: germanMonthsShort[m.month.month - 1],
                    values: [BarValue(m.expenseCents, expenseColor(context))],
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Ø der letzten ${finished.length} Monate: ${formatCents(average)}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
