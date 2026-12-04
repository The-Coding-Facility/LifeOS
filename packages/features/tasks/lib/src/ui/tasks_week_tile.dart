import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../providers.dart';
import '../task_item.dart';
import '../task_math.dart';

/// Diagramm-Kachel: erledigte Aufgaben je Tag (Breit 7, Groß 14 Tage).
class TasksWeekTile extends ConsumerWidget {
  const TasksWeekTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final days = size == TileSize.large ? 14 : 7;
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final counts = tasksDonePerDay(tasks, today, days: days);
    final total = counts.fold<int>(0, (sum, n) => sum + n);
    final labels = [
      for (var i = days - 1; i >= 0; i--) germanWeekdaysShort[DateTime(today.year, today.month, today.day - i).weekday - 1],
    ];

    return DashboardCard(
      title: 'Erledigte Aufgaben',
      icon: Icons.task_alt,
      onTap: onOpen,
      trailing: Text('$total in $days Tagen'),
      child: total == 0
          ? TileMessage('In den letzten $days Tagen nichts abgehakt.')
          : MiniBars(values: [for (final n in counts) n.toDouble()], labels: labels),
    );
  }
}
