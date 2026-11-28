import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';

/// Was die Plattform können muss: Termine planen, stoppen und melden, was
/// gerade klingelt.
abstract interface class AlarmPlatform {
  /// Plant genau [plan]. Frühere Termine von LifeOS, die nicht mehr darin
  /// stehen, werden zurückgenommen (außer sie klingeln gerade).
  Future<void> replaceAll(List<PlannedAlarm> plan);

  /// Beendet einen klingelnden oder geplanten Termin.
  Future<void> stop(PlannedAlarm alarm);

  /// Termine, die gerade klingeln oder leuchten.
  Stream<List<PlannedAlarm>> get ringing;

  Future<void> requestPermission();

  Future<void> dispose();
}

/// Plant nach jeder Änderung an Weckern (auch per Sync) die Termine dieses
/// Geräts neu, stündlich und nach jedem Abgleich ebenfalls (damit das
/// 8-Tage-Fenster wandert und nachgeladene Töne greifen). Steuert Aus,
/// Schlummern und „Ich bin wach“.
class AlarmScheduler implements AlarmControl {
  AlarmScheduler({
    required this.repository,
    required this.deviceId,
    required this.platform,
    Stream<Object?>? refresh,
    this.onTones,
    this.supportsLight = true,
    DateTime Function()? clock,
  })  : _refresh = refresh,
        _clock = clock ?? DateTime.now;

  final AlarmRepository repository;
  final String deviceId;
  final AlarmPlatform platform;
  final bool supportsLight;

  /// Bekommt die eigenen Töne vor jedem Planen (für die Pfadauflösung).
  final void Function(List<CustomTone> tones)? onTones;
  final Stream<Object?>? _refresh;
  final DateTime Function() _clock;

  final _subscriptions = <StreamSubscription<Object?>>[];
  final _ringingController = StreamController<PlannedAlarm?>.broadcast();
  Timer? _hourly;
  List<AlarmItem> _alarms = const [];
  List<CustomTone> _tones = const [];
  final _snoozes = <PlannedAlarm>[];
  final _skipped = <int>{};
  PlannedAlarm? _current;
  String? _lastPlan;
  var _askedPermission = false;
  Future<void> _pending = Future<void>.value();

  /// Was gerade klingelt oder leuchtet, beginnend mit dem aktuellen Stand.
  Stream<PlannedAlarm?> get ringing async* {
    yield _current;
    yield* _ringingController.stream;
  }

  void start() {
    _subscriptions
      ..add(repository.watchAlarms().listen((alarms) {
        _alarms = alarms;
        schedule();
      }))
      ..add(repository.watchTones().listen((tones) {
        _tones = tones;
        onTones?.call(tones);
        schedule();
      }))
      ..add(platform.ringing.listen(_onRinging));
    final refresh = _refresh;
    if (refresh != null) _subscriptions.add(refresh.listen((_) => schedule()));
    _hourly = Timer.periodic(const Duration(hours: 1), (_) => schedule());
  }

  /// Nacheinander planen, nie zwei Durchläufe gleichzeitig.
  void schedule() {
    _pending = _pending.then((_) => _plan()).catchError((Object error, StackTrace stack) {
      debugPrint('Wecker konnten nicht geplant werden: $error\n$stack');
    });
  }

  Future<void> _plan() async {
    final now = _clock();
    _snoozes.removeWhere((alarm) => !alarm.at.isAfter(now));
    final plan = [
      for (final alarm in planAlarms(alarms: _alarms, deviceId: deviceId, now: now, supportsLight: supportsLight))
        if (!_skipped.contains(alarm.intId)) alarm,
      ..._snoozes,
    ]..sort((a, b) => a.at.compareTo(b.at));
    // Liegt ein eigener Ton erst später vor, ändert sich der Fingerabdruck
    // und der Termin wird mit dem richtigen Ton neu gesetzt.
    final ready = [
      for (final tone in _tones)
        if (repository.toneFile(tone) != null) tone.hash,
    ];
    final fingerprint = '${ready.join(',')}#${plan.map((p) => p.fingerprint).join(';')}';
    if (fingerprint == _lastPlan) return;
    if (plan.isNotEmpty && !_askedPermission) {
      _askedPermission = true;
      await platform.requestPermission();
    }
    await platform.replaceAll(plan);
    _lastPlan = fingerprint;
  }

  void _onRinging(List<PlannedAlarm> active) {
    // Klingeln geht vor Licht, das Neueste zuerst.
    final ordered = [...active]..sort((a, b) {
        final byKind = (a.kind == AlarmKind.ring ? 0 : 1).compareTo(b.kind == AlarmKind.ring ? 0 : 1);
        return byKind != 0 ? byKind : b.at.compareTo(a.at);
      });
    final next = ordered.where((alarm) => alarm.kind != AlarmKind.notify).firstOrNull;
    if (next?.intId == _current?.intId) return;
    _current = next;
    _ringingController.add(next);
  }

  /// Termine desselben Weckers und derselben Klingelzeit (Licht und Klingeln).
  List<PlannedAlarm> _sameOccurrence(PlannedAlarm alarm) {
    final light = alarmIntId('${alarm.alarmId}|light|${alarm.ringAt.toIso8601String()}');
    final ring = alarmIntId('${alarm.alarmId}|ring|${alarm.ringAt.toIso8601String()}');
    PlannedAlarm copy(AlarmKind kind, int id) => PlannedAlarm(
          intId: id,
          alarmId: alarm.alarmId,
          kind: kind,
          at: alarm.at,
          ringAt: alarm.ringAt,
          label: alarm.label,
          tone: alarm.tone,
        );
    return [alarm, if (alarm.intId != light) copy(AlarmKind.light, light), if (alarm.intId != ring) copy(AlarmKind.ring, ring)];
  }

  @override
  Future<void> stop(PlannedAlarm alarm) async {
    for (final related in _sameOccurrence(alarm)) {
      await platform.stop(related);
    }
    _snoozes.removeWhere((snooze) => snooze.alarmId == alarm.alarmId);
    _skipped.add(alarm.intId);
    schedule();
  }

  @override
  Future<void> snooze(PlannedAlarm alarm) async {
    for (final related in _sameOccurrence(alarm)) {
      await platform.stop(related);
    }
    _skipped.add(alarm.intId);
    _snoozes.add(alarm.snoozed(_clock()));
    schedule();
  }

  @override
  Future<void> awake(PlannedAlarm alarm) async {
    for (final related in _sameOccurrence(alarm)) {
      _skipped.add(related.intId);
      await platform.stop(related);
    }
    schedule();
  }

  Future<void> dispose() async {
    _hourly?.cancel();
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _ringingController.close();
    await platform.dispose();
  }
}
