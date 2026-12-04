import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../providers.dart';
import '../task_item.dart';
import '../task_math.dart';

/// Dashboard-Kachel: Aufgaben. Klein: Ring „erledigt heute / fällig heute“.
/// Breit/Groß: offene Aufgaben zum direkten Abhaken.
class TasksDashboardTile extends ConsumerWidget {
  const TasksDashboardTile({super.key, required this.onOpenAll, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpenAll;
  final TileSize size;
  final DateTime Function()? clock;

  static String _dueText(String due, DateTime today) {
    final date = parseIsoDate(due);
    final days = DateTime(date.year, date.month, date.day).difference(today).inHours / 24;
    if (days.round() == 0) return 'heute';
    if (days.round() == 1) return 'morgen';
    if (days < 0) return 'überfällig';
    return '${date.day}.${date.month}.';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final open = openTasksByDue(tasks);
    final progress = todayProgress(tasks, today);

    Widget body;
    if (size == TileSize.small) {
      body = progress.total > 0
          ? Center(
              child: RingGauge(
                ratio: progress.done / progress.total,
                center: '${progress.done}/${progress.total}',
                caption: 'heute',
                semanticLabel: '${progress.done} von ${progress.total} Aufgaben heute erledigt',
              ),
            )
          : open.isEmpty
              ? const TileMessage('Alles erledigt.')
              : KpiValue(value: '${open.length}', label: open.length == 1 ? 'offene Aufgabe' : 'offene Aufgaben');
    } else if (open.isEmpty) {
      body = const TileMessage('Alles erledigt.');
    } else {
      body = TileList(children: [
        for (final task in open)
          CheckRow(
            label: task.title,
            value: false,
            trailing: task.dueDate == null ? null : _dueText(task.dueDate!, today),
            onChanged: (_) => ref.read(taskRepositoryProvider).setDone(task.id, true),
          ),
      ]);
    }

    return DashboardCard(
      title: 'Aufgaben',
      icon: Icons.check_box_outlined,
      onTap: onOpenAll,
      trailing: size == TileSize.small || open.isEmpty ? null : Text('${open.length} offen'),
      child: body,
    );
  }
}
