import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model/event.dart';
import '../occurrences.dart';
import '../providers.dart';

/// Dashboard-Kachel: Termine von heute, sonst der nächste Termin.
/// Klein: der nächste Termin als Kennzahl. Breit/Groß: Liste von heute.
class CalendarDashboardTile extends ConsumerWidget {
  const CalendarDashboardTile({super.key, required this.onOpen, this.size = TileSize.wide, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = ref.watch(eventsProvider).value ?? const <CalendarEvent>[];
    final now = (clock ?? DateTime.now)();
    final today = dateOnly(now);
    final tomorrow = DateTime(today.year, today.month, today.day + 1);
    final theme = Theme.of(context);
    final todays = expandAll(all, today, tomorrow);
    List<Occurrence> upcoming() => expandAll(all, tomorrow, DateTime(today.year, today.month, today.day + 15));
    String timeOf(Occurrence o) => o.allDay ? 'ganzt.' : formatTime(o.start);

    Widget body;
    if (todays.isEmpty) {
      final next = upcoming();
      body = next.isEmpty
          ? const TileMessage('Heute keine Termine.')
          : size == TileSize.small
              ? KpiValue(value: formatDateShort(next.first.start), label: next.first.event.title, detail: 'nächster Termin')
              : TileMessage('Heute keine Termine.\nNächster: ${formatDateShort(next.first.start)} ${next.first.event.title}');
    } else if (size == TileSize.small) {
      final coming = todays.where((o) => o.allDay || !o.end.isBefore(now)).toList();
      final shown = coming.isEmpty ? todays.last : coming.first;
      body = KpiValue(
        value: timeOf(shown),
        label: shown.event.title,
        detail: todays.length > 1 ? '${todays.length} Termine heute' : 'heute',
      );
    } else {
      body = TileList(children: [
        for (final occurrence in todays)
          TileRow(
            leading: SizedBox(
              width: 52,
              child: Text(timeOf(occurrence), style: theme.textTheme.labelLarge),
            ),
            text: occurrence.event.title,
          ),
      ]);
    }

    return DashboardCard(
      title: 'Termine heute',
      icon: Icons.calendar_month_outlined,
      onTap: onOpen,
      trailing: todays.length > 1 && size != TileSize.small ? Text('${todays.length}') : null,
      child: body,
    );
  }
}
