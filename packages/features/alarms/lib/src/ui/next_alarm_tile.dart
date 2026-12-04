import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../schedule.dart';
import 'alarms_page.dart';

/// Dashboard-Kachel: nächster Wecker auf diesem Gerät.
class NextAlarmTile extends ConsumerWidget {
  const NextAlarmTile({super.key, required this.onOpen, this.size = TileSize.small, this.clock});

  final VoidCallback onOpen;
  final TileSize size;
  final DateTime Function()? clock;

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = (clock ?? DateTime.now)();
    final alarms = ref.watch(alarmsProvider).value ?? const <AlarmItem>[];
    final deviceId = thisDeviceId(ref.watch(alarmDeviceChoicesProvider).value ?? const <AlarmDeviceChoice>[]);
    final next = nextRing(alarms, deviceId, now);

    return DashboardCard(
      title: 'Nächster Wecker',
      icon: Icons.alarm,
      onTap: onOpen,
      child: next == null
          ? const TileMessage('Kein Wecker aktiv.')
          : KpiValue(
              value: next.alarm.timeText,
              label: '${_days[next.at.weekday - 1]} · ${next.alarm.displayLabel}',
              detail: formatUntil(next.at.difference(now)),
            ),
    );
  }
}
