import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';

void main() {
  group('IDs', () {
    test('lokale ID ↔ Google-ID ist umkehrbar und nutzt nur a–v und 0–9', () {
      final local = Ids.newId();
      final google = googleEventIdFor(local);
      expect(google, matches(RegExp(r'^[0-9a-v]{5,1024}$')));
      expect(localIdFromGoogleId(google), local);
      expect(googleEventIdFor(local), google, reason: 'auf jedem Gerät gleich');
    });

    test('fremde Google-IDs ergeben keine lokale ID', () {
      expect(localIdFromGoogleId('abc123def'), isNull);
      expect(localIdFromGoogleId('${googleEventIdFor(Ids.newId())}_20261203T170000Z'), isNull);
      expect(localIdFromGoogleId('ÄÖÜ'), isNull);
      expect(localIdFromGoogleId(''), isNull);
    });

    test('importierte Termine bekommen auf jedem Gerät dieselbe ID', () {
      expect(localEventIdFor('kal', 'evt'), localEventIdFor('kal', 'evt'));
      expect(localEventIdFor('kal', 'evt'), isNot(localEventIdFor('kal2', 'evt')));
    });
  });

  group('Ganztägig', () {
    test('Googles exklusives Ende wird zum lokalen exklusiven Ende, auch über den Jahreswechsel', () {
      final payload = normalizeGoogleEvent({
        'summary': 'Urlaub',
        'start': {'date': '2026-12-30'},
        'end': {'date': '2027-01-02'},
      });
      final local = localGroupsFromPayload(payload);
      expect(local['time'], {
        'all_day': true,
        'start_at': DateTime.utc(2026, 12, 30).millisecondsSinceEpoch,
        'end_at': DateTime.utc(2027, 1, 2).millisecondsSinceEpoch,
      });
      final event = CalendarEvent(
        id: 'u',
        title: 'Urlaub',
        allDay: true,
        start: DateTime.utc(2026, 12, 30),
        end: DateTime.utc(2027, 1, 2),
      );
      final draft = EventDraft.fromEvent(event);
      expect(draft.end, DateTime(2027, 1, 1), reason: 'letzter Tag im Formular ist der 1.1.');

      final body = googleBodyFor(
        {'all_day': true, 'start_at': local['time']!['start_at'], 'end_at': local['time']!['end_at']},
        ['time'],
        timeZone: 'Europe/Berlin',
      );
      expect((body['start']! as Map)['date'], '2026-12-30');
      expect((body['end']! as Map)['date'], '2027-01-02');
      expect((body['start']! as Map)['dateTime'], isNull);
    });

    test('eintägiger Termin am Monatsende', () {
      final local = localGroupsFromPayload(
        normalizeGoogleEvent({
          'start': {'date': '2026-02-28'},
          'end': {'date': '2026-03-01'},
        }),
      );
      final start = local['time']!['start_at']! as int;
      final end = local['time']!['end_at']! as int;
      expect(Duration(milliseconds: end - start), const Duration(days: 1));
      expect(local['title'], {'title': '(ohne Titel)'});
    });
  });

  group('Zeiten', () {
    test('Zeit mit Versatz wird zu UTC und geht als UTC mit Kalenderzone zurück', () {
      final payload = normalizeGoogleEvent({
        'summary': 'Zahnarzt',
        'start': {'dateTime': '2026-12-03T18:00:00+01:00', 'timeZone': 'Europe/Berlin'},
        'end': {'dateTime': '2026-12-03T19:00:00+01:00', 'timeZone': 'Europe/Berlin'},
      });
      final local = localGroupsFromPayload(payload);
      expect(local['time']!['start_at'], DateTime.utc(2026, 12, 3, 17).millisecondsSinceEpoch);
      expect(local['time']!['all_day'], isFalse);
      final body = googleBodyFor({...local['time']!, ...local['title']!}, ['title', 'time'], timeZone: 'Europe/Berlin');
      expect(body['summary'], 'Zahnarzt');
      expect(body['start'], {'dateTime': '2026-12-03T17:00:00Z', 'timeZone': 'Europe/Berlin', 'date': null});
    });
  });

  group('Wiederholung', () {
    final start = DateTime(2026, 3, 2, 18);

    test('einfache Regeln werden bearbeitbar', () {
      final weekly = recurrenceFromRule('RRULE:FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;WKST=MO', start: start, allDay: false);
      expect(weekly.isComplex, isFalse);
      expect(weekly.freq, RecurrenceFreq.weekly);
      expect(weekly.interval, 2);
      expect(weekly.weekdays, {1, 4});

      final monthly = recurrenceFromRule('FREQ=MONTHLY;BYMONTHDAY=2', start: start, allDay: false);
      expect(monthly.isComplex, isFalse);
      final until = recurrenceFromRule('FREQ=DAILY;UNTIL=20260331T120000Z', start: start, allDay: false);
      expect(until.until, DateTime(2026, 3, 31));
    });

    test('COUNT wird zum letzten Tag', () {
      final rule = recurrenceFromRule('FREQ=WEEKLY;BYDAY=MO,TH;COUNT=3', start: start, allDay: false);
      expect(rule.isComplex, isFalse);
      expect(rule.until, DateTime(2026, 3, 9));
    });

    test('alles andere bleibt eine komplexe Regel mit Originaltext', () {
      final rule = recurrenceFromRule('FREQ=MONTHLY;BYDAY=2MO', start: start, allDay: false);
      expect(rule.isComplex, isTrue);
      expect(rule.rrule, 'RRULE:FREQ=MONTHLY;BYDAY=2MO');
      expect(ruleFromRecurrence(rule, start: start, allDay: false), 'RRULE:FREQ=MONTHLY;BYDAY=2MO');
      expect(recurrenceFromRule('FREQ=HOURLY', start: start, allDay: false).isComplex, isTrue);
      expect(recurrenceFromRule('FREQ=WEEKLY;INTERVAL=2;BYDAY=MO,TH;WKST=SU', start: start, allDay: false).isComplex, isTrue);
    });

    test('LifeOS-Regel wird zur RRULE', () {
      final rule = Recurrence(freq: RecurrenceFreq.weekly, weekdays: const {3, 1}, until: DateTime(2026, 6, 30));
      expect(
        ruleFromRecurrence(rule, start: start, allDay: false),
        'RRULE:FREQ=WEEKLY;BYDAY=MO,WE;UNTIL=${_utcBasic(DateTime(2026, 6, 30, 23, 59, 59))}',
      );
      expect(
        ruleFromRecurrence(Recurrence(freq: RecurrenceFreq.yearly, interval: 2, until: DateTime(2030, 1, 1)), start: start, allDay: true),
        'RRULE:FREQ=YEARLY;INTERVAL=2;UNTIL=20300101',
      );
    });

    test('Reihenfolge der Regelteile und EXDATE-Schreibweisen ergeben dieselbe Fassung', () {
      final a = normalizeGoogleEvent({
        'recurrence': ['RRULE:BYDAY=MO;FREQ=WEEKLY', 'EXDATE;TZID=Europe/Berlin:20260309T180000,20260316T180000'],
      });
      final b = normalizeGoogleEvent({
        'recurrence': ['EXDATE;TZID=Europe/Berlin:20260316T180000', 'EXDATE;TZID=Europe/Berlin:20260309T180000', 'RRULE:FREQ=WEEKLY;BYDAY=MO'],
      });
      expect(samePayloadGroup(a['recurrence'], b['recurrence']), isTrue);
      expect(a['recurrence']!['exdates'], ['2026-03-09', '2026-03-16']);
    });

    test('Ausnahmen, Ausnahme-Tage von Google und fremde Zeilen', () {
      final payload = normalizeGoogleEvent({
        'start': {'dateTime': '2026-03-02T18:00:00+01:00'},
        'end': {'dateTime': '2026-03-02T19:00:00+01:00'},
        'recurrence': ['RRULE:FREQ=WEEKLY', 'EXDATE:20260309T170000Z', 'RDATE;VALUE=DATE:20260320'],
      });
      final local = localGroupsFromPayload(payload, overrideDates: {'2026-03-23'});
      expect(jsonDecode(local['recurrence']!['exdates']! as String), ['2026-03-09', '2026-03-23']);
      final columns = {...local['time']!, ...local['recurrence']!};
      final body = googleBodyFor(
        columns,
        ['recurrence'],
        timeZone: 'Europe/Berlin',
        otherLines: payload['recurrence']!['other']! as List<String>,
        skipExdates: {'2026-03-23'},
      );
      expect(body['recurrence'], [
        'RRULE:FREQ=WEEKLY',
        'EXDATE:20260309T170000Z',
        'RDATE;VALUE=DATE:20260320',
      ]);
    });

    test('keine Wiederholung leert die Regel bei Google', () {
      final body = googleBodyFor({'recurrence': null, 'exdates': '[]'}, ['recurrence'], timeZone: 'UTC');
      expect(body['recurrence'], isEmpty);
    });
  });

  group('Vergleich', () {
    test('lokale Gruppen: Schreibweisen zählen nicht', () {
      expect(sameLocalGroup('details', {'description': '', 'location': null}, {'description': null, 'location': ' '}), isTrue);
      expect(sameLocalGroup('time', {'all_day': 1, 'start_at': 1, 'end_at': 2}, {'all_day': true, 'start_at': 1, 'end_at': 2}), isTrue);
      expect(
        sameLocalGroup(
          'recurrence',
          {'recurrence': '{"freq":"weekly","interval":1}', 'exdates': '["2026-03-16","2026-03-09"]'},
          {'recurrence': '{"interval":1,"freq":"weekly"}', 'exdates': '["2026-03-09","2026-03-16"]'},
        ),
        isTrue,
      );
      expect(sameLocalGroup('title', {'title': 'A'}, {'title': 'B'}), isFalse);
    });
  });

  test('HTML-Beschreibung wird lesbarer Text', () {
    expect(
      htmlToText('Agenda:<br>1. Start<br/><b>2.</b> Ende &amp; Fragen<p>Raum &lt;3&gt;</p><ul><li>a</li></ul>&#x27;x&#39;'),
      "Agenda:\n1. Start\n2. Ende & Fragen\nRaum <3>\n• a\n'x'",
    );
    expect(htmlToText('Nur Text'), 'Nur Text');
  });

  test('Google-Event mit Ausnahme-Daten', () {
    final event = GoogleEventData.fromJson({
      'id': 'serie_20260309T170000Z',
      'etag': '"1"',
      'status': 'cancelled',
      'updated': '2026-03-01T10:00:00.000Z',
      'recurringEventId': 'serie',
      'originalStartTime': {'dateTime': '2026-03-09T18:00:00+01:00'},
    });
    expect(event.cancelled, isTrue);
    expect(event.isInstance, isTrue);
    expect(event.originalDate, '2026-03-09');
    expect(event.updated, DateTime.utc(2026, 3, 1, 10));
  });
}

String _utcBasic(DateTime local) {
  final utc = local.toUtc();
  String two(int value) => value.toString().padLeft(2, '0');
  return '${utc.year}${two(utc.month)}${two(utc.day)}T${two(utc.hour)}${two(utc.minute)}${two(utc.second)}Z';
}
