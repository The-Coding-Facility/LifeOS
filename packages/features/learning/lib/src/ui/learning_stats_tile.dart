import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../study_logic.dart';

/// Kennzahl-Kachel: Lerneinheiten und Trefferquote der letzten 30 Tage.
/// Klein: Minuten. Breit: vier Zahlen. Groß: dazu Minuten je Woche.
class LearningStatsTile extends ConsumerWidget {
  const LearningStatsTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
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
    final rate = total == 0 ? '–' : '${(correct * 100 / total).round()} %';

    final figures = Row(
      children: [
        _Figure(value: '${recent.length}', label: 'Einheiten'),
        _Figure(value: rate, label: 'richtig'),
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
    );

    Widget body;
    if (recent.isEmpty && size != TileSize.large) {
      body = const TileMessage('In den letzten 30 Tagen nicht gelernt.');
    } else {
      body = switch (size) {
        TileSize.small => KpiValue(value: '$minutes min', label: 'in 30 Tagen', detail: '$rate richtig'),
        TileSize.wide => figures,
        TileSize.large => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 56, child: figures),
              const SizedBox(height: 8),
              Expanded(
                child: MiniBars(values: [for (final m in studyMinutesPerWeek(sessions, now)) m.toDouble()]),
              ),
              const SizedBox(height: 4),
              Text('Minuten je Woche, letzte 8 Wochen', style: theme.textTheme.labelSmall),
            ],
          ),
      };
    }

    return DashboardCard(
      title: 'Lernen',
      icon: Icons.school_outlined,
      onTap: onOpen,
      child: body,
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
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(value, style: theme.textTheme.titleLarge?.copyWith(color: color)),
            Text(label, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}
