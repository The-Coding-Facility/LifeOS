import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../report_math.dart';

/// Diagramm-Kachel: Schlafdauer aus dem Daily Report. Klein: Ø der letzten
/// 7 Nächte. Breit: 14 Nächte als Balken, Groß: 30.
class SleepTile extends ConsumerWidget {
  const SleepTile({super.key, required this.onOpen, this.size = TileSize.small, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  static String _hours(double hours) => formatDuration(Duration(minutes: (hours * 60).round()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final reports = ref.watch(dailyReportsProvider).value ?? const <DailyReport>[];
    final days = switch (size) {
      TileSize.small => 7,
      TileSize.wide => 14,
      TileSize.large => 30,
    };
    final hours = sleepHours([for (final r in reports) (date: r.date, sleep: r.sleep)], today, days: days);
    final week = averageOf(hours.skip(hours.length - 7));
    final last = hours.last ?? (hours.length > 1 ? hours[hours.length - 2] : null);

    Widget body;
    if (averageOf(hours) == null) {
      body = const TileMessage('Schlafzeiten im Daily Report eintragen.');
    } else if (size == TileSize.small) {
      body = KpiValue(
        value: week == null ? '–' : _hours(week),
        label: 'Ø 7 Nächte',
        detail: last == null ? null : 'Zuletzt ${_hours(last)}',
      );
    } else {
      body = MiniBars(
        values: [for (final h in hours) h ?? 0],
        labels: [
          for (var i = days - 1; i >= 0; i--)
            size == TileSize.wide
                ? germanWeekdaysShort[DateTime(today.year, today.month, today.day - i).weekday - 1]
                : '${DateTime(today.year, today.month, today.day - i).day}',
        ],
      );
    }

    return DashboardCard(
      title: 'Schlaf',
      icon: Icons.bedtime_outlined,
      onTap: onOpen,
      trailing: size == TileSize.small || week == null ? null : Text('Ø ${_hours(week)}'),
      child: body,
    );
  }
}
