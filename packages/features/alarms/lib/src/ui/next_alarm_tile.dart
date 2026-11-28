import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../schedule.dart';
import 'alarms_page.dart';

/// Dashboard-Kachel: nächster Wecker auf diesem Gerät.
class NextAlarmTile extends ConsumerWidget {
  const NextAlarmTile({super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;
  final DateTime Function()? clock;

  static const _days = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = (clock ?? DateTime.now)();
    final alarms = ref.watch(alarmsProvider).value ?? const <AlarmItem>[];
    final deviceId = thisDeviceId(ref.watch(alarmDeviceChoicesProvider).value ?? const <AlarmDeviceChoice>[]);
    final next = nextRing(alarms, deviceId, now);
    final theme = Theme.of(context);

    return SectionCard(
      title: 'Nächster Wecker',
      icon: Icons.alarm,
      action: TextButton(onPressed: onOpen, child: const Text('Alle')),
      child: next == null
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Kein Wecker aktiv.'))
          : Row(
              children: [
                Text(next.alarm.timeText, style: theme.textTheme.headlineMedium),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${_days[next.at.weekday - 1]} · ${next.alarm.displayLabel}',
                          maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text(formatUntil(next.at.difference(now)), style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
