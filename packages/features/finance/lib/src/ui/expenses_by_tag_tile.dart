import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_tags/lifeos_tags.dart';

import '../finance_math.dart';
import '../model.dart';
import '../providers.dart';
import 'common.dart';

/// Diagramm-Kachel: Ausgaben dieses Monats nach Kategorie als Donut.
class ExpensesByTagTile extends ConsumerWidget {
  const ExpensesByTagTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  /// Mehr Stücke werden zu „Weitere“ zusammengefasst.
  static const _maxSegments = 5;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final today = dateOnly((clock ?? DateTime.now)());
    final entries = ref.watch(financeEntriesProvider).value ?? const <FinanceEntry>[];
    final tags = ref.watch(tagsProvider(TagScope.finance)).value ?? const <TagItem>[];
    final shares = expensesByTag(entries, tags, today);
    final total = shares.fold<int>(0, (sum, s) => sum + s.cents);
    final shown = shares.take(_maxSegments).toList();
    final rest = shares.skip(_maxSegments).fold<int>(0, (sum, s) => sum + s.cents);
    Color colorOf(TagShare share) => share.tag == null ? scheme.outline : tagColor(share.tag!.colorIndex);
    final legend = [
      for (final share in shown) (name: share.name, cents: share.cents, color: colorOf(share)),
      if (rest > 0) (name: 'Weitere', cents: rest, color: scheme.outlineVariant),
    ];

    return DashboardCard(
      title: 'Ausgaben nach Kategorie',
      icon: Icons.donut_large,
      onTap: onOpen,
      trailing: Text(germanMonths[today.month - 1]),
      child: total == 0
          ? const TileMessage('Diesen Monat noch keine Ausgaben.')
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  flex: 2,
                  child: DonutChart(
                    segments: [
                      for (final item in legend)
                        DonutSegment(value: item.cents.toDouble(), color: item.color, label: item.name),
                    ],
                    center: formatEuroShort(total),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: TileList(children: [
                    for (final item in legend)
                      TileRow(
                        leading: CircleAvatar(radius: 5, backgroundColor: item.color),
                        text: item.name,
                        trailing: formatEuroShort(item.cents),
                      ),
                  ]),
                ),
              ],
            ),
    );
  }
}
