import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../habit_math.dart';
import '../model.dart';
import '../providers.dart';

/// Kennzahl-Kachel: längste aktuelle Serien und Erfüllung der letzten
/// 30 Tage. Klein: nur die längste Serie.
class HabitStreaksTile extends ConsumerWidget {
  const HabitStreaksTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  static String _days(int n) => n == 1 ? '1 Tag' : '$n Tage';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final habits = [
      for (final habit in ref.watch(habitsProvider).value ?? const <Habit>[])
        if (!habit.archived) habit,
    ];
    final done = doneDaysByHabit(ref.watch(habitChecksProvider).value ?? const <HabitCheck>[]);
    final stats = [
      for (final habit in habits)
        (
          habit: habit,
          streak: habitStreak(habit, done[habit.id] ?? const {}, today),
          rate: completionRate(habit, done[habit.id] ?? const {}, today),
        ),
    ]..sort((a, b) => b.streak.compareTo(a.streak));
    final average = stats.isEmpty ? 0.0 : stats.fold<double>(0, (sum, s) => sum + s.rate) / stats.length;
    final averageText = 'Ø ${(average * 100).round()} % in 30 Tagen';

    Widget body;
    if (stats.isEmpty) {
      body = const TileMessage('Noch keine Habits.');
    } else if (size == TileSize.small) {
      body = KpiValue(value: _days(stats.first.streak), label: stats.first.habit.name, detail: averageText);
    } else {
      body = TileList(children: [
        for (final s in stats)
          TileRow(
            leading: CircleAvatar(radius: 5, backgroundColor: tagColor(s.habit.colorIndex)),
            text: s.habit.name,
            trailing: _days(s.streak),
          ),
      ]);
    }

    return DashboardCard(
      title: 'Habit-Serien',
      icon: Icons.local_fire_department_outlined,
      onTap: onOpen,
      trailing: stats.isEmpty || size == TileSize.small ? null : Text(averageText),
      child: body,
    );
  }
}
