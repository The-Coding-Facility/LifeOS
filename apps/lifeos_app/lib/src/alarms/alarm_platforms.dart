import 'dart:async';
import 'dart:convert';

import 'package:alarm/alarm.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:timezone/timezone.dart' as tz;

import '../reminders/reminder_sinks.dart';
import 'alarm_scheduler.dart';

/// Stiller Ton für die Lichtphase.
const silentTonePath = 'assets/tones/stille.wav';

/// Ersatz, wenn die Plattform keinen Systemton abspielen kann (Windows).
const fallbackTonePath = 'assets/tones/glocke.wav';

/// Löst einen Ton in einen Pfad auf: `assets/…` für mitgelieferte Töne,
/// ein absoluter Pfad für eigene Töne, `null` für den Systemton. Fehlt ein
/// eigener Ton auf diesem Gerät, klingelt der Systemton.
class ToneResolver {
  ToneResolver(this.repository);

  final AlarmRepository repository;

  /// Aktuelle eigene Töne; setzt der [AlarmScheduler] vor jedem Planen.
  List<CustomTone> tones = const [];

  String? pathOf(ToneRef ref) {
    switch (ref) {
      case SystemTone():
        return null;
      case BuiltinToneRef(tone: final builtin):
        return builtin.assetPath;
      case FileToneRef(:final hash):
        final custom = tones.where((t) => t.hash == hash).firstOrNull;
        return custom == null ? null : repository.toneFile(custom)?.path;
    }
  }
}

String _time(DateTime time) => '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

PlannedAlarm? _parse(String? payload) {
  if (payload == null) return null;
  try {
    return PlannedAlarm.fromJson(jsonDecode(payload));
  } on FormatException {
    return null;
  }
}

const _notifyDetails = NotificationDetails(
  android: AndroidNotificationDetails(
    'lifeos_wecker_meldung',
    'Wecker (nur Meldung)',
    channelDescription: 'Wecker, die auf diesem Gerät nur eine Meldung zeigen',
    importance: Importance.high,
    priority: Priority.high,
  ),
);

// ---------------------------------------------------------------- Android

/// Android: Paket `alarm` (AlarmManager und Vordergrunddienst). Klingelt
/// auch gesperrt und bei geschlossener App; die Vollbild-Meldung öffnet
/// LifeOS über dem Sperrbildschirm.
class AndroidAlarmPlatform implements AlarmPlatform {
  AndroidAlarmPlatform._(this._notifications, this._tones);

  static Future<AndroidAlarmPlatform> create(
    FlutterLocalNotificationsPlugin? notifications,
    ToneResolver tones,
  ) async {
    await Alarm.init();
    final platform = AndroidAlarmPlatform._(notifications, tones);
    platform._subscription = Alarm.ringing.listen((set) {
      platform._latest = [
        for (final settings in set.alarms)
          if (_parse(settings.payload) case final planned?) planned,
      ];
      platform._ringing.add(platform._latest);
    });
    return platform;
  }

  final FlutterLocalNotificationsPlugin? _notifications;
  final ToneResolver _tones;
  final _ringing = StreamController<List<PlannedAlarm>>.broadcast();
  StreamSubscription<Object?>? _subscription;
  var _notifyMode = AndroidScheduleMode.exactAllowWhileIdle;

  /// Hat ein Wecker die App gestartet, klingelt er schon, bevor jemand
  /// zuhört. Deshalb beginnt [ringing] mit dem letzten Stand.
  List<PlannedAlarm> _latest = const [];

  @override
  Stream<List<PlannedAlarm>> get ringing async* {
    yield _latest;
    yield* _ringing.stream;
  }

  @override
  Future<void> requestPermission() async {
    await _notifications
        ?.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
  }

  AlarmSettings _settings(PlannedAlarm planned) {
    final light = planned.kind == AlarmKind.light;
    final volume = planned.volume / 100;
    return AlarmSettings(
      id: planned.intId,
      dateTime: planned.at,
      assetAudioPath: light ? silentTonePath : _tones.pathOf(planned.tone),
      loopAudio: true,
      vibrate: !light && planned.vibrate,
      volumeSettings: light
          ? const VolumeSettings.fixed()
          : planned.fadeSeconds > 0
              ? VolumeSettings.fade(volume: volume, fadeDuration: Duration(seconds: planned.fadeSeconds))
              : VolumeSettings.fixed(volume: volume),
      notificationSettings: NotificationSettings(
        title: light ? 'Lichtwecken' : planned.label,
        body: light ? '${planned.label} um ${_time(planned.ringAt)}' : 'Wecker ${_time(planned.ringAt)}',
        stopButton: light ? null : 'Aus',
      ),
      warningNotificationOnKill: false,
      androidFullScreenIntent: true,
      allowAlarmOverlap: true,
      androidStopAlarmOnTermination: false,
      payload: jsonEncode(planned.toJson()),
    );
  }

  @override
  Future<void> replaceAll(List<PlannedAlarm> plan) async {
    final wanted = {
      for (final planned in plan)
        if (planned.kind != AlarmKind.notify) planned.intId: _settings(planned),
    };
    final ringingIds = {for (final settings in Alarm.ringing.value.alarms) settings.id};
    for (final existing in await Alarm.getAlarms()) {
      if (_parse(existing.payload) == null) continue;
      final want = wanted[existing.id];
      final same = want != null && want.payload == existing.payload && want.assetAudioPath == existing.assetAudioPath;
      if (same) {
        wanted.remove(existing.id);
      } else if (!ringingIds.contains(existing.id)) {
        await Alarm.stop(existing.id);
      }
    }
    for (final settings in wanted.values) {
      if (!settings.dateTime.isAfter(DateTime.now())) continue;
      try {
        await Alarm.set(alarmSettings: settings);
      } on Object catch (error) {
        debugPrint('Wecker ${settings.id} ließ sich nicht setzen: $error');
      }
    }
    await _replaceNotifications([for (final planned in plan) if (planned.kind == AlarmKind.notify) planned]);
  }

  Future<void> _replaceNotifications(List<PlannedAlarm> plan) async {
    final plugin = _notifications;
    if (plugin == null) return;
    for (final request in await plugin.pendingNotificationRequests()) {
      if (request.payload?.startsWith(alarmPayloadPrefix) ?? false) await plugin.cancel(id: request.id);
    }
    for (final planned in plan) {
      Future<void> schedule() => plugin.zonedSchedule(
            id: planned.intId,
            title: planned.label,
            body: 'Wecker ${_time(planned.ringAt)}',
            scheduledDate: tz.TZDateTime.from(planned.at.toUtc(), tz.UTC),
            notificationDetails: _notifyDetails,
            androidScheduleMode: _notifyMode,
            payload: '$alarmPayloadPrefix${planned.alarmId}',
          );
      try {
        await schedule();
      } on PlatformException {
        if (_notifyMode == AndroidScheduleMode.inexactAllowWhileIdle) rethrow;
        _notifyMode = AndroidScheduleMode.inexactAllowWhileIdle;
        await schedule();
      }
    }
  }

  @override
  Future<void> stop(PlannedAlarm alarm) async {
    await Alarm.stop(alarm.intId);
  }

  @override
  Future<void> dispose() async {
    await _subscription?.cancel();
    await _ringing.close();
  }
}

// ---------------------------------------------------------------- Windows

/// Windows: Die laufende App klingelt selbst (Zeitgeber, Meldung, Ton über
/// `audioplayers`). Klingelt nur, solange LifeOS läuft.
class WindowsAlarmPlatform implements AlarmPlatform {
  WindowsAlarmPlatform(this._notifications, this._tones);

  final FlutterLocalNotificationsPlugin? _notifications;
  final ToneResolver _tones;
  final _timers = <int, Timer>{};
  final _planned = <int, PlannedAlarm>{};
  final _active = <PlannedAlarm>[];
  final _ringing = StreamController<List<PlannedAlarm>>.broadcast();
  AudioPlayer? _player;
  Timer? _fade;

  @override
  Stream<List<PlannedAlarm>> get ringing async* {
    yield List.of(_active);
    yield* _ringing.stream;
  }

  @override
  Future<void> requestPermission() async {}

  @override
  Future<void> replaceAll(List<PlannedAlarm> plan) async {
    final wanted = {for (final planned in plan) planned.intId: planned};
    for (final id in [..._timers.keys]) {
      final want = wanted[id];
      if (want == null || want.fingerprint != _planned[id]?.fingerprint) {
        _timers.remove(id)?.cancel();
        _planned.remove(id);
      }
    }
    final now = DateTime.now();
    for (final planned in plan) {
      if (_timers.containsKey(planned.intId) || _active.any((a) => a.intId == planned.intId)) continue;
      final delay = planned.at.difference(now);
      if (delay.isNegative) continue;
      _planned[planned.intId] = planned;
      _timers[planned.intId] = Timer(delay, () => _fire(planned));
    }
  }

  Future<void> _fire(PlannedAlarm planned) async {
    _timers.remove(planned.intId);
    _planned.remove(planned.intId);
    final details = NotificationDetails(
      windows: WindowsNotificationDetails(
        audio: planned.kind == AlarmKind.notify ? null : WindowsNotificationAudio.silent(),
      ),
    );
    if (planned.kind != AlarmKind.light) {
      try {
        await _notifications?.show(
          id: planned.intId,
          title: planned.label,
          body: 'Wecker ${_time(planned.ringAt)}',
          notificationDetails: details,
          payload: '$alarmPayloadPrefix${planned.alarmId}',
        );
      } on Object catch (error) {
        debugPrint('Wecker-Meldung fehlgeschlagen: $error');
      }
    }
    if (planned.kind == AlarmKind.notify) return;
    _active.add(planned);
    _ringing.add(List.of(_active));
    if (planned.kind == AlarmKind.ring) await _play(planned);
  }

  Future<void> _play(PlannedAlarm planned) async {
    await _stopAudio();
    final player = AudioPlayer();
    _player = player;
    final path = _tones.pathOf(planned.tone) ?? fallbackTonePath;
    final Source source =
        path.startsWith('assets/') ? AssetSource(path.substring('assets/'.length)) : DeviceFileSource(path);
    final target = planned.volume / 100;
    final steps = planned.fadeSeconds;
    try {
      await player.setReleaseMode(ReleaseMode.loop);
      await player.play(source, volume: steps > 0 ? target * 0.1 : target);
      if (steps > 0) {
        var step = 0;
        _fade = Timer.periodic(const Duration(seconds: 1), (timer) {
          step++;
          final level = target * (0.1 + 0.9 * (step / steps).clamp(0.0, 1.0));
          player.setVolume(level);
          if (step >= steps) timer.cancel();
        });
      }
    } on Object catch (error) {
      debugPrint('Weckton konnte nicht gespielt werden: $error');
    }
  }

  Future<void> _stopAudio() async {
    _fade?.cancel();
    _fade = null;
    final player = _player;
    _player = null;
    if (player == null) return;
    try {
      await player.stop();
      await player.dispose();
    } on Object {
      // Der Player ist schon weg.
    }
  }

  @override
  Future<void> stop(PlannedAlarm alarm) async {
    _timers.remove(alarm.intId)?.cancel();
    _planned.remove(alarm.intId);
    final before = _active.length;
    _active.removeWhere((active) => active.intId == alarm.intId);
    if (!_active.any((active) => active.kind == AlarmKind.ring)) await _stopAudio();
    if (_active.length != before) _ringing.add(List.of(_active));
    try {
      await _notifications?.cancel(id: alarm.intId);
    } on Object {
      // Meldung war schon weg.
    }
  }

  @override
  Future<void> dispose() async {
    for (final timer in _timers.values) {
      timer.cancel();
    }
    _timers.clear();
    await _stopAudio();
    await _ringing.close();
  }
}
