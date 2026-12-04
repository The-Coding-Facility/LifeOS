import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../providers.dart';
import '../schedule.dart';
import 'alarm_editor_page.dart';

/// ID dieses Geräts aus der Geräteauswahl, leer wenn unbekannt.
String thisDeviceId(List<AlarmDeviceChoice> choices) =>
    choices.where((choice) => choice.isThisDevice).firstOrNull?.id ?? '';

/// Liste aller Wecker mit Schalter und „klingelt in …“.
class AlarmsPage extends ConsumerWidget {
  const AlarmsPage({super.key, this.clock, this.actions = const []});

  final DateTime Function()? clock;

  /// Zusätzliche Knöpfe oben, z. B. „Display aus“ von der App.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = (clock ?? DateTime.now)();
    final alarms = ref.watch(alarmsProvider).value ?? const <AlarmItem>[];
    final deviceId = thisDeviceId(ref.watch(alarmDeviceChoicesProvider).value ?? const <AlarmDeviceChoice>[]);
    final next = nextRing(alarms, deviceId, now);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Wecker'),
        actions: [
          ...actions,
          IconButton(
            tooltip: 'Eigene Töne',
            icon: const Icon(Icons.library_music_outlined),
            onPressed: () => showCustomTones(context),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => openAlarmEditor(context),
        icon: const Icon(Icons.add_alarm),
        label: const Text('Neuer Wecker'),
      ),
      body: alarms.isEmpty
          ? const EmptyState(icon: Icons.alarm, message: 'Noch keine Wecker.')
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                Text(
                  next == null
                      ? 'Auf diesem Gerät klingelt in den nächsten Tagen kein Wecker.'
                      : 'Nächster Wecker ${formatUntil(next.at.difference(now))}',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: 8),
                for (final alarm in alarms) _AlarmCard(alarm: alarm, deviceId: deviceId, now: now),
              ],
            ),
    );
  }
}

class _AlarmCard extends ConsumerWidget {
  const _AlarmCard({required this.alarm, required this.deviceId, required this.now});

  final AlarmItem alarm;
  final String deviceId;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final mode = alarm.modeFor(deviceId);
    final next = occurrences(alarm, from: now, until: now.add(const Duration(days: 8)));
    final status = !alarm.enabled
        ? 'aus'
        : alarm.isPast(now)
            ? 'vorbei'
            : mode == TargetMode.off
            ? 'klingelt hier nicht'
            : next.isEmpty
                ? ''
                : '${mode == TargetMode.notify ? 'meldet' : 'klingelt'} ${formatUntil(next.first.difference(now))}';
    final muted = alarm.enabled ? null : theme.colorScheme.onSurfaceVariant;

    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => openAlarmEditor(context, alarm: alarm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(alarm.timeText, style: theme.textTheme.displaySmall?.copyWith(color: muted)),
                    Text(
                      [alarm.displayLabel, describeRepeat(alarm.weekdays), if (alarm.lightMinutes > 0) 'Licht ${alarm.lightMinutes} Min'].join(' · '),
                      style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                    ),
                    if (status.isNotEmpty) Text(status, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
              Switch(
                value: alarm.enabled,
                onChanged: (value) => ref.read(alarmRepositoryProvider).setEnabled(alarm.id, value),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Eigene Töne ansehen und löschen.
Future<void> showCustomTones(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => Consumer(
        builder: (context, ref, _) {
          final tones = ref.watch(customTonesProvider).value ?? const <CustomTone>[];
          final repository = ref.read(alarmRepositoryProvider);
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              Text('Eigene Töne', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 4),
              const Text('Neue Töne fügst du im Wecker unter „Ton“ hinzu. Sie kommen per Sync auf deine anderen Geräte.'),
              if (tones.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text('Noch keine eigenen Töne.')),
              for (final tone in tones)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.music_note),
                  title: Text(tone.name),
                  subtitle: Text([
                    '${(tone.size / 1024).ceil()} KB',
                    if (repository.toneFile(tone) == null) 'noch nicht auf diesem Gerät',
                  ].join(' · ')),
                  trailing: IconButton(
                    tooltip: 'Löschen',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => repository.deleteTone(tone),
                  ),
                ),
            ],
          );
        },
      ),
    );
