import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart';
import '../providers.dart';
import '../schedule.dart';

String _time(DateTime time) => '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

/// Liegt über der ganzen App (auch über der PIN-Sperre) und zeigt die
/// Klingel- oder Lichtansicht, solange ein Termin läuft. Sie zeigt nur
/// Uhrzeit und Namen des Weckers.
class RingOverlay extends ConsumerWidget {
  const RingOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ringing = ref.watch(ringingAlarmProvider).value;
    if (ringing == null || ringing.kind == AlarmKind.notify) return const SizedBox.shrink();
    final control = ref.watch(alarmControlProvider);
    return Positioned.fill(
      child: ringing.kind == AlarmKind.light
          ? LightView(alarm: ringing, onAwake: () => control?.awake(ringing))
          : RingView(
              alarm: ringing,
              onStop: () => control?.stop(ringing),
              onSnooze: () => control?.snooze(ringing),
            ),
    );
  }
}

/// Klingelt: große Uhrzeit, Name, „Schlummern“ und „Aus“.
class RingView extends StatelessWidget {
  const RingView({super.key, required this.alarm, required this.onStop, required this.onSnooze});

  final PlannedAlarm alarm;
  final VoidCallback onStop;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final background = alarm.lightMinutes > 0
        ? Color(lightColorValues[alarm.lightColor.clamp(0, lightColorValues.length - 1)])
        : theme.colorScheme.primaryContainer;
    final foreground = background.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
    return Material(
      color: background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Spacer(),
              Icon(Icons.alarm, size: 56, color: foreground),
              const SizedBox(height: 16),
              Text(_time(alarm.ringAt), style: theme.textTheme.displayLarge?.copyWith(color: foreground)),
              Text(alarm.label, style: theme.textTheme.headlineSmall?.copyWith(color: foreground)),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonal(
                  onPressed: onSnooze,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 20)),
                  child: Text('Schlummern (${alarm.snoozeMinutes} Min)'),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onStop,
                  style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 24)),
                  child: const Text('Aus', style: TextStyle(fontSize: 22)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Lichtwecken: Die Farbe wird von Schwarz bis zum Klingeln heller.
class LightView extends StatefulWidget {
  const LightView({super.key, required this.alarm, required this.onAwake, this.clock});

  final PlannedAlarm alarm;
  final VoidCallback onAwake;
  final DateTime Function()? clock;

  /// Anteil 0…1 der Lichtphase zu [now].
  static double progressAt(PlannedAlarm alarm, DateTime now) {
    final total = alarm.ringAt.difference(alarm.at).inSeconds;
    if (total <= 0) return 1;
    return (now.difference(alarm.at).inSeconds / total).clamp(0.0, 1.0).toDouble();
  }

  @override
  State<LightView> createState() => _LightViewState();
}

class _LightViewState extends State<LightView> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = (widget.clock ?? DateTime.now)();
    final progress = LightView.progressAt(widget.alarm, now);
    final target = Color(lightColorValues[widget.alarm.lightColor.clamp(0, lightColorValues.length - 1)]);
    final color = Color.lerp(Colors.black, target, 0.05 + 0.95 * progress)!;
    final text = color.computeLuminance() > 0.5 ? Colors.black54 : Colors.white54;
    return Material(
      color: color,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: [
              const Spacer(),
              Text(_time(now), style: Theme.of(context).textTheme.displayMedium?.copyWith(color: text)),
              Text('${widget.alarm.label} um ${_time(widget.alarm.ringAt)}', style: TextStyle(color: text)),
              const Spacer(),
              OutlinedButton(
                onPressed: widget.onAwake,
                style: OutlinedButton.styleFrom(foregroundColor: text, side: BorderSide(color: text)),
                child: const Text('Ich bin wach'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
