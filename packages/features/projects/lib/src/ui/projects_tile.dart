import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';

import '../model.dart';
import '../providers.dart';

/// Dashboard-Kachel: aktive Projekte mit Fortschritt.
class ProjectsTile extends ConsumerWidget {
  const ProjectsTile({
    super.key,
    required this.onOpenAll,
    required this.onOpenProject,
    this.size = TileSize.wide,
    this.clock,
  });

  final VoidCallback onOpenAll;
  final ValueChanged<String> onOpenProject;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = dateOnly((clock ?? DateTime.now)());
    final active = [for (final p in ref.watch(projectsProvider).value ?? const <Project>[]) if (p.isActive) p];
    return DashboardCard(
      title: 'Projekte',
      icon: Icons.work_outline,
      onTap: onOpenAll,
      trailing: active.length > 1 ? Text('${active.length} aktiv') : null,
      child: active.isEmpty
          ? const TileMessage('Keine aktiven Projekte.')
          : TileList(children: [
              for (final project in active)
                _ProjectRow(project: project, today: today, onTap: () => onOpenProject(project.id)),
            ]),
    );
  }
}

class _ProjectRow extends ConsumerWidget {
  const _ProjectRow({required this.project, required this.today, required this.onTap});

  final Project project;
  final DateTime today;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final subtasks = ref.watch(projectTasksProvider(project.id)).value ?? const <TaskItem>[];
    final percent = (progressOf(subtasks) * 100).round();
    final deadline = project.deadline;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(project.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                ),
                const SizedBox(width: 8),
                Text('$percent %'),
              ],
            ),
            const SizedBox(height: 4),
            BudgetBar(
              value: subtasks.where((task) => task.done).length,
              limit: subtasks.isEmpty ? 1 : subtasks.length,
              color: tagColor(project.colorIndex),
            ),
            if (deadline != null) ...[
              const SizedBox(height: 2),
              Text(
                deadlineText(deadline, today)!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
