import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../habit_math.dart';
import '../model.dart';
import '../providers.dart';

/// Dashboard-Kachel: heutige Habits. Klein: Ring „3/5“. Breit/Groß: Ring
/// und Liste zum direkten Abhaken.
class HabitsTile extends ConsumerWidget {
  const HabitsTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final habits = ref.watch(habitsProvider).value ?? const <Habit>[];
    final done = doneDaysByHabit(ref.watch(habitChecksProvider).value ?? const <HabitCheck>[]);
    final due = [for (final habit in habits) if (!habit.archived && habit.isDueOn(today)) habit];
    bool isDone(Habit habit) => done[habit.id]?.contains(isoDate(today)) ?? false;
    final finished = due.where(isDone).length;

    Widget body;
    if (due.isEmpty) {
      body = TileMessage(habits.isEmpty ? 'Noch keine Habits.' : 'Heute ist kein Habit dran.');
    } else {
      final ring = RingGauge(
        ratio: finished / due.length,
        center: '$finished/${due.length}',
        caption: 'heute',
        semanticLabel: '$finished von ${due.length} Habits erledigt',
      );
      body = size == TileSize.small
          ? Center(child: ring)
          : Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(flex: 2, child: ring),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: TileList(children: [
                    for (final habit in due)
                      CheckRow(
                        label: habit.name,
                        color: tagColor(habit.colorIndex),
                        value: isDone(habit),
                        onChanged: (value) => ref.read(habitRepositoryProvider).setDone(habit.id, today, value),
                      ),
                  ]),
                ),
              ],
            );
    }

    return DashboardCard(
      title: 'Habits heute',
      icon: Icons.repeat,
      onTap: onOpen,
      child: body,
    );
  }
}
