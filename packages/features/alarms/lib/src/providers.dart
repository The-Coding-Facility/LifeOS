import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'alarm_repository.dart';
import 'model.dart';
import 'schedule.dart';

/// Wird in `main()` mit der echten Instanz überschrieben.
final alarmRepositoryProvider = Provider<AlarmRepository>(
  (ref) => throw UnimplementedError('alarmRepositoryProvider muss in main() überschrieben werden.'),
);

final alarmsProvider = StreamProvider<List<AlarmItem>>((ref) => ref.watch(alarmRepositoryProvider).watchAlarms());

final customTonesProvider =
    StreamProvider<List<CustomTone>>((ref) => ref.watch(alarmRepositoryProvider).watchTones());

// ------------------------------------------------- Ports (setzt die App)

/// Ein Gerät für die Auswahl „klingeln / nur Meldung / aus“.
class AlarmDeviceChoice {
  const AlarmDeviceChoice({required this.id, required this.name, this.isThisDevice = false});

  final String id;
  final String name;
  final bool isThisDevice;
}

final alarmDeviceChoicesProvider =
    StreamProvider<List<AlarmDeviceChoice>>((ref) => Stream.value(const <AlarmDeviceChoice>[]));

/// Probehören im Editor.
abstract interface class TonePreview {
  /// Spielt [tone] einmal. `false`, wenn er sich hier nicht vorspielen lässt.
  Future<bool> play(ToneRef tone, {double volume});

  Future<void> stop();
}

final tonePreviewProvider = Provider<TonePreview?>((ref) => null);

/// Eine vom Nutzer gewählte Tondatei.
class PickedTone {
  const PickedTone({required this.name, required this.extension, required this.bytes});

  final String name;
  final String extension;
  final Uint8List bytes;
}

typedef PickToneFile = Future<PickedTone?> Function();

final pickToneFileProvider = Provider<PickToneFile?>((ref) => null);

/// Der Termin, der gerade klingelt oder leuchtet, sonst `null`.
final ringingAlarmProvider = StreamProvider<PlannedAlarm?>((ref) => Stream.value(null));

/// Aus, Schlummern und „Ich bin wach“ für den klingelnden Termin.
abstract interface class AlarmControl {
  Future<void> stop(PlannedAlarm alarm);

  Future<void> snooze(PlannedAlarm alarm);

  /// Beendet das Lichtwecken und das Klingeln dieses Termins.
  Future<void> awake(PlannedAlarm alarm);
}

final alarmControlProvider = Provider<AlarmControl?>((ref) => null);
