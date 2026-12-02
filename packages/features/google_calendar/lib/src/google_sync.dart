import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart' show googleConflictMarker;

import 'api.dart';
import 'google_store.dart';
import 'http.dart';
import 'ids.dart';
import 'mapping.dart';
import 'merge.dart';
import 'oauth.dart';

/// Verwahrt das Refresh-Token dieses Geräts (Schlüsselspeicher).
abstract interface class GoogleTokenStore {
  Future<String?> read();
  Future<void> write(String refreshToken);
  Future<void> delete();
}

/// Für Tests und Plattformen ohne Schlüsselspeicher.
class MemoryGoogleTokenStore implements GoogleTokenStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String refreshToken) async => value = refreshToken;

  @override
  Future<void> delete() async => value = null;
}

/// Öffnet eine Adresse im System-Browser; `false`, wenn das nicht ging.
typedef BrowserLauncher = Future<bool> Function(Uri url);

enum GoogleSyncState {
  /// Client-ID und Secret fehlen.
  notConfigured,

  /// Eingerichtet, aber dieses Gerät ist nicht angemeldet.
  signedOut,
  syncing,
  ready,
  error,
}

/// Zustand des Abgleichs auf diesem Gerät.
class GoogleSyncStatus {
  const GoogleSyncStatus(this.state, {this.lastSync, this.message});

  final GoogleSyncState state;
  final DateTime? lastSync;

  /// Klartext bei Fehlern.
  final String? message;
}

/// Gleicht Termine dieses Geräts mit Google ab. Jedes Gerät meldet sich
/// selbst an; die Verknüpfungen werden per LAN geteilt, damit nichts
/// doppelt angelegt wird.
class GoogleCalendarSync {
  GoogleCalendarSync({
    required GoogleStore store,
    required EventRepository events,
    required GoogleTokenStore tokens,
    required GoogleHttp http,
    DateTime Function()? clock,
  })  : _store = store,
        _events = events,
        _tokens = tokens,
        _http = http,
        _clock = clock ?? DateTime.now;

  final GoogleStore _store;
  final EventRepository _events;
  final GoogleTokenStore _tokens;
  final GoogleHttp _http;
  final DateTime Function() _clock;
  final StreamController<GoogleSyncStatus> _status = StreamController.broadcast();

  GoogleSyncStatus _current = const GoogleSyncStatus(GoogleSyncState.notConfigured);
  Future<void>? _running;
  String? _accessToken;
  DateTime? _accessExpiry;
  GoogleOAuth? _oauth;
  String _oauthKey = '';

  GoogleStore get store => _store;
  GoogleSyncStatus get current => _current;

  /// Aktueller Zustand und alle Änderungen.
  Stream<GoogleSyncStatus> watchStatus() async* {
    yield _current;
    yield* _status.stream;
  }

  /// Liest den gespeicherten Zustand nach dem App-Start.
  Future<void> init() async {
    final saved = await _store.status();
    final lastSync = saved['lastSync'];
    final error = saved['error'] as String?;
    await _refreshState(
      lastSync: lastSync is int ? DateTime.fromMillisecondsSinceEpoch(lastSync, isUtc: true) : null,
      message: error,
    );
  }

  Future<bool> get signedIn async => (await _tokens.read()) != null;

  /// Anmeldung im Browser. Danach ist die Verbindung für alle Geräte an.
  Future<void> signIn(BrowserLauncher launch) async {
    final setup = await _store.setup();
    if (!setup.configured) {
      throw const GoogleAuthException(GoogleAuthProblem.misconfigured, 'Bitte zuerst Client-ID und Client-Secret eintragen.');
    }
    final oauth = _oauthFor(setup);
    final receiver = await LoopbackReceiver.start();
    final pkce = PkcePair.generate();
    final state = PkcePair.generate(Random.secure()).verifier.substring(0, 24);
    final url = oauth.authorizationUrl(redirectUri: receiver.redirectUri, challenge: pkce.challenge, state: state);
    final opened = await launch(url);
    if (!opened) {
      await receiver.close();
      throw const GoogleAuthException(GoogleAuthProblem.other, 'Der Browser ließ sich nicht öffnen.');
    }
    final code = await receiver.waitForCode(state: state);
    final tokens = await oauth.exchange(code: code, verifier: pkce.verifier, redirectUri: receiver.redirectUri);
    await _tokens.write(tokens.refreshToken);
    _accessToken = tokens.accessToken;
    _accessExpiry = tokens.expiresAt;
    await _store.clearSyncTokens();
    await _store.setEnabled(true);
    await _store.setStatus(error: null);
    await _refreshState();
  }

  /// Trennt Google auf allen Geräten. [keepEvents]: Google-Termine bleiben
  /// als LifeOS-Termine, sonst verschwinden sie aus LifeOS. Bei Google
  /// wird nichts gelöscht.
  Future<void> signOut({required bool keepEvents}) async {
    await _running;
    final setup = await _store.setup();
    final refresh = await _tokens.read();
    if (refresh != null && setup.configured) await _oauthFor(setup).revoke(refresh);
    await _dropLocalLogin();
    await _store.setEnabled(false);
    final db = _store.db;
    await db.transaction(() async {
      final links = await _store.links();
      for (final link in links) {
        await _store.deleteLink(link.localId);
      }
      final rows = await (db.select(db.calendarEvents)
            ..where((e) => e.calendarId.isNotNull() & e.deletedHlc.isNull()))
          .get();
      for (final row in rows) {
        if (keepEvents) {
          await _events.writeSynced(row.id, {
            'calendar': {'calendar_id': null},
          });
        } else {
          await _events.delete(row.id);
        }
      }
    });
    await _store.setStatus(error: null);
    await _refreshState();
  }

  /// Kalender ein- oder ausblenden. Ausblenden entfernt seine Termine aus
  /// LifeOS, bei Google bleiben sie.
  Future<void> setCalendarSelected(String calendarId, bool selected) async {
    await _running;
    final db = _store.db;
    await db.transaction(() async {
      await _store.setSelected(calendarId, selected);
      if (selected) return;
      for (final link in await _store.links(calendarId: calendarId)) {
        await _store.deleteLink(link.localId);
      }
      final rows = await (db.select(db.calendarEvents)
            ..where((e) => e.calendarId.equals(calendarId) & e.deletedHlc.isNull()))
          .get();
      for (final row in rows) {
        await _events.delete(row.id);
      }
      final setup = await _store.setup();
      if (setup.defaultCalendarId == calendarId) await _store.setDefaultCalendar(null);
    });
  }

  /// Ordnet alle bisherigen LifeOS-Termine dem Kalender [calendarId] zu;
  /// der nächste Abgleich lädt sie hoch. Gibt die Anzahl zurück.
  Future<int> uploadExisting(String calendarId) async {
    final db = _store.db;
    final count = await db.transaction(() async {
      final rows = await (db.select(db.calendarEvents)
            ..where((e) => e.calendarId.isNull() & e.deletedHlc.isNull()))
          .get();
      for (final row in rows) {
        await _events.writeSynced(row.id, {
          'calendar': {'calendar_id': calendarId},
        });
      }
      return rows.length;
    });
    await _store.markUploadAsked();
    return count;
  }

  /// Ein Abgleich. Läuft schon einer, wird auf ihn gewartet.
  Future<void> run() => _running ??= _run().whenComplete(() => _running = null);

  Future<void> _run() async {
    final setup = await _store.setup();
    final refresh = await _tokens.read();
    if (!setup.configured) {
      await _refreshState();
      return;
    }
    if (!setup.enabled) {
      // Ein anderes Gerät hat getrennt: eigene Anmeldung verwerfen.
      if (refresh != null) {
        await _oauthFor(setup).revoke(refresh);
        await _dropLocalLogin();
      }
      await _refreshState();
      return;
    }
    if (refresh == null) {
      await _refreshState();
      return;
    }
    _emit(GoogleSyncStatus(GoogleSyncState.syncing, lastSync: _current.lastSync));
    final problems = <String>[];
    try {
      final api = CalendarApi(_http, ({bool forceRefresh = false}) => _token(setup, forceRefresh: forceRefresh));
      final entries = await api.calendarList();
      await _store.upsertCalendars(entries);
      if (!setup.uploadAsked && setup.defaultCalendarId == null) {
        // Erste Einrichtung: neue Termine landen im Google-Hauptkalender.
        for (final entry in entries) {
          if (entry.primary && entry.writable) await _store.setDefaultCalendar(entry.id);
        }
      }
      final listed = {for (final entry in entries) entry.id};
      final calendars = [
        for (final calendar in await _store.calendars())
          if (calendar.selected && listed.contains(calendar.id)) calendar,
      ];
      for (final calendar in calendars) {
        await _pull(api, calendar);
      }
      await _push(api, calendars, problems);
      final now = _clock().toUtc();
      final message = problems.isEmpty ? null : problems.join('\n');
      await _store.setStatus(lastSync: now.millisecondsSinceEpoch, error: message);
      _emit(GoogleSyncStatus(GoogleSyncState.ready, lastSync: now, message: message));
    } on GoogleAuthException catch (error) {
      if (error.problem == GoogleAuthProblem.expired) await _dropLocalLogin();
      await _fail('$error');
    } on GoogleNetworkException catch (error) {
      await _fail('$error');
    } on GoogleApiException catch (error) {
      await _fail('$error');
    } on Object catch (error) {
      await _fail('Unerwarteter Fehler beim Abgleich: $error');
    }
  }

  Future<void> _fail(String message) async {
    final lastSync = _current.lastSync;
    await _store.setStatus(lastSync: lastSync?.millisecondsSinceEpoch, error: message);
    final signedIn = await this.signedIn;
    _emit(GoogleSyncStatus(signedIn ? GoogleSyncState.error : GoogleSyncState.signedOut, lastSync: lastSync, message: message));
  }

  // --- Abrufen ---

  Future<void> _pull(CalendarApi api, GoogleCalendarInfo calendar) async {
    var syncToken = await _store.syncToken(calendar.id, calendar.selectedSince);
    final items = <Map<String, Object?>>[];
    String? nextSyncToken;
    Future<void> fetchAll() async {
      String? pageToken;
      do {
        final page = await api.listEvents(calendar.id, syncToken: syncToken, pageToken: pageToken);
        items.addAll(page.items);
        pageToken = page.nextPageToken;
        nextSyncToken = page.nextSyncToken ?? nextSyncToken;
      } while (pageToken != null);
    }

    try {
      await fetchAll();
    } on GoogleApiException catch (error) {
      if (error.status != 410) rethrow;
      // Sync-Token ungültig: alles neu abrufen.
      syncToken = null;
      items.clear();
      await fetchAll();
    }
    final events = [for (final item in items) GoogleEventData.fromJson(item)];
    // Erst Serien und Einzeltermine, dann Ausnahmen, damit die Serie existiert.
    events.sort((a, b) => (a.isInstance ? 1 : 0) - (b.isInstance ? 1 : 0));
    await _store.db.transaction(() async {
      for (final event in events) {
        await _applyRemote(calendar, event);
      }
    });
    final token = nextSyncToken;
    if (token != null) await _store.setSyncToken(calendar.id, calendar.selectedSince, token);
  }

  /// Übernimmt eine Google-Fassung. Lokale Änderungen, die gewinnen, lädt
  /// danach der Hochladen-Schritt hoch, weil sie vom Stand abweichen.
  Future<void> _applyRemote(GoogleCalendarInfo calendar, GoogleEventData event) async {
    final found = await _store.linkByGoogleId(calendar.id, event.id);
    if (event.cancelled) {
      if (found != null && !found.isCancelledInstance) {
        await _store.deleteLink(found.localId);
        await _events.delete(found.localId);
      }
      if (event.isInstance) {
        // Merker, damit die Serie den Tag auch nach späteren Änderungen auslässt.
        await _store.saveLink(
          GoogleLink(
            localId: found?.localId ?? localEventIdFor(calendar.id, event.id),
            calendarId: calendar.id,
            googleId: event.id,
            etag: event.etag,
            base: const {
              'cancelled': {'cancelled': true},
            },
            updated: event.updated,
            seriesGoogleId: event.recurringEventId,
            originalDate: event.originalDate,
          ),
        );
        await _excludeInSeries(calendar.id, event);
      }
      return;
    }
    final link = found != null && !found.isCancelledInstance ? found : null;
    if (link != null && link.etag == event.etag) return;

    final localId =
        found?.localId ?? localIdFromGoogleId(event.id) ?? localEventIdFor(calendar.id, event.id);
    final overrides = event.isInstance ? const <String>{} : await _store.overrideDates(calendar.id, event.id);
    final google = localGroupsFromPayload(event.payload, overrideDates: overrides);
    final local = await _events.columnsOf(localId);

    if (local == null || local['deleted'] == true) {
      if (link != null) return; // lokal gelöscht: Löschen gewinnt, Hochladen löscht bei Google.
      await _events.writeSynced(localId, {
        ...google,
        'calendar': {'calendar_id': calendar.id},
      });
    } else {
      final base = link?.base;
      final merge = mergeEvent(
        local: _groupsOf(local),
        base: base == null ? null : localGroupsFromPayload(base, overrideDates: overrides),
        google: google,
        googleChanged: {
          for (final group in googleGroups)
            if (base == null || !samePayloadGroup(event.payload[group], base[group])) group,
        },
        localTimes: await _groupTimes(localId),
        googleUpdated: event.updated,
      );
      await _events.writeSynced(localId, {
        ...merge.applyLocally,
        if (local['calendar_id'] != calendar.id) 'calendar': {'calendar_id': calendar.id},
      });
      for (final MapEntry(key: group, value: conflict) in merge.conflicts.entries) {
        await _recordConflict(localId, group, conflict, event.etag);
      }
    }
    await _store.saveLink(
      GoogleLink(
        localId: localId,
        calendarId: calendar.id,
        googleId: event.id,
        etag: event.etag,
        base: event.payload,
        updated: event.updated,
        seriesGoogleId: event.recurringEventId,
        originalDate: event.originalDate,
      ),
    );
    if (event.isInstance) await _excludeInSeries(calendar.id, event);
  }

  /// Lässt den ursprünglichen Tag einer Google-Ausnahme in der Serie aus.
  Future<void> _excludeInSeries(String calendarId, GoogleEventData instance) async {
    final seriesId = instance.recurringEventId;
    final date = instance.originalDate;
    if (seriesId == null || date == null) return;
    final series = await _store.linkByGoogleId(calendarId, seriesId);
    if (series == null) return;
    final local = await _events.columnsOf(series.localId);
    if (local == null || local['deleted'] == true || local['recurrence'] == null) return;
    final dates = _decodeDates(local['exdates'] as String?);
    if (dates.contains(date)) return;
    await _events.writeSynced(series.localId, {
      'recurrence': {
        'recurrence': local['recurrence'],
        'exdates': jsonEncode(({...dates, date}.toList()..sort())),
      },
    });
  }

  // --- Hochladen ---

  Future<void> _push(CalendarApi api, List<GoogleCalendarInfo> calendars, List<String> problems) async {
    final byId = {for (final calendar in calendars) calendar.id: calendar};
    final db = _store.db;

    for (final link in await _store.links()) {
      if (link.isCancelledInstance) continue;
      final calendar = byId[link.calendarId];
      if (calendar == null) continue;
      final local = await _events.columnsOf(link.localId);
      try {
        if (local == null || local['deleted'] == true) {
          if (calendar.writable) await api.deleteEvent(calendar.id, link.googleId);
          await _store.deleteLink(link.localId);
          continue;
        }
        if (local['calendar_id'] != link.calendarId) {
          // Verschoben: erst im neuen Kalender anlegen, dann im alten
          // löschen. So sieht ein anderes Gerät den Termin nie nur gelöscht.
          final target = byId[local['calendar_id']];
          if (target != null && target.writable && link.seriesGoogleId == null) {
            await _insert(api, target, link.localId, local);
          } else {
            await _store.deleteLink(link.localId);
          }
          if (calendar.writable) await api.deleteEvent(calendar.id, link.googleId);
          continue;
        }
        if (!calendar.writable) continue;
        await _pushChanges(api, calendar, link, local);
      } on GoogleApiException catch (error) {
        if (error.isRateLimit || error.status == 401) rethrow;
        problems.add('„${local?['title'] ?? link.localId}“ ließ sich nicht abgleichen: $error');
      }
    }

    final linked = {for (final link in await _store.links()) link.localId};
    final writable = [for (final calendar in calendars) if (calendar.writable) calendar.id];
    if (writable.isEmpty) return;
    final rows = await (db.select(db.calendarEvents)
          ..where((e) => e.calendarId.isIn(writable) & e.deletedHlc.isNull()))
        .get();
    for (final row in rows) {
      if (linked.contains(row.id)) continue;
      final calendar = byId[row.calendarId]!;
      final local = await _events.columnsOf(row.id);
      if (local == null) continue;
      try {
        await _insert(api, calendar, row.id, local);
      } on GoogleApiException catch (error) {
        if (error.isRateLimit || error.status == 401) rethrow;
        problems.add('„${row.title}“ ließ sich nicht zu Google übertragen: $error');
      }
    }
  }

  Future<void> _insert(CalendarApi api, GoogleCalendarInfo calendar, String localId, Map<String, Object?> local) async {
    final googleId = googleEventIdFor(localId);
    final body = {
      'id': googleId,
      ...googleBodyFor(local, googleGroups, timeZone: calendar.timeZone),
    };
    Map<String, Object?> created;
    try {
      created = await api.insertEvent(calendar.id, body);
    } on GoogleApiException catch (error) {
      if (error.status != 409) rethrow;
      // Gibt es schon: von einem anderen Gerät angelegt oder früher gelöscht.
      final existing = GoogleEventData.fromJson(await api.getEvent(calendar.id, googleId));
      if (!existing.cancelled) {
        await _applyRemote(calendar, existing);
        final link = await _store.link(localId);
        final fresh = await _events.columnsOf(localId);
        if (link != null && fresh != null && fresh['deleted'] != true) {
          await _pushChanges(api, calendar, link, fresh);
        }
        return;
      }
      created = await api.patchEvent(calendar.id, googleId, {...body..remove('id'), 'status': 'confirmed'});
    }
    final data = GoogleEventData.fromJson(created);
    await _store.saveLink(
      GoogleLink(
        localId: localId,
        calendarId: calendar.id,
        googleId: googleId,
        etag: data.etag,
        base: data.payload,
        updated: data.updated,
      ),
    );
  }

  /// Lädt die lokal geänderten Gruppen hoch. Hat Google inzwischen
  /// geändert (412), wird abgeglichen und einmal erneut versucht.
  Future<void> _pushChanges(
    CalendarApi api,
    GoogleCalendarInfo calendar,
    GoogleLink link,
    Map<String, Object?> local, {
    bool retried = false,
  }) async {
    final overrides =
        link.seriesGoogleId == null ? await _store.overrideDates(calendar.id, link.googleId) : const <String>{};
    final base = link.base;
    final localGroups = _groupsOf(local);
    final baseLocal = base == null ? null : localGroupsFromPayload(base, overrideDates: overrides);
    final changed = [
      for (final group in googleGroups)
        if (baseLocal == null || !sameLocalGroup(group, localGroups[group], baseLocal[group])) group,
    ];
    if (changed.isEmpty) return;
    final body = googleBodyFor(
      local,
      changed,
      timeZone: calendar.timeZone,
      otherLines: link.otherLines,
      skipExdates: overrides,
    );
    try {
      final updated = GoogleEventData.fromJson(await api.patchEvent(calendar.id, link.googleId, body, etag: link.etag));
      await _store.saveLink(link.copyWith(etag: updated.etag, base: updated.payload, updated: updated.updated));
    } on GoogleApiException catch (error) {
      if (error.status == 404 || error.status == 410) {
        // Bei Google gelöscht: Löschen gewinnt.
        await _store.deleteLink(link.localId);
        await _events.delete(link.localId);
        return;
      }
      if (error.status != 412 || retried) rethrow;
      final fresh = GoogleEventData.fromJson(await api.getEvent(calendar.id, link.googleId));
      await _applyRemote(calendar, fresh);
      final newLink = await _store.link(link.localId);
      final newLocal = await _events.columnsOf(link.localId);
      if (newLink == null || newLocal == null || newLocal['deleted'] == true) return;
      await _pushChanges(api, calendar, newLink, newLocal, retried: true);
    }
  }

  // --- Hilfen ---

  LocalGroups _groupsOf(Map<String, Object?> columns) => {
        for (final group in googleGroups)
          group: {for (final column in EventRepository.fieldGroups[group]!) column: columns[column]},
      };

  Future<Map<String, DateTime>> _groupTimes(String localId) async {
    final db = _store.db;
    final rows = await (db.select(db.rowClocks)
          ..where((c) => c.entity.equals(EventRepository.entity) & c.recordId.equals(localId)))
        .get();
    final result = <String, DateTime>{};
    for (final row in rows) {
      try {
        result[row.fieldGroup] = DateTime.fromMillisecondsSinceEpoch(Hlc.parse(row.hlc).millis, isUtc: true);
      } on FormatException {
        continue;
      }
    }
    return result;
  }

  Future<void> _recordConflict(String localId, String group, GroupConflict conflict, String etag) async {
    final db = _store.db;
    final clock = await (db.select(db.rowClocks)
          ..where((c) =>
              c.entity.equals(EventRepository.entity) & c.recordId.equals(localId) & c.fieldGroup.equals(group)))
        .getSingleOrNull();
    final localHlc = clock?.hlc ?? 'lokal';
    final googleMark = '$googleConflictMarker$etag';
    final losing = conflict.googleLost ? googleMark : localHlc;
    final winning = conflict.googleLost ? localHlc : googleMark;
    await db.into(db.syncConflicts).insert(
          SyncConflictsCompanion.insert(
            id: Ids.deterministic('conflict', '${EventRepository.entity}|$localId|$group|$losing|$winning'),
            entity: EventRepository.entity,
            recordId: localId,
            fieldGroup: group,
            losingValues: jsonEncode(conflict.losing),
            losingHlc: losing,
            winningHlc: winning,
            createdAt: _clock().toUtc().millisecondsSinceEpoch,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  }

  GoogleOAuth _oauthFor(GoogleSetup setup) {
    final key = '${setup.clientId}|${setup.clientSecret}';
    if (_oauth == null || _oauthKey != key) {
      _oauth = GoogleOAuth(_http, clientId: setup.clientId, clientSecret: setup.clientSecret, clock: _clock);
      _oauthKey = key;
      _accessToken = null;
    }
    return _oauth!;
  }

  Future<String> _token(GoogleSetup setup, {required bool forceRefresh}) async {
    final oauth = _oauthFor(setup);
    final expiry = _accessExpiry;
    final cached = _accessToken;
    if (!forceRefresh && cached != null && expiry != null && _clock().toUtc().isBefore(expiry)) return cached;
    final refresh = await _tokens.read();
    if (refresh == null) {
      throw const GoogleAuthException(GoogleAuthProblem.expired, 'Dieses Gerät ist nicht bei Google angemeldet.');
    }
    final fresh = await oauth.refresh(refresh);
    _accessToken = fresh.accessToken;
    _accessExpiry = fresh.expiresAt;
    return fresh.accessToken;
  }

  Future<void> _dropLocalLogin() async {
    await _tokens.delete();
    _accessToken = null;
    _accessExpiry = null;
    await _store.clearSyncTokens();
  }

  Future<void> _refreshState({DateTime? lastSync, String? message}) async {
    final setup = await _store.setup();
    final signedIn = await this.signedIn;
    final state = !setup.configured
        ? GoogleSyncState.notConfigured
        : (!signedIn || !setup.enabled)
            ? GoogleSyncState.signedOut
            : (message != null ? GoogleSyncState.error : GoogleSyncState.ready);
    _emit(GoogleSyncStatus(state, lastSync: lastSync ?? _current.lastSync, message: message));
  }

  void _emit(GoogleSyncStatus status) {
    _current = status;
    _status.add(status);
  }

  static List<String> _decodeDates(String? json) {
    if (json == null || json.isEmpty) return const [];
    try {
      final decoded = jsonDecode(json);
      if (decoded is List) return [for (final item in decoded) if (item is String) item];
    } on FormatException {
      return const [];
    }
    return const [];
  }

  Future<void> dispose() => _status.close();
}
