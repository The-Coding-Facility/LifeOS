import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart' show weekStart;

import '../model.dart';
import '../providers.dart';
import '../sport_math.dart';
import 'sport_page.dart' show formatNumber;

/// Kennzahl-Kachel: Gewicht der letzten 90 Tage und Trainings dieser Woche.
/// Breit mit Sparkline, Groß mit Liniendiagramm.
class SportProgressTile extends ConsumerWidget {
  const SportProgressTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final body = ref.watch(bodyEntriesProvider).value ?? const <BodyEntry>[];
    final workouts = ref.watch(workoutSessionsProvider).value ?? const <WorkoutSession>[];
    final series = measureSeries(body, Measure.weight, from: DateTime(today.year, today.month, today.day - 90));
    final monday = weekStart(today);
    final thisWeek = workouts.where((w) => !w.startedAt.isBefore(monday)).length;
    final change = series.length < 2 ? null : series.last.value - series.first.value;
    final trainings = thisWeek == 1 ? '1 Training diese Woche' : '$thisWeek Trainings diese Woche';
    final changeText = change == null
        ? null
        : '${change > 0 ? '+' : change < 0 ? '−' : '±'}${formatNumber(change.abs())} kg in 90 Tagen';

    Widget content;
    if (series.isEmpty) {
      content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Expanded(child: TileMessage('Noch kein Gewicht unter „Über mich“ eingetragen.')),
          Text(trainings, maxLines: 1, overflow: TextOverflow.ellipsis),
        ],
      );
    } else {
      final figure = KpiValue(value: '${formatNumber(series.last.value)} kg', label: changeText, detail: trainings);
      content = switch (size) {
        TileSize.small => figure,
        TileSize.wide => Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 5, child: figure),
              const SizedBox(width: 12),
              Expanded(flex: 6, child: Sparkline(values: [for (final p in series) p.value])),
            ],
          ),
        TileSize.large => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 64, child: figure),
              const SizedBox(height: 8),
              Expanded(
                child: LineChartView(
                  height: null,
                  values: [for (final p in series) (p.value * 10).round()],
                  formatValue: (v) => '${formatNumber(v / 10)} kg',
                ),
              ),
            ],
          ),
      };
    }

    return DashboardCard(
      title: 'Gewicht & Training',
      icon: Icons.trending_up,
      onTap: onOpen,
      child: content,
    );
  }
}
