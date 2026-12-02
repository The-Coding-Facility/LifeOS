import 'dart:convert';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

import 'fake_google.dart';

const primary = 'ich@example.com';

/// Ein Gerät mit eigener Datenbank, eigenem Token und eigener Uhr.
class Device {
  Device._(this.db, this.recorder, this.events, this.store, this.sync, this.engine, this.tokens);

  static Future<Device> create(FakeGoogle google) async {
    final db = LifeosDatabase(NativeDatabase.memory());
    late Device device;
    final recorder = await ChangeRecorder.open(db, wallClock: () => device.wall);
    final events = EventRepository(db, recorder);
    final store = GoogleStore(db, recorder, clock: () => device.wall);
    final tokens = MemoryGoogleTokenStore();
    final sync = GoogleCalendarSync(
      store: store,
      events: events,
      tokens: tokens,
      http: google,
      clock: () => DateTime.fromMillisecondsSinceEpoch(device.wall, isUtc: true),
    );
    device = Device._(db, recorder, events, store, sync, SyncEngine(db, recorder), tokens);
    return device;
  }

  final LifeosDatabase db;
  final ChangeRecorder recorder;
  final EventRepository events;
  final GoogleStore store;
  final GoogleCalendarSync sync;
  final SyncEngine engine;
  final MemoryGoogleTokenStore tokens;
  var wall = DateTime.utc(2026, 12, 1, 10).millisecondsSinceEpoch;

  Future<void> connect() async {
    await store.saveClient('client', 'secret');
    await store.setEnabled(true);
    tokens.value = 'refresh-1';
  }

  Future<List<CalendarEvent>> all() => events.watchAll().first;

  Future<CalendarEvent> byTitle(String title) async => (await all()).singleWhere((e) => e.title == title);

  Future<void> close() => db.close();
}

Future<void> exchange(Device a, Device b) async {
  await b.engine.applyEntries(await a.engine.entriesMissingFrom(await b.engine.versionVector()));
  await a.engine.applyEntries(await b.engine.entriesMissingFrom(await a.engine.versionVector()));
}

Map<String, Object?> timed(String id, String title, DateTime localStart, {int minutes = 60}) => {
      'id': id,
      'summary': title,
      'start': {'dateTime': localStart.toUtc().toIso8601String(), 'timeZone': 'Europe/Berlin'},
      'end': {'dateTime': localStart.add(Duration(minutes: minutes)).toUtc().toIso8601String(), 'timeZone': 'Europe/Berlin'},
    };

EventDraft draft(String title, {String? calendarId, Recurrence? recurrence}) => EventDraft(
      title: title,
      start: DateTime(2026, 12, 10, 9),
      end: DateTime(2026, 12, 10, 10),
      calendarId: calendarId,
      recurrence: recurrence,
    );

void main() {
  late FakeGoogle google;
  late Device pc;
  late Device phone;

  setUp(() async {
    google = FakeGoogle(pageSize: 3);
    google.addCalendar(primary, name: 'Ich', primary: true);
    pc = await Device.create(google);
    phone = await Device.create(google);
  });

  tearDown(() async {
    await pc.close();
    await phone.close();
  });

  test('ohne Einrichtung oder Anmeldung gibt es keine Aufrufe', () async {
    await pc.sync.run();
    expect(google.calls, isEmpty);
    expect(pc.sync.current.state, GoogleSyncState.notConfigured);
    await pc.store.saveClient('client', 'secret');
    await pc.sync.run();
    expect(google.calls, isEmpty);
    expect(pc.sync.current.state, GoogleSyncState.signedOut);
  });

  test('Erstimport: Zeiten, ganztägig, Serie; Nur-Lese-Kalender erst nach Auswahl', () async {
    google.put(primary, timed('a1', 'Zahnarzt', DateTime(2026, 12, 3, 18)));
    google.put(primary, {'id': 'a2', 'summary': 'Urlaub', 'start': {'date': '2026-12-30'}, 'end': {'date': '2027-01-02'}});
    google.put(primary, {
      ...timed('a3', 'Sport', DateTime(2026, 12, 1, 19)),
      'recurrence': ['RRULE:FREQ=WEEKLY;BYDAY=TU;COUNT=4'],
    });
    google.put(primary, {...timed('a4', 'Alt', DateTime(2026, 11, 1, 8)), 'status': 'cancelled'});
    google.addCalendar('feiertage', name: 'Feiertage', accessRole: 'reader');
    google.put('feiertage', {'id': 'f1', 'summary': 'Weihnachten', 'start': {'date': '2026-12-25'}, 'end': {'date': '2026-12-26'}});
    await pc.connect();

    await pc.sync.run();
    expect(pc.sync.current.state, GoogleSyncState.ready, reason: pc.sync.current.message);
    final events = await pc.all();
    expect(events.map((e) => e.title), unorderedEquals(['Zahnarzt', 'Urlaub', 'Sport']));
    final dentist = await pc.byTitle('Zahnarzt');
    expect(dentist.start, DateTime(2026, 12, 3, 18).toUtc());
    expect(dentist.calendarId, primary);
    final holiday = await pc.byTitle('Urlaub');
    expect(holiday.allDay, isTrue);
    expect(EventDraft.fromEvent(holiday).end, DateTime(2027, 1, 1));
    final sport = await pc.byTitle('Sport');
    expect(sport.recurrence!.until, DateTime(2026, 12, 22));
    expect(google.count('POST /calendar'), 0);
    expect(google.count('PATCH'), 0);

    final calendars = await pc.store.calendars();
    expect(calendars.firstWhere((c) => c.id == 'feiertage').selected, isFalse);
    await pc.sync.setCalendarSelected('feiertage', true);
    await pc.sync.run();
    expect((await pc.byTitle('Weihnachten')).calendarId, 'feiertage');
  });

  test('Änderungen nur seit dem Sync-Token; ungültiges Token führt zu vollem Abruf ohne Doppel', () async {
    google.put(primary, timed('a1', 'Eins', DateTime(2026, 12, 3, 18)));
    await pc.connect();
    await pc.sync.run();
    google.put(primary, timed('a2', 'Zwei', DateTime(2026, 12, 4, 18)));
    google.put(primary, {...google.event(primary, 'a1')!, 'summary': 'Eins geändert'});
    await pc.sync.run();
    expect((await pc.all()).map((e) => e.title), unorderedEquals(['Eins geändert', 'Zwei']));

    google.invalidSyncTokens.add('s${google.calendars[primary]!.version}');
    await pc.sync.run();
    expect((await pc.all()).length, 2);
    expect(google.count('PATCH'), 0, reason: 'nichts lokal geändert');
  });

  test('lokal angelegt: abgeleitete ID bei Google, zweites Gerät ohne Duplikat', () async {
    await pc.connect();
    await phone.connect();
    await pc.sync.run();
    final id = await pc.events.create(draft('Team', calendarId: primary));
    await exchange(pc, phone);

    await pc.sync.run();
    final googleId = googleEventIdFor(id);
    expect(google.event(primary, googleId)!['summary'], 'Team');

    // Das Handy kennt den Termin per WLAN, aber noch nicht die Verknüpfung.
    await phone.sync.run();
    expect((await phone.all()).single.id, id);
    expect(google.count('POST /calendar'), 1);
    expect(google.calendars[primary]!.events.length, 1);
  });

  test('gleichzeitiges Anlegen von zwei Geräten: 409 wird übernommen', () async {
    await pc.connect();
    await phone.connect();
    await pc.sync.run();
    final id = await pc.events.create(draft('Team', calendarId: primary));
    await exchange(pc, phone);
    await phone.sync.run();
    expect(google.count('POST /calendar'), 1);

    // Das andere Gerät legt ihn genau zwischen Abruf und Hochladen an.
    final other = await Device.create(google);
    addTearDown(other.close);
    await other.connect();
    await exchange(pc, other);
    final googleId = googleEventIdFor(id);
    google.calendars[primary]!.events.clear();
    google.onRequest = (method, url) {
      if (method == 'POST' && url.path.endsWith('/events') && !google.calendars[primary]!.events.containsKey(googleId)) {
        google.put(primary, {...timed(googleId, 'Team', DateTime(2026, 12, 10, 9)), 'id': googleId});
      }
    };
    await other.sync.run();
    google.onRequest = null;
    expect(other.sync.current.state, GoogleSyncState.ready, reason: other.sync.current.message);
    expect(google.calendars[primary]!.events.length, 1);
    expect((await other.all()).single.id, id);
    expect(await other.store.link(id), isNotNull);
  });

  test('Änderungen beider Seiten in verschiedenen Feldern, 412 wird abgeglichen', () async {
    google.put(primary, timed('a1', 'Zahnarzt', DateTime(2026, 12, 3, 18)));
    await pc.connect();
    await pc.sync.run();
    final event = await pc.byTitle('Zahnarzt');

    pc.wall += 60000;
    await pc.events.update(event.id, EventDraft.fromEvent(event).copyWith(title: 'Zahnarzt Dr. Weiß'));
    google.put(primary, {...google.event(primary, 'a1')!, 'location': 'Praxis'});
    await pc.sync.run();
    expect(google.event(primary, 'a1')!['summary'], 'Zahnarzt Dr. Weiß');
    expect(google.event(primary, 'a1')!['location'], 'Praxis');
    expect((await pc.byTitle('Zahnarzt Dr. Weiß')).location, 'Praxis');

    // Google ändert genau vor dem Hochladen: 412, abgleichen, erneut.
    final current = (await pc.byTitle('Zahnarzt Dr. Weiß'));
    await pc.events.update(current.id, EventDraft.fromEvent(current).copyWith(title: 'Kontrolle'));
    var injected = false;
    google.onRequest = (method, url) {
      if (method == 'PATCH' && !injected) {
        injected = true;
        google.put(primary, {...google.event(primary, 'a1')!, 'description': 'Bitte Röntgenbild mitbringen'});
      }
    };
    await pc.sync.run();
    google.onRequest = null;
    expect(google.event(primary, 'a1')!['summary'], 'Kontrolle');
    expect(google.event(primary, 'a1')!['description'], 'Bitte Röntgenbild mitbringen');
    expect((await pc.byTitle('Kontrolle')).description, 'Bitte Röntgenbild mitbringen');
  });

  test('beide ändern den Titel: die spätere Änderung gewinnt, die andere wird Konflikt', () async {
    google.put(primary, timed('a1', 'Zahnarzt', DateTime(2026, 12, 3, 18)));
    await pc.connect();
    await pc.sync.run();
    final event = await pc.byTitle('Zahnarzt');
    pc.wall = google.now.millisecondsSinceEpoch + 1000;
    await pc.events.update(event.id, EventDraft.fromEvent(event).copyWith(title: 'Lokal'));
    google.now = google.now.add(const Duration(minutes: 5));
    google.put(primary, {...google.event(primary, 'a1')!, 'summary': 'Google'});

    await pc.sync.run();
    expect((await pc.all()).single.title, 'Google');
    final conflicts = await ConflictRepository(pc.db, pc.recorder).watchOpen().first;
    expect(conflicts.single.other, {'title': 'Lokal'});
    expect(conflicts.single.otherLabel, 'LifeOS-Version');
    expect(conflicts.single.currentLabel, 'Google-Version');
    expect(google.count('PATCH'), 0);
  });

  test('Löschen in beide Richtungen; Löschen gewinnt gegen Ändern', () async {
    google.put(primary, timed('a1', 'Eins', DateTime(2026, 12, 3, 18)));
    google.put(primary, timed('a2', 'Zwei', DateTime(2026, 12, 4, 18)));
    await pc.connect();
    await pc.sync.run();

    google.cancel(primary, 'a1');
    final two = await pc.byTitle('Zwei');
    await pc.events.delete(two.id);
    await pc.sync.run();
    expect(await pc.all(), isEmpty);
    expect(google.event(primary, 'a2')!['status'], 'cancelled');

    google.put(primary, timed('a3', 'Drei', DateTime(2026, 12, 5, 18)));
    await pc.sync.run();
    final three = await pc.byTitle('Drei');
    await pc.events.delete(three.id);
    google.put(primary, {...google.event(primary, 'a3')!, 'summary': 'Drei geändert'});
    await pc.sync.run();
    expect(await pc.all(), isEmpty);
    expect(google.event(primary, 'a3')!['status'], 'cancelled');
  });

  test('Ausnahmen einer Serie, auch wenn sie vor der Serie ankommen', () async {
    final serie = timed('serie', 'Sport', DateTime(2026, 12, 1, 19));
    google.put(primary, {
      'id': 'serie_20261208T180000Z',
      'summary': 'Sport (verlegt)',
      'recurringEventId': 'serie',
      'originalStartTime': {'dateTime': DateTime(2026, 12, 8, 19).toUtc().toIso8601String()},
      'start': {'dateTime': DateTime(2026, 12, 9, 19).toUtc().toIso8601String()},
      'end': {'dateTime': DateTime(2026, 12, 9, 20).toUtc().toIso8601String()},
    });
    google.put(primary, {...serie, 'recurrence': ['RRULE:FREQ=WEEKLY;BYDAY=TU']});
    await pc.connect();
    await pc.sync.run();
    final series = await pc.byTitle('Sport');
    expect(series.exdates, {'2026-12-08'});
    expect((await pc.byTitle('Sport (verlegt)')).start, DateTime(2026, 12, 9, 19).toUtc());
    expect(google.count('PATCH'), 0, reason: 'keine Rückwirkung durch die Ausnahme');

    google.put(primary, {
      'id': 'serie_20261215T180000Z',
      'recurringEventId': 'serie',
      'originalStartTime': {'dateTime': DateTime(2026, 12, 15, 19).toUtc().toIso8601String()},
      'status': 'cancelled',
    });
    await pc.sync.run();
    expect((await pc.byTitle('Sport')).exdates, {'2026-12-08', '2026-12-15'});
    expect(google.count('PATCH'), 0, reason: 'Google kennt die Absage schon');

    // Spätere Änderung der Serie bei Google: beide Tage bleiben ausgelassen.
    google.put(primary, {...google.event(primary, 'serie')!, 'summary': 'Sport am Abend', 'recurrence': ['RRULE:FREQ=WEEKLY;BYDAY=TU;COUNT=10']});
    await pc.sync.run();
    final series2 = await pc.byTitle('Sport am Abend');
    expect(series2.exdates, {'2026-12-08', '2026-12-15'});
    expect(google.count('PATCH'), 0);

    // Lokal „nur dieser Termin löschen“ geht als EXDATE zu Google, ohne die Ausnahme-Tage.
    await pc.events.excludeOccurrence(series2.id, '2026-12-22');
    await pc.sync.run();
    final lines = (google.event(primary, 'serie')!['recurrence']! as List).cast<String>();
    final exdates = lines.where((line) => line.startsWith('EXDATE')).join();
    expect(exdates, contains('20261222'));
    expect(exdates, isNot(contains('20261208')));
    expect(exdates, isNot(contains('20261215')));
  });

  test('Kalender wechseln verschiebt bei Google; Abwählen löscht nie bei Google', () async {
    google.addCalendar('arbeit', name: 'Arbeit', accessRole: 'writer');
    await pc.connect();
    await pc.sync.run();
    await pc.sync.setCalendarSelected('arbeit', true);
    final id = await pc.events.create(draft('Team', calendarId: primary));
    await pc.sync.run();
    final googleId = googleEventIdFor(id);

    final event = (await pc.events.find(id))!;
    final moved = EventDraft.fromEvent(event);
    await pc.events.update(
      id,
      EventDraft(title: moved.title, start: moved.start, end: moved.end, calendarId: 'arbeit'),
    );
    await pc.sync.run();
    expect(google.event(primary, googleId)!['status'], 'cancelled');
    expect(google.event('arbeit', googleId)!['status'], 'confirmed');

    final deletes = google.count('DELETE');
    await pc.sync.setCalendarSelected('arbeit', false);
    await pc.sync.run();
    expect(await pc.all(), isEmpty);
    expect(google.count('DELETE'), deletes);
    expect(google.event('arbeit', googleId)!['status'], 'confirmed');
  });

  test('Trennen mit Behalten: lokale Kopien, nichts bei Google gelöscht, andere Geräte melden sich ab', () async {
    google.put(primary, timed('a1', 'Zahnarzt', DateTime(2026, 12, 3, 18)));
    await pc.connect();
    await phone.connect();
    await pc.sync.run();
    pc.wall += 1000;
    await pc.sync.signOut(keepEvents: true);
    expect(google.revoked, {'refresh-1'});
    expect(pc.tokens.value, isNull);
    final kept = await pc.byTitle('Zahnarzt');
    expect(kept.calendarId, isNull);
    expect(await pc.store.links(), isEmpty);
    expect(google.count('DELETE'), 0);

    await exchange(pc, phone);
    await phone.sync.run();
    expect(phone.tokens.value, isNull);
    expect(google.count('DELETE'), 0);
    expect(google.event(primary, 'a1')!['status'], 'confirmed');
  });

  test('Trennen mit Entfernen: Google-Termine verschwinden nur aus LifeOS', () async {
    google.put(primary, timed('a1', 'Zahnarzt', DateTime(2026, 12, 3, 18)));
    await pc.connect();
    await pc.sync.run();
    await pc.events.create(draft('Nur lokal'));
    pc.wall += 1000;
    await pc.sync.signOut(keepEvents: false);
    expect((await pc.all()).map((e) => e.title), ['Nur lokal']);
    expect(google.event(primary, 'a1')!['status'], 'confirmed');
    expect(google.count('DELETE'), 0);
  });

  test('bisherige Termine hochladen und abgelaufene Anmeldung', () async {
    await pc.events.create(draft('Alt 1'));
    await pc.events.create(draft('Alt 2', recurrence: const Recurrence(freq: RecurrenceFreq.weekly)));
    await pc.connect();
    expect(await pc.sync.uploadExisting(primary), 2);
    await pc.sync.run();
    expect(google.count('POST /calendar'), 2);
    expect((await pc.store.setup()).uploadAsked, isTrue);
    final weekly = google.calendars[primary]!.events.values.firstWhere((e) => e['summary'] == 'Alt 2');
    expect(weekly['recurrence'], ['RRULE:FREQ=WEEKLY']);
    expect((weekly['start']! as Map)['timeZone'], 'Europe/Berlin');

    google.refreshRevoked = true;
    google.accessToken = 'neu';
    await pc.sync.run();
    expect(pc.sync.current.state, GoogleSyncState.signedOut);
    expect(pc.sync.current.message, contains('abgelaufen'));
    expect(pc.tokens.value, isNull);
  });

  test('Status wird über einen Neustart gemerkt', () async {
    await pc.connect();
    await pc.sync.run();
    final restarted = GoogleCalendarSync(store: pc.store, events: pc.events, tokens: pc.tokens, http: google);
    await restarted.init();
    expect(restarted.current.state, GoogleSyncState.ready);
    expect(restarted.current.lastSync, isNotNull);
    expect(jsonEncode(await pc.store.status()), contains('lastSync'));
  });
}
