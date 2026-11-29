import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../habit_math.dart';
import '../model.dart';
import '../providers.dart';

/// Kennzahl-Kachel: längste aktuelle Serien und Erfüllung der letzten
/// 30 Tage.
class HabitStreaksTile extends ConsumerWidget {
  const HabitStreaksTile({super.key, required this.onOpen, this.clock, this.maxItems = 3});

  final VoidCallback onOpen;
  final DateTime Function()? clock;
  final int maxItems;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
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

    return SectionCard(
      title: 'Habit-Serien',
      icon: Icons.local_fire_department_outlined,
      action: TextButton(onPressed: onOpen, child: const Text('Habits')),
      child: stats.isEmpty
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Noch keine Habits.'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Erfüllt in den letzten 30 Tagen: ${(average * 100).round()} %', style: theme.textTheme.bodySmall),
                const SizedBox(height: 4),
                for (final s in stats.take(maxItems))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        CircleAvatar(radius: 6, backgroundColor: tagColor(s.habit.colorIndex)),
                        const SizedBox(width: 8),
                        Expanded(child: Text(s.habit.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
                        Text(s.streak == 1 ? '1 Tag' : '${s.streak} Tage', style: theme.textTheme.titleSmall),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}
