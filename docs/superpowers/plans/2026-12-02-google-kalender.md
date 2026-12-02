# Google Kalender Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** LifeOS 0.10.0 gleicht Termine in beide Richtungen mit Google Kalender ab, ohne Duplikate, abschaltbar.

**Architecture:** Neues Paket `lifeos_google_calendar` mit reinem Dart-Kern (IDs, Umrechnung, Drei-Wege-Abgleich, OAuth, API-Client hinter `GoogleHttp`) und einem Abgleich, der über `EventRepository` und `RecordWriter` schreibt. Der Kalender kennt Google nur über Provider (Kalenderquellen, Standard-Kalender, Abgleich-Knopf). Die App liefert Browser, HTTP und Schlüsselspeicher.

**Tech Stack:** Flutter 3.50 / Dart, Drift 2.35, Riverpod 3, `rrule` ^0.2.18, `crypto` ^3.0.3, `url_launcher` ^6.3.3, `flutter_secure_storage` ^11.2.0.

**Spec:** `docs/superpowers/specs/2026-12-02-google-kalender-design.md`

## Global Constraints

- Kein Netzwerkzugriff zu Google, solange nicht eingerichtet, `enabled` und angemeldet.
- Tokens nie in synchronisierten Tabellen; nur Schlüsselspeicher.
- Scopes genau: `https://www.googleapis.com/auth/calendar.events https://www.googleapis.com/auth/calendar.calendarlist.readonly`.
- Google-Event-ID lokal erzeugter Termine: base32hex (Alphabet `0123456789abcdefghijklmnopqrstuv`, ohne Auffüllzeichen) der UTF-8-Bytes der lokalen ID.
- Lokale ID importierter Termine: `Ids.deterministic('google_event', '$calendarId|$googleId')`.
- Updates nur per PATCH mit den eigenen Feldern (summary, description, location, start, end, recurrence) und `If-Match`.
- Texte auf Deutsch; Fehlermeldungen in Klartext.
- CI ist der Compiler: Top-Level-Namen paketübergreifend eindeutig halten; Drift-Operatoren brauchen `package:drift/drift.dart`; Funktionen, die als Future scheitern sollen, sind `async`.

## Review Focus

1. Ganztägige Termine über Monats- und Jahresgrenzen (exklusives Ende) – Test in Task 3.
2. Ausnahme-Instanz kommt vor ihrem Haupttermin an (Seitenwechsel) – Sortierung + Test in Task 5.
3. Kalender abwählen / Trennen löscht nie bei Google – Test in Task 5 zählt DELETE-Aufrufe.
4. Zwei Geräte gleichen denselben neuen Termin ab → genau ein Google-Event – Test in Task 5 (409-Pfad).
5. Komplexe Regel bleibt beim Speichern anderer Felder unverändert – Test in Task 2 (Repository) und Task 3 (kein PATCH der Wiederholung).

---

### Task 1: Schema 10, Sync-Schemas, Konflikt-Beschriftungen

**Files:** Modify `packages/persistence/lib/src/tables.dart`, `database.dart` (schemaVersion 10, `if (from < 10)`), `packages/persistence/test/migration_test.dart`, `packages/sync/lib/src/entity_schema.dart`, `packages/sync/lib/src/conflicts.dart`, `packages/sync/test/conflicts_test.dart`.

**Interfaces – Produces:**
- `calendar_events.calendar_id` (nullable text).
- Tabellen `GoogleConfig` (`GoogleConfigRow`), `GoogleCalendars` (`GoogleCalendarRow`), `GoogleLinks` (`GoogleLinkRow`) mit den Spalten aus der Spec; alle `SyncColumns`.
- Entity-Schemas: `calendar_events` Gruppe `calendar: [calendar_id]`; `google_config` (`client: [client_id, client_secret]`, `defaults: [default_calendar_id]`, `state: [enabled]`, `upload: [upload_asked]`); `google_calendars` (`info: [name, color, access_role, time_zone, is_primary]`, `selected: [selected, selected_since]`); `google_links` (`link: [calendar_id, google_id, etag, base, series_google_id, original_date, updated]`).
- `ConflictItem.currentLabel` / `otherLabel`: „Google-Version“, wenn `winning_hlc`/`losing_hlc` mit `google:` beginnt, sonst „Angezeigt“ / „Andere Version“; die jeweils andere Seite „LifeOS-Version“.

- [ ] Test: Migration 9 → 10 legt die drei Tabellen und die Spalte an (`v10Tables`).
- [ ] Test: Konflikt mit `losing_hlc = 'google:…'` hat `otherLabel == 'Google-Version'`, `currentLabel == 'LifeOS-Version'`.
- [ ] Implementieren, CI-Lauf, Commit.

### Task 2: Kalender – Kalenderquelle, komplexe Wiederholung, Sync-Schreibzugriff

**Files:** `packages/features/calendar/lib/src/model/event.dart`, `model/recurrence.dart`, `occurrences.dart`, `event_repository.dart`, `providers.dart`, `ui/event_editor_page.dart`, `ui/event_chip.dart`, `ui/calendar_page.dart`, `pubspec.yaml` (+ `rrule`), Tests `occurrences_test.dart`, `event_repository_test.dart`.

**Interfaces – Produces:**
- `CalendarEvent.calendarId`, `EventDraft.calendarId` (String?, null = LifeOS).
- `Recurrence.rrule` (String?, kompletter `RRULE:`-Text einer komplexen Regel); `Recurrence.isComplex`; `describe()` → „Komplexe Wiederholung“ bei komplexen.
- `expandOccurrences` nutzt für komplexe Regeln `rrule` (Wanduhrzeit als UTC behandelt), `exdates` gelten weiter.
- `EventRepository.writeSynced(String id, Map<String, Map<String, Object?>> groups)` – legt an, belebt wieder oder ändert; protokolliert nur geänderte Gruppen. `EventRepository.columnsOf(String id)` → aktuelle Spalten oder null (auch gelöschte mit `deleted: true`). Gruppe `calendar`.
- Provider: `CalendarSource {id, name, colorValue, writable}`, `calendarSourcesProvider` (StreamProvider<List<CalendarSource>>, Standard leer), `defaultCalendarIdProvider` (StreamProvider<String?>, Standard null), `calendarSyncActionProvider` (Provider<Future<void> Function()?>, Standard null).
- Editor: Dropdown „Kalender“, wenn Quellen vorhanden; Nur-Lesen bei nicht beschreibbarer Quelle; komplexe Wiederholung nur als Text. Chip-Farbe: Tag → Kalenderfarbe → Primär.

- [ ] Tests: komplexe Regel `FREQ=MONTHLY;BYDAY=2MO` liefert 2. Montage; `exdates` greifen; `writeSynced` legt an/ändert/belebt; Speichern anderer Felder lässt `rrule` unverändert; `calendar_id` wird gespeichert.
- [ ] Implementieren, Commit.

### Task 3: Google-Kern – IDs, Umrechnung, Drei-Wege-Abgleich

**Files:** Create `packages/features/google_calendar/` (pubspec, `lib/lifeos_google_calendar.dart`, `lib/src/ids.dart`, `lib/src/mapping.dart`, `lib/src/merge.dart`), Tests `test/mapping_test.dart`, `test/merge_test.dart`. Root `pubspec.yaml` workspace + `tool/test.ps1`.

**Interfaces – Produces:**
- `String googleEventIdFor(String localId)`, `String localEventIdFor(String calendarId, String googleId)`.
- `typedef GooglePayload = Map<String, Object?>` (normalisiert je Gruppe: `title`, `details`, `time`, `recurrence`).
- `GooglePayload normalizeGoogleEvent(Map<String, Object?> json)`; `Map<String, Map<String, Object?>> localGroupsFromPayload(GooglePayload p, {Set<String> overrideDates})`; `Map<String, Object?> googleBodyFor(Map<String, Object?> localColumns, Set<String> groups, {required String timeZone, Set<String> skipExdates})`; `GooglePayload payloadFromLocal(...)` für Vergleich.
- `String htmlToText(String html)`; RRULE ↔ `Recurrence`-JSON inkl. COUNT → UNTIL.
- `MergeResult mergeEvent({required GooglePayload? base, required Map<String, Map<String,Object?>> local, required GooglePayload google, required Map<String, DateTime> localTimes, required DateTime googleUpdated})` mit `applyLocally` (Gruppe → lokale Werte), `pushGroups` (Set), `conflicts` (Gruppe → (verlierende Werte, googleLost)).

- [ ] Tests (Review Focus 1, 5) und Merge-Fälle aus der Spec; Commit.

### Task 4: Anmeldung und API-Client

**Files:** `lib/src/http.dart`, `lib/src/oauth.dart`, `lib/src/api.dart`, Tests `test/oauth_test.dart`, `test/api_test.dart`.

**Interfaces – Produces:**
- `abstract class GoogleHttp { Future<GoogleResponse> send(String method, Uri url, {Map<String,String> headers, String? body}); }`, `IoGoogleHttp`.
- `GoogleOAuth(http, {clientId, clientSecret})`: `PkcePair.generate()`, `Uri authorizationUrl({redirect, challenge, state})`, `Future<GoogleTokens> exchange(code, verifier, redirect)`, `Future<String> refresh(refreshToken)`, `Future<void> revoke(token)`; `LoopbackReceiver.start()` → `redirectUri`, `Future<Map<String,String>> waitForCode`.
- `GoogleAuthException` (`expired`, `cancelled`, `network`, `other`).
- `CalendarApi(http, accessToken: Future<String> Function({bool forceRefresh}))`: `calendarList()`, `listEvents(calendarId, {syncToken, pageToken})` → `EventPage {items, nextPageToken, nextSyncToken}`, `getEvent`, `insertEvent`, `patchEvent(…, etag)`, `deleteEvent(…, etag?)`, `instanceId(calendarId, eventId, originalDate)`; `GoogleApiException(status)`.

- [ ] Tests: URL enthält PKCE/Scopes/Loopback; Loopback liefert Code und prüft `state`; Token-Tausch-Formular; 401 → Erneuern → Wiederholung; 410/412/409 als Status.
- [ ] Commit.

### Task 5: Speicher und Abgleich

**Files:** `lib/src/google_store.dart`, `lib/src/google_sync.dart`, `test/fake_google.dart`, `test/google_sync_test.dart`.

**Interfaces – Consumes:** Task 1–4. **Produces:**
- `GoogleStore(db, recorder, meta)`: `watchConfig()`, `saveClient`, `setDefaultCalendar`, `setEnabled`, `markUploadAsked`, `watchCalendars()`, `setSelected`, `upsertCalendars`, Links lesen/schreiben, Sync-Token/Status je Gerät.
- `GoogleTokenStore` (Port: `read/write/delete`).
- `GoogleCalendarSync(store, events, tokens, http, {clock})`: `Future<SyncOutcome> run()`, `Future<void> signIn(BrowserLauncher)`, `Future<void> signOut({required bool keepEvents})`, `Future<int> uploadExisting()`, `Stream<GoogleSyncStatus> status`.
- Fake-Server mit Kalendern, Events, ETags, Sync-Tokens, Fehlerinjektion und Aufrufzähler.

- [ ] Tests: Erstimport, Inkrement, 410, Anlegen + 409 von zweitem Gerät, PATCH + 412, Löschen beidseitig, Ausnahmen inkl. falscher Reihenfolge, abgesagte Instanz, Kalenderwechsel, Abwählen und Trennen ohne DELETE, Konflikt mit späterem Gewinner, ohne Anmeldung keine Aufrufe.
- [ ] Commit.

### Task 6: Oberfläche und App

**Files:** `lib/src/providers.dart`, `lib/src/ui/google_settings_page.dart`; App: `pubspec.yaml` (0.10.0+10, `lifeos_google_calendar`, `url_launcher`, `flutter_secure_storage`), `bootstrap.dart`, `main.dart`, `router.dart` (`Routes.google = '/einstellungen/google'`), `settings_page.dart` (Eintrag + echte Versionsnummer), `app.dart` (Abgleich beim Zurückkehren), `devices/conflicts_page.dart` (Beschriftungen), Android-Manifest-`queries` für https; README, ADR-0012.

- [ ] Widget-Test Einstellungsseite (nicht eingerichtet → Felder; eingerichtet ohne Anmeldung → Knopf).
- [ ] CI grün, Merge, Artifacts prüfen.
