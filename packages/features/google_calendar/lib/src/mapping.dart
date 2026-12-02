import 'dart:convert';

import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_core/lifeos_core.dart';

/// Feldgruppen eines Termins, die mit Google abgeglichen werden. Tags,
/// Erinnerung, Projekt und Training bleiben in LifeOS.
const List<String> googleGroups = ['title', 'details', 'time', 'recurrence'];

/// Google-Seite eines Termins in vergleichbarer Form, je Feldgruppe:
/// `title {summary}`, `details {description, location}`,
/// `time {date, endDate}` oder `time {start, end}` (ms UTC),
/// `recurrence {rrule, exdates, other}`.
typedef GooglePayload = Map<String, Map<String, Object?>>;

/// Lokale Spalten je Feldgruppe (SQL-Namen wie in `calendar_events`).
typedef LocalGroups = Map<String, Map<String, Object?>>;

/// Ein Event aus der Google-API, aufbereitet für den Abgleich.
class GoogleEventData {
  const GoogleEventData({
    required this.id,
    required this.etag,
    required this.cancelled,
    required this.updated,
    required this.payload,
    this.recurringEventId,
    this.originalDate,
  });

  factory GoogleEventData.fromJson(Map<String, Object?> json) {
    final original = _map(json['originalStartTime']);
    String? originalDate;
    if (original['date'] is String) {
      originalDate = original['date'] as String;
    } else {
      final at = _parseDateTime(original['dateTime']);
      if (at != null) originalDate = isoDate(at.toLocal());
    }
    return GoogleEventData(
      id: '${json['id'] ?? ''}',
      etag: '${json['etag'] ?? ''}',
      cancelled: json['status'] == 'cancelled',
      updated: _parseDateTime(json['updated']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      payload: normalizeGoogleEvent(json),
      recurringEventId: json['recurringEventId'] as String?,
      originalDate: originalDate,
    );
  }

  final String id;
  final String etag;
  final bool cancelled;
  final DateTime updated;
  final GooglePayload payload;

  /// Bei Ausnahmen einer Serie: ID der Serie und ursprünglicher Tag.
  final String? recurringEventId;
  final String? originalDate;

  bool get isInstance => recurringEventId != null;
}

/// Bringt ein Google-Event in die vergleichbare Form [GooglePayload].
GooglePayload normalizeGoogleEvent(Map<String, Object?> json) {
  final start = _map(json['start']);
  final end = _map(json['end']);
  final Map<String, Object?> time;
  if (start['date'] is String) {
    final first = start['date'] as String;
    final last = end['date'] is String ? end['date'] as String : _nextDay(first);
    time = {'date': first, 'endDate': last};
  } else {
    final from = _parseDateTime(start['dateTime']);
    final to = _parseDateTime(end['dateTime']) ?? from;
    time = {'start': from?.millisecondsSinceEpoch ?? 0, 'end': to?.millisecondsSinceEpoch ?? 0};
  }
  return {
    'title': {'summary': '${json['summary'] ?? ''}'},
    'details': {
      'description': '${json['description'] ?? ''}',
      'location': '${json['location'] ?? ''}',
    },
    'time': time,
    'recurrence': _normalizeRecurrence(json['recurrence']),
  };
}

/// Sind zwei Google-Fassungen einer Gruppe gleich?
bool samePayloadGroup(Map<String, Object?>? a, Map<String, Object?>? b) =>
    jsonEncode(a ?? const {}) == jsonEncode(b ?? const {});

/// Lokale Spalten aus der Google-Fassung. [overrideDates] sind Tage, an
/// denen eine Google-Ausnahme als eigener Termin existiert; die Serie lässt
/// sie aus.
LocalGroups localGroupsFromPayload(GooglePayload payload, {Set<String> overrideDates = const {}}) {
  final title = '${payload['title']?['summary'] ?? ''}'.trim();
  final details = payload['details'] ?? const {};
  final time = payload['time'] ?? const {};
  final allDay = time.containsKey('date');
  int startMs;
  int endMs;
  if (allDay) {
    startMs = _utcMidnight('${time['date']}');
    endMs = _utcMidnight('${time['endDate']}');
    if (endMs <= startMs) endMs = startMs + const Duration(days: 1).inMilliseconds;
  } else {
    startMs = (time['start'] as int?) ?? 0;
    endMs = (time['end'] as int?) ?? startMs;
    if (endMs < startMs) endMs = startMs;
  }
  final recurrence = payload['recurrence'] ?? const {};
  final rule = recurrence['rrule'] as String?;
  String? recurrenceJson;
  var exdates = <String>[];
  if (rule != null) {
    final localStart = allDay
        ? DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true)
        : DateTime.fromMillisecondsSinceEpoch(startMs, isUtc: true).toLocal();
    final start = allDay ? DateTime(localStart.year, localStart.month, localStart.day) : localStart;
    recurrenceJson = jsonEncode(recurrenceFromRule(rule, start: start, allDay: allDay).toJson());
    exdates = {
      for (final date in (recurrence['exdates'] as List? ?? const [])) '$date',
      ...overrideDates,
    }.toList()
      ..sort();
  }
  return {
    'title': {'title': title.isEmpty ? '(ohne Titel)' : title},
    'details': {
      'description': _blankToNull(htmlToText('${details['description'] ?? ''}')),
      'location': _blankToNull('${details['location'] ?? ''}'),
    },
    'time': {'all_day': allDay, 'start_at': startMs, 'end_at': endMs},
    'recurrence': {'recurrence': recurrenceJson, 'exdates': jsonEncode(exdates)},
  };
}

/// Sind zwei lokale Fassungen einer Gruppe inhaltlich gleich? Gleicht
/// Schreibweisen aus (Reihenfolge der Ausnahmen, leere Texte, bool/int).
bool sameLocalGroup(String group, Map<String, Object?>? a, Map<String, Object?>? b) =>
    jsonEncode(_canonicalLocal(group, a ?? const {})) == jsonEncode(_canonicalLocal(group, b ?? const {}));

Map<String, Object?> _canonicalLocal(String group, Map<String, Object?> values) {
  switch (group) {
    case 'title':
      return {'title': '${values['title'] ?? ''}'.trim()};
    case 'details':
      return {
        'description': _blankToNull(values['description'] as String?),
        'location': _blankToNull(values['location'] as String?),
      };
    case 'time':
      return {
        'all_day': values['all_day'] == true || values['all_day'] == 1,
        'start_at': values['start_at'],
        'end_at': values['end_at'],
      };
    case 'recurrence':
      final raw = values['recurrence'] as String?;
      Recurrence? recurrence;
      if (raw != null && raw.isNotEmpty) {
        try {
          recurrence = Recurrence.fromJson(jsonDecode(raw));
        } on FormatException {
          recurrence = null;
        }
      }
      if (recurrence == null) return const {'recurrence': null, 'exdates': <String>[]};
      return {'recurrence': recurrence.toJson(), 'exdates': _decodeDates(values['exdates'] as String?)};
    default:
      return values;
  }
}

/// Google-Felder für ein Anlegen oder PATCH der Gruppen [groups].
///
/// Zeiten gehen als UTC mit der Zeitzone des Kalenders, damit Serien dort
/// zur gleichen Uhrzeit weiterlaufen. [otherLines] sind Regelzeilen, die
/// LifeOS nicht kennt (RDATE, EXRULE) und unverändert zurückgehen.
/// Für [skipExdates] (Tage mit Google-Ausnahme) geht kein EXDATE mit.
Map<String, Object?> googleBodyFor(
  Map<String, Object?> columns,
  Iterable<String> groups, {
  required String timeZone,
  List<String> otherLines = const [],
  Set<String> skipExdates = const {},
}) {
  final zone = timeZone.isEmpty ? 'UTC' : timeZone;
  final allDay = columns['all_day'] == true || columns['all_day'] == 1;
  final start = DateTime.fromMillisecondsSinceEpoch((columns['start_at'] as int?) ?? 0, isUtc: true);
  final end = DateTime.fromMillisecondsSinceEpoch((columns['end_at'] as int?) ?? 0, isUtc: true);
  final body = <String, Object?>{};
  for (final group in groups) {
    switch (group) {
      case 'title':
        body['summary'] = '${columns['title'] ?? ''}';
      case 'details':
        body['description'] = (columns['description'] as String?) ?? '';
        body['location'] = (columns['location'] as String?) ?? '';
      case 'time':
        if (allDay) {
          body['start'] = {'date': isoDate(start), 'dateTime': null, 'timeZone': null};
          final last = end.isAfter(start) ? end : start.add(const Duration(days: 1));
          body['end'] = {'date': isoDate(last), 'dateTime': null, 'timeZone': null};
        } else {
          body['start'] = {'dateTime': _rfc3339(start), 'timeZone': zone, 'date': null};
          body['end'] = {'dateTime': _rfc3339(end.isBefore(start) ? start : end), 'timeZone': zone, 'date': null};
        }
      case 'recurrence':
        final raw = columns['recurrence'] as String?;
        Recurrence? recurrence;
        if (raw != null && raw.isNotEmpty) {
          try {
            recurrence = Recurrence.fromJson(jsonDecode(raw));
          } on FormatException {
            recurrence = null;
          }
        }
        if (recurrence == null) {
          body['recurrence'] = <String>[];
          break;
        }
        final localStart = allDay ? DateTime(start.year, start.month, start.day) : start.toLocal();
        final lines = [ruleFromRecurrence(recurrence, start: localStart, allDay: allDay)];
        final dates = [
          for (final date in _decodeDates(columns['exdates'] as String?))
            if (!skipExdates.contains(date)) date,
        ];
        if (dates.isNotEmpty) {
          if (allDay) {
            lines.add('EXDATE;VALUE=DATE:${dates.map((d) => d.replaceAll('-', '')).join(',')}');
          } else {
            final values = [
              for (final date in dates)
                _basicUtc(() {
                  final day = parseIsoDate(date);
                  return DateTime(day.year, day.month, day.day, localStart.hour, localStart.minute, localStart.second)
                      .toUtc();
                }()),
            ];
            lines.add('EXDATE:${values.join(',')}');
          }
        }
        lines.addAll(otherLines);
        body['recurrence'] = lines;
    }
  }
  return body;
}

/// Wandelt eine RRULE (ohne oder mit `RRULE:`) in eine LifeOS-Regel. Was
/// LifeOS nicht bearbeiten kann, wird eine komplexe Regel mit Originaltext.
Recurrence recurrenceFromRule(String rule, {required DateTime start, required bool allDay}) {
  final text = rule.startsWith('RRULE:') ? rule.substring(6) : rule;
  final parts = <String, String>{};
  for (final part in text.split(';')) {
    final index = part.indexOf('=');
    if (index <= 0) continue;
    parts[part.substring(0, index).toUpperCase()] = part.substring(index + 1).toUpperCase();
  }
  final freq = switch (parts['FREQ']) {
    'DAILY' => RecurrenceFreq.daily,
    'WEEKLY' => RecurrenceFreq.weekly,
    'MONTHLY' => RecurrenceFreq.monthly,
    'YEARLY' => RecurrenceFreq.yearly,
    _ => null,
  };
  Recurrence complex() => Recurrence(freq: freq ?? RecurrenceFreq.daily, rrule: 'RRULE:$text');
  if (freq == null) return complex();
  final interval = int.tryParse(parts['INTERVAL'] ?? '1');
  if (interval == null || interval < 1 || interval > 999) return complex();

  final weekdays = <int>{};
  for (final MapEntry(:key, :value) in parts.entries) {
    switch (key) {
      case 'FREQ' || 'INTERVAL' || 'UNTIL' || 'COUNT' || 'WKST':
        continue;
      case 'BYDAY':
        if (freq != RecurrenceFreq.weekly) return complex();
        for (final day in value.split(',')) {
          final number = _weekdayCodes.indexOf(day);
          if (number < 0) return complex();
          weekdays.add(number + 1);
        }
      case 'BYMONTHDAY':
        if (freq != RecurrenceFreq.monthly && freq != RecurrenceFreq.yearly) return complex();
        if (value != '${start.day}') return complex();
      case 'BYMONTH':
        if (freq != RecurrenceFreq.yearly || value != '${start.month}') return complex();
      default:
        return complex();
    }
  }
  final weekStart = parts['WKST'];
  if (weekStart != null && weekStart != 'MO' && freq == RecurrenceFreq.weekly && interval > 1 && weekdays.length > 1) {
    return complex();
  }
  if (parts.containsKey('UNTIL') && parts.containsKey('COUNT')) return complex();

  DateTime? until;
  final untilText = parts['UNTIL'];
  if (untilText != null) {
    until = _parseUntil(untilText);
    if (until == null) return complex();
  }
  var simple = Recurrence(freq: freq, interval: interval, weekdays: weekdays, until: until);
  final countText = parts['COUNT'];
  if (countText != null) {
    final count = int.tryParse(countText);
    if (count == null || count < 1 || count > 500) return complex();
    final last = _lastOccurrenceDate(simple, start: start, allDay: allDay, count: count);
    if (last == null) return complex();
    simple = simple.copyWith(until: last);
  }
  return simple;
}

/// RRULE-Zeile (`RRULE:…`) einer LifeOS-Regel.
String ruleFromRecurrence(Recurrence recurrence, {required DateTime start, required bool allDay}) {
  final raw = recurrence.rrule;
  if (raw != null) return raw.startsWith('RRULE:') ? raw : 'RRULE:$raw';
  final parts = [
    'FREQ=${switch (recurrence.freq) {
      RecurrenceFreq.daily => 'DAILY',
      RecurrenceFreq.weekly => 'WEEKLY',
      RecurrenceFreq.monthly => 'MONTHLY',
      RecurrenceFreq.yearly => 'YEARLY',
    }}',
    if (recurrence.interval > 1) 'INTERVAL=${recurrence.interval}',
    if (recurrence.freq == RecurrenceFreq.weekly && recurrence.weekdays.isNotEmpty)
      'BYDAY=${(recurrence.weekdays.toList()..sort()).map((day) => _weekdayCodes[day - 1]).join(',')}',
  ];
  final until = recurrence.until;
  if (until != null) {
    parts.add(
      allDay
          ? 'UNTIL=${_basicDate(until)}'
          : 'UNTIL=${_basicUtc(DateTime(until.year, until.month, until.day, 23, 59, 59).toUtc())}',
    );
  }
  return 'RRULE:${parts.join(';')}';
}

/// Macht aus Googles Beschreibung (oft HTML) lesbaren Text.
String htmlToText(String html) {
  if (!html.contains('<') && !html.contains('&')) return html.trim();
  var text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</?(p|div|h[1-6])(\s[^>]*)?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</li>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
      .replaceAll(RegExp(r'<[^>]+>'), '');
  text = text.replaceAllMapped(RegExp(r'&#(x?)([0-9a-fA-F]+);'), (match) {
    final code = int.tryParse(match[2]!, radix: match[1]!.isEmpty ? 10 : 16);
    return code == null ? match[0]! : String.fromCharCode(code);
  });
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
  return text.replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

const List<String> _weekdayCodes = ['MO', 'TU', 'WE', 'TH', 'FR', 'SA', 'SU'];

DateTime? _lastOccurrenceDate(Recurrence recurrence, {required DateTime start, required bool allDay, required int count}) {
  final storedStart = allDay ? DateTime.utc(start.year, start.month, start.day) : start.toUtc();
  final event = CalendarEvent(
    id: 'count',
    title: 'count',
    start: storedStart,
    end: allDay ? storedStart.add(const Duration(days: 1)) : storedStart.add(const Duration(minutes: 1)),
    allDay: allDay,
    recurrence: recurrence,
  );
  final span = count * recurrence.interval;
  final windowEnd = switch (recurrence.freq) {
    RecurrenceFreq.daily => DateTime(start.year, start.month, start.day + span + 2),
    RecurrenceFreq.weekly => DateTime(start.year, start.month, start.day + (span + 1) * 7),
    RecurrenceFreq.monthly => DateTime(start.year, start.month + span * 2 + 2, start.day),
    RecurrenceFreq.yearly => DateTime(start.year + span * 4 + 4, start.month, start.day),
  };
  final from = DateTime(start.year, start.month, start.day);
  final occurrences = expandOccurrences(event, from, windowEnd);
  if (occurrences.length < count) return null;
  return dateOnly(occurrences[count - 1].start);
}

Map<String, Object?> _normalizeRecurrence(Object? raw) {
  String? rule;
  final exdates = <String>{};
  final other = <String>[];
  if (raw is List) {
    for (final line in raw.whereType<String>()) {
      final trimmed = line.trim();
      final upper = trimmed.toUpperCase();
      if (upper.startsWith('RRULE:')) {
        rule = _canonicalRule(trimmed.substring(6));
      } else if (upper.startsWith('EXDATE')) {
        exdates.addAll(_exdateValues(trimmed));
      } else if (trimmed.isNotEmpty) {
        other.add(trimmed);
      }
    }
  }
  return {'rrule': rule, 'exdates': exdates.toList()..sort(), 'other': other};
}

/// Regelteile sortiert (FREQ vorn), damit Googles Reihenfolge keine Änderung vortäuscht.
String _canonicalRule(String rule) {
  final parts = [
    for (final part in rule.split(';'))
      if (part.contains('=')) part.toUpperCase(),
  ]..sort((a, b) {
      // FREQ zuerst, wie es die meisten Leser erwarten.
      if (a.startsWith('FREQ=')) return -1;
      if (b.startsWith('FREQ=')) return 1;
      return a.compareTo(b);
    });
  return parts.join(';');
}

Iterable<String> _exdateValues(String line) sync* {
  final index = line.indexOf(':');
  if (index < 0) return;
  for (final value in line.substring(index + 1).split(',')) {
    final text = value.trim().toUpperCase();
    if (text.length < 8) continue;
    if (text.endsWith('Z') && text.length >= 16) {
      final at = _parseBasic(text);
      if (at != null) yield isoDate(at.toLocal());
    } else {
      yield '${text.substring(0, 4)}-${text.substring(4, 6)}-${text.substring(6, 8)}';
    }
  }
}

DateTime? _parseUntil(String text) {
  if (text.length == 8) {
    final year = int.tryParse(text.substring(0, 4));
    final month = int.tryParse(text.substring(4, 6));
    final day = int.tryParse(text.substring(6, 8));
    if (year == null || month == null || day == null) return null;
    return DateTime(year, month, day);
  }
  final at = _parseBasic(text);
  if (at == null) return null;
  return dateOnly(at.isUtc ? at.toLocal() : at);
}

/// `yyyymmddThhmmss[Z]`.
DateTime? _parseBasic(String text) {
  final match = RegExp(r'^(\d{4})(\d{2})(\d{2})T(\d{2})(\d{2})(\d{2})(Z?)$').firstMatch(text);
  if (match == null) return null;
  final values = [for (var i = 1; i <= 6; i++) int.parse(match[i]!)];
  return match[7] == 'Z'
      ? DateTime.utc(values[0], values[1], values[2], values[3], values[4], values[5])
      : DateTime(values[0], values[1], values[2], values[3], values[4], values[5]);
}

String _two(int value) => value.toString().padLeft(2, '0');

String _basicDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}${_two(date.month)}${_two(date.day)}';

String _basicUtc(DateTime utc) => '${_basicDate(utc)}T${_two(utc.hour)}${_two(utc.minute)}${_two(utc.second)}Z';

String _rfc3339(DateTime utc) =>
    '${utc.year.toString().padLeft(4, '0')}-${_two(utc.month)}-${_two(utc.day)}T${_two(utc.hour)}:${_two(utc.minute)}:${_two(utc.second)}Z';

DateTime? _parseDateTime(Object? value) => value is String ? DateTime.tryParse(value)?.toUtc() : null;

int _utcMidnight(String date) {
  try {
    final day = parseIsoDate(date);
    return DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch;
  } on FormatException {
    return 0;
  }
}

String _nextDay(String date) {
  try {
    final day = parseIsoDate(date);
    return isoDate(DateTime(day.year, day.month, day.day + 1));
  } on FormatException {
    return date;
  }
}

List<String> _decodeDates(String? json) {
  if (json == null || json.isEmpty) return const [];
  try {
    final decoded = jsonDecode(json);
    if (decoded is List) return [for (final item in decoded) if (item is String) item]..sort();
  } on FormatException {
    // Kaputte Daten zählen als keine Ausnahmen.
  }
  return const [];
}

String? _blankToNull(String? text) {
  final trimmed = text?.trim();
  return trimmed == null || trimmed.isEmpty ? null : trimmed;
}

Map<String, Object?> _map(Object? value) => value is Map ? Map<String, Object?>.from(value) : const {};
