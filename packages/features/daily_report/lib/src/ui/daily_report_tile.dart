import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../providers.dart';
import '../report_math.dart';

/// Dashboard-Kachel: Ist der heutige Bericht erledigt? Mit Serie.
class DailyReportTile extends ConsumerWidget {
  const DailyReportTile({super.key, required this.onOpen, this.size = TileSize.small, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = dateOnly((clock ?? DateTime.now)());
    final reports = ref.watch(dailyReportsProvider).value ?? const [];
    final done = reports.any((report) => isoDate(report.date) == isoDate(today));
    final streak = reportStreak(reports.map((report) => report.date), today);

    return DashboardCard(
      title: 'Daily Report',
      icon: Icons.edit_note,
      onTap: onOpen,
      child: Row(
        children: [
          Icon(
            done ? Icons.check_circle : Icons.radio_button_unchecked,
            color: done ? const Color(0xFF2E9E6B) : theme.colorScheme.outline,
            size: 36,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: KpiValue(
              value: done ? 'Erledigt' : 'Offen',
              label: done ? 'Heute ausgefüllt' : 'Heute noch ausfüllen',
              detail: streak == 0 ? null : (streak == 1 ? 'Serie: 1 Tag' : 'Serie: $streak Tage'),
            ),
          ),
        ],
      ),
    );
  }
}
