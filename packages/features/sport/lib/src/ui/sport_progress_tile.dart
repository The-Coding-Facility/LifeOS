import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart' show weekStart;

import '../model.dart';
import '../providers.dart';
import '../sport_math.dart';
import 'sport_page.dart' show formatNumber;

/// Kennzahl-Kachel: Gewichtsverlauf der letzten 90 Tage und Trainings
/// dieser Woche.
class SportProgressTile extends ConsumerWidget {
  const SportProgressTile({super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = dateOnly((clock ?? DateTime.now)());
    final body = ref.watch(bodyEntriesProvider).value ?? const <BodyEntry>[];
    final workouts = ref.watch(workoutSessionsProvider).value ?? const <WorkoutSession>[];
    final series = measureSeries(body, Measure.weight, from: DateTime(today.year, today.month, today.day - 90));
    final monday = weekStart(today);
    final thisWeek = workouts.where((w) => !w.startedAt.isBefore(monday)).length;
    final change = series.length < 2 ? null : series.last.value - series.first.value;

    return SectionCard(
      title: 'Sport-Fortschritt',
      icon: Icons.trending_up,
      action: TextButton(onPressed: onOpen, child: const Text('Sport')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (series.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Noch kein Gewicht unter „Über mich“ eingetragen.'),
            )
          else ...[
            LineChartView(
              height: 90,
              values: [for (final p in series) (p.value * 10).round()],
              formatValue: (v) => '${formatNumber(v / 10)} kg',
            ),
            Text(
              [
                'Aktuell ${formatNumber(series.last.value)} kg',
                if (change != null) '${change > 0 ? '+' : change < 0 ? '−' : '±'}${formatNumber(change.abs())} kg in 90 Tagen',
              ].join(' · '),
              style: theme.textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 4),
          Text(
            thisWeek == 1 ? '1 Training diese Woche' : '$thisWeek Trainings diese Woche',
            style: theme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}
