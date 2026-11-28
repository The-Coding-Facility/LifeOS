import 'model.dart';

/// Wie ein geplanter Termin ausgelöst wird.
enum AlarmKind {
  ring('ring'),
  light('light'),
  notify('notify');

  const AlarmKind(this.key);

  final String key;

  static AlarmKind fromKey(Object? key) =>
      values.firstWhere((kind) => kind.key == key, orElse: () => AlarmKind.ring);
}

/// Ein Termin, den ein Gerät auslösen soll.
class PlannedAlarm {
  const PlannedAlarm({
    required this.intId,
    required this.alarmId,
    required this.kind,
    required this.at,
    required this.ringAt,
    required this.label,
    required this.tone,
    this.volume = 80,
    this.fadeSeconds = 30,
    this.vibrate = true,
    this.snoozeMinutes = 9,
    this.lightMinutes = 0,
    this.lightColor = 0,
    this.once = false,
  });

  /// Zahl-ID für das Betriebssystem (31 Bit, nie 0).
  final int intId;
  final String alarmId;
  final AlarmKind kind;

  /// Wann dieser Termin auslöst (beim Licht vor [ringAt]).
  final DateTime at;

  /// Wann der Wecker klingelt.
  final DateTime ringAt;
  final String label;
  final ToneRef tone;
  final int volume;
  final int fadeSeconds;
  final bool vibrate;
  final int snoozeMinutes;
  final int lightMinutes;
  final int lightColor;
  final bool once;

  String get fingerprint =>
      '$intId|${kind.key}|${at.millisecondsSinceEpoch}|$label|${tone.key}|$volume|$fadeSeconds|$vibrate|$snoozeMinutes|$lightColor';

  /// Für den Payload des Betriebssystems.
  Map<String, Object?> toJson() => {
        'lifeos': 1,
        'int_id': intId,
        'alarm_id': alarmId,
        'kind': kind.key,
        'at': at.millisecondsSinceEpoch,
        'ring_at': ringAt.millisecondsSinceEpoch,
        'label': label,
        'tone': tone.key,
        'volume': volume,
        'fade_seconds': fadeSeconds,
        'vibrate': vibrate,
        'snooze_minutes': snoozeMinutes,
        'light_minutes': lightMinutes,
        'light_color': lightColor,
        'once': once,
      };

  static PlannedAlarm? fromJson(Object? json) {
    if (json is! Map || json['lifeos'] != 1 || json['alarm_id'] is! String) return null;
    int number(String key, int fallback) => json[key] is int ? json[key] as int : fallback;
    return PlannedAlarm(
      intId: number('int_id', 1),
      alarmId: json['alarm_id'] as String,
      kind: AlarmKind.fromKey(json['kind']),
      at: DateTime.fromMillisecondsSinceEpoch(number('at', 0)),
      ringAt: DateTime.fromMillisecondsSinceEpoch(number('ring_at', 0)),
      label: json['label'] is String ? json['label'] as String : 'Wecker',
      tone: ToneRef.parse(json['tone'] is String ? json['tone'] as String : 'system'),
      volume: number('volume', 80),
      fadeSeconds: number('fade_seconds', 30),
      vibrate: json['vibrate'] != false,
      snoozeMinutes: number('snooze_minutes', 9),
      lightMinutes: number('light_minutes', 0),
      lightColor: number('light_color', 0),
      once: json['once'] == true,
    );
  }

  /// Ein Schlummer-Termin für [now] + [snoozeMinutes].
  PlannedAlarm snoozed(DateTime now) {
    final at = now.add(Duration(minutes: snoozeMinutes));
    return PlannedAlarm(
      intId: alarmIntId('$alarmId|snooze|${at.toIso8601String()}'),
      alarmId: alarmId,
      kind: AlarmKind.ring,
      at: at,
      ringAt: at,
      label: label,
      tone: tone,
      volume: volume,
      fadeSeconds: fadeSeconds,
      vibrate: vibrate,
      snoozeMinutes: snoozeMinutes,
      lightColor: lightColor,
      once: once,
    );
  }
}

/// Stabile 31-Bit-Zahl aus [text] (FNV-1a). Nie 0 oder negativ.
int alarmIntId(String text) {
  var hash = 0x811c9dc5;
  for (final unit in text.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0xffffffff;
  }
  final id = hash & 0x7fffffff;
  return id == 0 ? 1 : id;
}

/// Klingelzeiten von [alarm] nach [from] und vor [until], an der lokalen
/// Uhrzeit (auch über eine Zeitumstellung hinweg). Einmalige Wecker haben
/// höchstens einen Termin: die nächste passende Uhrzeit.
List<DateTime> occurrences(AlarmItem alarm, {required DateTime from, required DateTime until}) {
  final date = alarm.onceDate;
  if (alarm.isOnce && date != null) {
    final at = DateTime(date.year, date.month, date.day, alarm.hour, alarm.minute);
    return at.isAfter(from) && at.isBefore(until) ? [at] : const [];
  }
  final result = <DateTime>[];
  for (var offset = 0;; offset++) {
    final day = DateTime(from.year, from.month, from.day + offset);
    final candidate = DateTime(day.year, day.month, day.day, alarm.hour, alarm.minute);
    if (!candidate.isBefore(until)) break;
    if (!candidate.isAfter(from)) continue;
    if (alarm.isOnce) {
      result.add(candidate);
      break;
    }
    if (alarm.weekdays.contains(candidate.weekday)) result.add(candidate);
  }
  return result;
}

/// Tag, an dem ein einmaliger Wecker um [hour]:[minute] nach [now] klingelt.
DateTime nextOnceDate(int hour, int minute, DateTime now) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  final day = today.isAfter(now) ? now : DateTime(now.year, now.month, now.day + 1);
  return DateTime(day.year, day.month, day.day);
}

/// Alle Termine, die [deviceId] in den nächsten [horizon] auslösen soll.
/// Lichtwecken nur, wenn es noch nicht begonnen hätte.
List<PlannedAlarm> planAlarms({
  required List<AlarmItem> alarms,
  required String deviceId,
  required DateTime now,
  Duration horizon = const Duration(days: 8),
  bool supportsLight = true,
}) {
  final planned = <PlannedAlarm>[];
  for (final alarm in alarms) {
    if (!alarm.enabled) continue;
    final mode = alarm.modeFor(deviceId);
    if (mode == TargetMode.off) continue;
    for (final ringAt in occurrences(alarm, from: now, until: now.add(horizon))) {
      PlannedAlarm make(AlarmKind kind, DateTime at) => PlannedAlarm(
            intId: alarmIntId('${alarm.id}|${kind.key}|${ringAt.toIso8601String()}'),
            alarmId: alarm.id,
            kind: kind,
            at: at,
            ringAt: ringAt,
            label: alarm.displayLabel,
            tone: alarm.tone,
            volume: alarm.volume,
            fadeSeconds: alarm.fadeSeconds,
            vibrate: alarm.vibrate,
            snoozeMinutes: alarm.snoozeMinutes,
            lightMinutes: alarm.lightMinutes,
            lightColor: alarm.lightColor,
            once: alarm.isOnce,
          );
      if (mode == TargetMode.notify) {
        planned.add(make(AlarmKind.notify, ringAt));
        continue;
      }
      planned.add(make(AlarmKind.ring, ringAt));
      if (supportsLight && alarm.lightMinutes > 0) {
        final lightAt = ringAt.subtract(Duration(minutes: alarm.lightMinutes));
        if (lightAt.isAfter(now)) planned.add(make(AlarmKind.light, lightAt));
      }
    }
  }
  planned.sort((a, b) => a.at.compareTo(b.at));
  return planned;
}

/// Nächster Termin (Klingeln oder Meldung) auf [deviceId].
({AlarmItem alarm, DateTime at})? nextRing(List<AlarmItem> alarms, String deviceId, DateTime now) {
  ({AlarmItem alarm, DateTime at})? best;
  for (final alarm in alarms) {
    if (!alarm.enabled || alarm.modeFor(deviceId) == TargetMode.off) continue;
    final next = occurrences(alarm, from: now, until: now.add(const Duration(days: 8)));
    if (next.isEmpty) continue;
    if (best == null || next.first.isBefore(best.at)) best = (alarm: alarm, at: next.first);
  }
  return best;
}

const _dayShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// Kurzname eines ISO-Wochentags.
String weekdayShort(int day) => _dayShort[(day - 1) % 7];

/// „Einmalig“, „Täglich“, „Mo–Fr“, „Wochenende“ oder „Mo, Mi, Fr“.
String describeRepeat(Set<int> days) {
  final sorted = days.where((d) => d >= 1 && d <= 7).toSet().toList()..sort();
  if (sorted.isEmpty) return 'Einmalig';
  if (sorted.length == 7) return 'Täglich';
  if (sorted.length == 5 && sorted.first == 1 && sorted.last == 5) return 'Mo–Fr';
  if (sorted.length == 2 && sorted.first == 6 && sorted.last == 7) return 'Wochenende';
  return [for (final day in sorted) weekdayShort(day)].join(', ');
}

/// „in 45 Min“, „in 7 Std 12 Min“, „in 1 T 10 Std“.
String formatUntil(Duration duration) {
  final minutes = (duration.inSeconds / 60).ceil();
  if (minutes < 1) return 'gleich';
  final days = minutes ~/ (24 * 60);
  final hours = (minutes % (24 * 60)) ~/ 60;
  final rest = minutes % 60;
  if (days > 0) return hours > 0 ? 'in $days T $hours Std' : 'in $days T';
  if (hours > 0) return rest > 0 ? 'in $hours Std $rest Min' : 'in $hours Std';
  return 'in $rest Min';
}
