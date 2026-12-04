import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../habit_math.dart';
import '../model.dart';
import '../providers.dart';

/// Diagramm-Kachel: Kästchen-Kalender der letzten Wochen; je dunkler, desto
/// mehr der fälligen Habits waren erledigt.
class HabitHeatmapTile extends ConsumerWidget {
  const HabitHeatmapTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final checks = ref.watch(habitChecksProvider).value ?? const <HabitCheck>[];
    // Ein Jahr; der Kalender zeigt davon die neuesten Wochen, die passen.
    final days = habitDayRatios(habits, checks, (clock ?? DateTime.now)(), weeks: 53);
    final counted = [for (final day in days.reversed.take(30)) if (day != null) day];
    final average = counted.isEmpty ? null : counted.reduce((a, b) => a + b) / counted.length;

    return DashboardCard(
      title: 'Habit-Kalender',
      icon: Icons.grid_view,
      onTap: onOpen,
      trailing: average == null ? null : Text('Ø ${(average * 100).round()} %'),
      child: habits.isEmpty ? const TileMessage('Noch keine Habits.') : HeatmapGrid(days: days),
    );
  }
}
