import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'alarm_platforms.dart';

/// Probehören im Editor über `audioplayers`. Den Android-Systemton kann
/// LifeOS nicht vorspielen; Windows spielt dafür die Glocke.
class AudioTonePreview implements TonePreview {
  AudioTonePreview(this._tones);

  final ToneResolver _tones;
  AudioPlayer? _player;
  Timer? _limit;

  @override
  Future<bool> play(ToneRef tone, {double volume = 0.8}) async {
    await stop();
    var path = _tones.pathOf(tone);
    if (path == null) {
      if (!Platform.isWindows) return false;
      path = fallbackTonePath;
    }
    final player = AudioPlayer();
    _player = player;
    try {
      await player.setReleaseMode(ReleaseMode.stop);
      await player.play(
        path.startsWith('assets/') ? AssetSource(path.substring('assets/'.length)) : DeviceFileSource(path),
        volume: volume.clamp(0.05, 1.0).toDouble(),
      );
      _limit = Timer(const Duration(seconds: 12), stop);
      return true;
    } on Object catch (error) {
      debugPrint('Probehören fehlgeschlagen: $error');
      return false;
    }
  }

  @override
  Future<void> stop() async {
    _limit?.cancel();
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.stop();
      await player.dispose();
    } on Object {
      // Schon beendet.
    }
  }
}

/// Dateiauswahl für eigene Töne (Windows und Android, ohne Speicherrecht).
Future<PickedTone?> pickToneFile() async {
  const group = XTypeGroup(
    label: 'Töne',
    extensions: toneExtensions,
    mimeTypes: ['audio/mpeg', 'audio/wav', 'audio/x-wav', 'audio/ogg', 'audio/mp4', 'audio/x-m4a', 'audio/*'],
    uniformTypeIdentifiers: ['public.audio'],
  );
  final file = await openFile(acceptedTypeGroups: const [group]);
  if (file == null) return null;
  if (await file.length() > BlobStore.maxBytes) {
    throw ArgumentError('Die Datei ist größer als ${BlobStore.maxBytes ~/ (1024 * 1024)} MB.');
  }
  final name = file.name;
  final dot = name.lastIndexOf('.');
  final extension = dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  return PickedTone(name: name, extension: extension, bytes: await file.readAsBytes());
}

/// Bildschirm an und Helligkeit, solange ein Wecker klingelt oder leuchtet.
class RingEffects {
  RingEffects(Stream<PlannedAlarm?> ringing) {
    _subscription = ringing.listen(_apply);
  }

  late final StreamSubscription<PlannedAlarm?> _subscription;
  Timer? _ramp;
  var _active = false;

  Future<void> _apply(PlannedAlarm? alarm) async {
    _ramp?.cancel();
    try {
      if (alarm == null || alarm.kind == AlarmKind.notify) {
        if (!_active) return;
        _active = false;
        await WakelockPlus.disable();
        await ScreenBrightness.instance.resetApplicationScreenBrightness();
        return;
      }
      _active = true;
      await WakelockPlus.enable();
      if (alarm.kind == AlarmKind.light) {
        void step() {
          final level = 0.05 + 0.95 * LightView.progressAt(alarm, DateTime.now());
          unawaited(ScreenBrightness.instance.setApplicationScreenBrightness(level).catchError((Object _) {}));
        }

        step();
        _ramp = Timer.periodic(const Duration(seconds: 10), (_) => step());
      } else {
        await ScreenBrightness.instance.setApplicationScreenBrightness(1);
      }
    } on Object catch (error) {
      debugPrint('Bildschirm für den Wecker nicht steuerbar: $error');
    }
  }

  Future<void> dispose() async {
    _ramp?.cancel();
    await _subscription.cancel();
  }
}
