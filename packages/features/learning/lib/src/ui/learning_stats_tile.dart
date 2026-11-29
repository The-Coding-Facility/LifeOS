import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../study_logic.dart';

/// Kennzahl-Kachel: Lerneinheiten und Trefferquote der letzten 30 Tage.
class LearningStatsTile extends ConsumerWidget {
  const LearningStatsTile({super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = (clock ?? DateTime.now)();
    final sessions = ref.watch(studySessionsProvider).value ?? const <StudySession>[];
    final cutoff = now.subtract(const Duration(days: 30));
    final recent = [for (final s in sessions) if (s.startedAt.isAfter(cutoff)) s];
    final total = recent.fold<int>(0, (sum, s) => sum + s.total);
    final correct = recent.fold<int>(0, (sum, s) => sum + s.correct);
    final trend = studyTrend(sessions);
    final minutes = recent.fold<int>(0, (sum, s) => sum + s.duration.inMinutes);

    return SectionCard(
      title: 'Lernen',
      icon: Icons.school_outlined,
      action: TextButton(onPressed: onOpen, child: const Text('Öffnen')),
      child: recent.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('In den letzten 30 Tagen nicht gelernt.'),
            )
          : Row(
              children: [
                _Figure(value: '${recent.length}', label: 'Einheiten'),
                _Figure(value: total == 0 ? '–' : '${(correct * 100 / total).round()} %', label: 'richtig'),
                _Figure(value: '$minutes', label: 'Minuten'),
                _Figure(
                  value: trend == null ? '–' : '${trend > 0 ? '+' : ''}$trend',
                  label: 'Trend',
                  color: trend == null || trend == 0
                      ? null
                      : trend > 0
                          ? theme.colorScheme.primary
                          : theme.colorScheme.error,
                ),
              ],
            ),
    );
  }
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.color});

  final String value;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: Column(
        children: [
          Text(value, style: theme.textTheme.titleLarge?.copyWith(color: color)),
          Text(label, style: theme.textTheme.bodySmall),
        ],
      ),
    );
  }
}
