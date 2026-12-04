import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// Was „Display aus“ am Gerät verstellt.
abstract interface class ScreenControl {
  /// Dunkel, aber an: Helligkeit aufs Minimum, nicht einschlafen,
  /// System-Leisten weg.
  Future<void> darken();

  /// Zurück zum Normalzustand. Übernimmt ein Wecker ([alarmTakesOver]),
  /// bleiben Helligkeit und Wachhalten ihm überlassen.
  Future<void> restore({required bool alarmTakesOver});
}

/// Nichts verstellen (PC, Tests): nur das schwarze Bild.
class NoScreenControl implements ScreenControl {
  const NoScreenControl();

  @override
  Future<void> darken() async {}

  @override
  Future<void> restore({required bool alarmTakesOver}) async {}
}

/// Handy und Tablet: Helligkeit, Wakelock und System-Leisten.
class DeviceScreenControl implements ScreenControl {
  const DeviceScreenControl();

  @override
  Future<void> darken() async {
    await _guard(WakelockPlus.enable);
    await _guard(() => ScreenBrightness.instance.setApplicationScreenBrightness(0));
    await _guard(() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  }

  @override
  Future<void> restore({required bool alarmTakesOver}) async {
    await _guard(() => SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values));
    if (alarmTakesOver) return;
    await _guard(ScreenBrightness.instance.resetApplicationScreenBrightness);
    await _guard(WakelockPlus.disable);
  }

  static Future<void> _guard(Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (error) {
      debugPrint('Display aus: Bildschirm nicht steuerbar: $error');
    }
  }
}

/// „Display aus“: schwarz bis zum Antippen oder bis ein Wecker leuchtet
/// oder klingelt. Erinnerungen wecken das Display nicht.
class ScreenOffController extends ChangeNotifier {
  ScreenOffController({required ScreenControl control, Stream<PlannedAlarm?>? ringing}) : _control = control {
    _subscription = ringing?.listen(_onRinging);
  }

  final ScreenControl _control;
  StreamSubscription<PlannedAlarm?>? _subscription;
  bool _active = false;
  bool _alarmActive = false;

  bool get active => _active;

  /// Während ein Wecker leuchtet oder klingelt, bleibt das Display an.
  Future<void> turnOff() async {
    if (_active || _alarmActive) return;
    _active = true;
    notifyListeners();
    await _control.darken();
  }

  /// Antippen, Taste oder Rückkehr der App in den Vordergrund.
  Future<void> wake() => _end(alarmTakesOver: false);

  void _onRinging(PlannedAlarm? alarm) {
    _alarmActive = alarm != null && alarm.kind != AlarmKind.notify;
    if (_alarmActive) unawaited(_end(alarmTakesOver: true));
  }

  Future<void> _end({required bool alarmTakesOver}) async {
    if (!_active) return;
    _active = false;
    notifyListeners();
    await _control.restore(alarmTakesOver: alarmTakesOver);
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }
}

/// Wird in `main()` mit der echten Instanz überschrieben.
final screenOffProvider = Provider<ScreenOffController>((ref) {
  final controller = ScreenOffController(control: const NoScreenControl());
  ref.onDispose(controller.dispose);
  return controller;
});

/// Schwarzes Bild über der App (unter dem Wecker). Antippen beendet es.
class ScreenOffOverlay extends ConsumerWidget {
  const ScreenOffOverlay({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.watch(screenOffProvider);
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => controller.active
          ? SizedBox.expand(
              child: Semantics(
                container: true,
                button: true,
                label: 'Display aus. Antippen zum Einschalten.',
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: controller.wake,
                  child: const ColoredBox(color: Colors.black),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}

/// Knopf „Display aus“ für die Übersicht und die Wecker-Seite.
class ScreenOffButton extends ConsumerWidget {
  const ScreenOffButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => IconButton(
        tooltip: 'Display aus',
        icon: const Icon(Icons.bedtime_outlined),
        onPressed: () => ref.read(screenOffProvider).turnOff(),
      );
}
