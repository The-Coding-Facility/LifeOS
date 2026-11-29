import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../finance_math.dart';
import '../model.dart';
import '../providers.dart';
import 'common.dart';

/// Kennzahl-Kachel: Ausgaben der letzten sechs Monate.
class ExpensesTrendTile extends ConsumerWidget {
  const ExpensesTrendTile({super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final entries = ref.watch(financeEntriesProvider).value ?? const <FinanceEntry>[];
    final months = monthTotals(entries, today: today, months: 6);
    final finished = months.take(months.length - 1).toList();
    final average = finished.isEmpty
        ? 0
        : (finished.fold<int>(0, (sum, m) => sum + m.expenseCents) / finished.length).round();
    return SectionCard(
      title: 'Ausgaben je Monat',
      icon: Icons.bar_chart,
      action: TextButton(onPressed: onOpen, child: const Text('Finanzen')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          BarChartView(
            height: 140,
            formatValue: formatEuroShort,
            groups: [
              for (final m in months)
                BarGroup(
                  label: germanMonthsShort[m.month.month - 1],
                  values: [BarValue(m.expenseCents, expenseColor(context))],
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Ø der letzten ${finished.length} Monate: ${formatCents(average)}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
