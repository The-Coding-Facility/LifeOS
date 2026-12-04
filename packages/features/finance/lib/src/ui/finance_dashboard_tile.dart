import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_tags/lifeos_tags.dart';

import '../finance_math.dart';
import '../model.dart';
import '../providers.dart';

/// Dashboard-Kachel: Kontostand und Ausgaben des Monats. Breit dazu der
/// Verlauf der letzten 30 Tage, Groß zusätzlich die Budgets.
class FinanceDashboardTile extends ConsumerWidget {
  const FinanceDashboardTile({super.key, required this.onOpen, this.size = TileSize.small, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = dateOnly((clock ?? DateTime.now)());
    final all = ref.watch(financeEntriesProvider).value ?? const <FinanceEntry>[];
    final tags = ref.watch(tagsProvider(TagScope.finance)).value ?? const <TagItem>[];

    Widget body;
    if (all.isEmpty) {
      body = const TileMessage('Noch keine Buchungen.');
    } else {
      final month = monthTotals(all, today: today, months: 1).single;
      final figure = KpiValue(
        value: formatCents(balance(all, upTo: today)),
        label: 'Kontostand',
        detail: 'Ausgaben ${germanMonthsShort[today.month - 1]}: ${formatCents(month.expenseCents)}',
      );
      if (size == TileSize.small) {
        body = figure;
      } else {
        final trend = Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(flex: 5, child: figure),
            const SizedBox(width: 12),
            Expanded(
              flex: 6,
              child: Sparkline(values: [for (final c in balanceSeries(all, today: today, days: 30)) c / 100]),
            ),
          ],
        );
        if (size == TileSize.wide) {
          body = trend;
        } else {
          final budgets = [
            for (final tag in tags)
              if (tag.hasBudget) budgetFor(tag, all, today),
          ]..sort((a, b) => b.ratio.compareTo(a.ratio));
          body = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 2, child: trend),
              const SizedBox(height: 10),
              Expanded(
                flex: 3,
                child: budgets.isEmpty
                    ? const TileMessage('Keine Budgets festgelegt.')
                    : TileList(children: [
                        for (final status in budgets)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  status.remainingCents >= 0
                                      ? '${status.tag.name}: noch ${formatCents(status.remainingCents)}'
                                      : '${status.tag.name}: ${formatCents(-status.remainingCents)} drüber',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall,
                                ),
                                const SizedBox(height: 3),
                                BudgetBar(
                                  value: status.spentCents,
                                  limit: status.limitCents,
                                  color: tagColor(status.tag.colorIndex),
                                ),
                              ],
                            ),
                          ),
                      ]),
              ),
            ],
          );
        }
      }
    }

    return DashboardCard(
      title: 'Finanzen',
      icon: Icons.account_balance_wallet_outlined,
      onTap: onOpen,
      child: body,
    );
  }
}
