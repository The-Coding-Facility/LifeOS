import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'api.dart';
import 'mapping.dart';

/// Einstellungen der Google-Anbindung (synchronisiert, ohne Tokens).
class GoogleSetup {
  const GoogleSetup({
    this.clientId = '',
    this.clientSecret = '',
    this.defaultCalendarId,
    this.enabled = false,
    this.uploadAsked = false,
  });

  final String clientId;
  final String clientSecret;

  /// Kalender für neue Termine; `null` = LifeOS.
  final String? defaultCalendarId;

  /// Verbindung an (auf allen Geräten). Aus = „Trennen“.
  final bool enabled;
  final bool uploadAsked;

  bool get configured => clientId.trim().isNotEmpty && clientSecret.trim().isNotEmpty;
}

/// Ein Google-Kalender des Kontos.
class GoogleCalendarInfo {
  const GoogleCalendarInfo({
    required this.id,
    required this.name,
    required this.color,
    required this.accessRole,
    required this.timeZone,
    required this.isPrimary,
    required this.selected,
    required this.selectedSince,
  });

  final String id;
  final String name;

  /// `#rrggbb` oder leer.
  final String color;
  final String accessRole;
  final String timeZone;
  final bool isPrimary;
  final bool selected;
  final int selectedSince;

  bool get writable => accessRole == 'owner' || accessRole == 'writer';

  /// Farbe als ARGB, `null` ohne gültige Angabe.
  int? get colorValue {
    final hex = color.startsWith('#') ? color.substring(1) : color;
    if (hex.length != 6) return null;
    final value = int.tryParse(hex, radix: 16);
    return value == null ? null : 0xFF000000 | value;
  }
}

/// Verknüpfung eines lokalen Termins mit einem Google-Event.
class GoogleLink {
  const GoogleLink({
    required this.localId,
    required this.calendarId,
    required this.googleId,
    required this.etag,
    required this.base,
    required this.updated,
    this.seriesGoogleId,
    this.originalDate,
  });

  final String localId;
  final String calendarId;
  final String googleId;
  final String etag;

  /// Zuletzt abgeglichener Google-Stand; `null` = noch keiner.
  final GooglePayload? base;
  final DateTime updated;
  final String? seriesGoogleId;
  final String? originalDate;

  GoogleLink copyWith({String? etag, GooglePayload? base, DateTime? updated}) => GoogleLink(
        localId: localId,
        calendarId: calendarId,
        googleId: googleId,
        etag: etag ?? this.etag,
        base: base ?? this.base,
        updated: updated ?? this.updated,
        seriesGoogleId: seriesGoogleId,
        originalDate: originalDate,
      );

  /// Merker für einen bei Google abgesagten Einzeltermin einer Serie. Er
  /// hat keinen lokalen Termin; die Serie lässt den Tag dauerhaft aus.
  bool get isCancelledInstance => base?['cancelled'] != null;

  /// Nicht von LifeOS bearbeitbare Regelzeilen aus dem letzten Stand.
  List<String> get otherLines => [
        for (final line in (base?['recurrence']?['other'] as List? ?? const [])) '$line',
      ];
}

/// Zugriff auf die Google-Tabellen und gerätebezogene Werte.
class GoogleStore {
  GoogleStore(this.db, ChangeRecorder recorder, {int Function()? clock})
      : _writer = RecordWriter(db, recorder),
        _meta = LocalMetaStore(db),
        _clock = clock ?? (() => DateTime.now().toUtc().millisecondsSinceEpoch);

  static const String configId = 'google';
  static const String _syncPrefix = 'google.sync.';
  static const String _statusKey = 'google.status';
  static const String _accountKey = 'google.account';

  final LifeosDatabase db;
  final RecordWriter _writer;
  final LocalMetaStore _meta;
  final int Function() _clock;

  // --- Einstellungen ---

  Stream<GoogleSetup> watchSetup() {
    final query = db.select(db.googleConfig)
      ..where((row) => row.id.equals(configId) & row.deletedHlc.isNull());
    return query.watchSingleOrNull().map(_setupOf);
  }

  Future<GoogleSetup> setup() async {
    final query = db.select(db.googleConfig)
      ..where((row) => row.id.equals(configId) & row.deletedHlc.isNull());
    return _setupOf(await query.getSingleOrNull());
  }

  Future<void> saveClient(String clientId, String clientSecret) => _writeConfig({
        'client': {'client_id': clientId.trim(), 'client_secret': clientSecret.trim()},
      });

  Future<void> setEnabled(bool enabled) => _writeConfig({
        'state': {'enabled': enabled},
      });

  Future<void> setDefaultCalendar(String? calendarId) => _writeConfig({
        'defaults': {'default_calendar_id': calendarId},
      });

  Future<void> markUploadAsked() => _writeConfig({
        'upload': {'upload_asked': true},
      });

  Future<void> _writeConfig(Map<String, Map<String, Object?>> groups) {
    return db.transaction(() async {
      final row = await (db.select(db.googleConfig)..where((r) => r.id.equals(configId))).getSingleOrNull();
      if (row == null) {
        await _writer.insert('google_config', db.googleConfig, configId, groups);
      } else if (row.deletedHlc != null) {
        await _writer.revive('google_config', db.googleConfig, configId, groups);
      } else {
        final current = {
          'client_id': row.clientId,
          'client_secret': row.clientSecret,
          'default_calendar_id': row.defaultCalendarId,
          'enabled': row.enabled,
          'upload_asked': row.uploadAsked,
        };
        final changed = {
          for (final MapEntry(key: group, value: values) in groups.entries)
            if (values.entries.any((entry) => current[entry.key] != entry.value)) group: values,
        };
        await _writer.update('google_config', db.googleConfig, configId, changed);
      }
    });
  }

  static GoogleSetup _setupOf(GoogleConfigRow? row) => row == null
      ? const GoogleSetup()
      : GoogleSetup(
          clientId: row.clientId,
          clientSecret: row.clientSecret,
          defaultCalendarId: row.defaultCalendarId,
          enabled: row.enabled,
          uploadAsked: row.uploadAsked,
        );

  // --- Kalenderliste ---

  Stream<List<GoogleCalendarInfo>> watchCalendars() {
    final query = db.select(db.googleCalendars)
      ..where((row) => row.deletedHlc.isNull())
      ..orderBy([(row) => OrderingTerm.desc(row.isPrimary), (row) => OrderingTerm.asc(row.name)]);
    return query.watch().map((rows) => rows.map(_calendarOf).toList(growable: false));
  }

  Future<List<GoogleCalendarInfo>> calendars() async {
    final query = db.select(db.googleCalendars)..where((row) => row.deletedHlc.isNull());
    return (await query.get()).map(_calendarOf).toList(growable: false);
  }

  /// Übernimmt die Kalenderliste von Google. Neue Kalender sind aus, nur
  /// der Hauptkalender ist anfangs an.
  Future<void> upsertCalendars(List<GoogleCalendarEntry> entries) {
    return db.transaction(() async {
      for (final entry in entries) {
        final info = {
          'name': entry.name,
          'color': entry.color,
          'access_role': entry.accessRole,
          'time_zone': entry.timeZone,
          'is_primary': entry.primary,
        };
        final row = await (db.select(db.googleCalendars)..where((r) => r.id.equals(entry.id))).getSingleOrNull();
        if (row == null || row.deletedHlc != null) {
          final groups = {
            'info': info,
            'selected': {'selected': entry.primary, 'selected_since': entry.primary ? _clock() : 0},
          };
          if (row == null) {
            await _writer.insert('google_calendars', db.googleCalendars, entry.id, groups);
          } else {
            await _writer.revive('google_calendars', db.googleCalendars, entry.id, groups);
          }
          continue;
        }
        final current = {
          'name': row.name,
          'color': row.color,
          'access_role': row.accessRole,
          'time_zone': row.timeZone,
          'is_primary': row.isPrimary,
        };
        if (info.entries.any((e) => current[e.key] != e.value)) {
          await _writer.update('google_calendars', db.googleCalendars, entry.id, {'info': info});
        }
      }
    });
  }

  Future<void> setSelected(String calendarId, bool selected) {
    return db.transaction(() async {
      final row = await (db.select(db.googleCalendars)..where((r) => r.id.equals(calendarId))).getSingleOrNull();
      if (row == null || row.selected == selected) return;
      await _writer.update('google_calendars', db.googleCalendars, calendarId, {
        'selected': {'selected': selected, 'selected_since': selected ? _clock() : row.selectedSince},
      });
    });
  }

  static GoogleCalendarInfo _calendarOf(GoogleCalendarRow row) => GoogleCalendarInfo(
        id: row.id,
        name: row.name,
        color: row.color,
        accessRole: row.accessRole,
        timeZone: row.timeZone,
        isPrimary: row.isPrimary,
        selected: row.selected,
        selectedSince: row.selectedSince,
      );

  // --- Verknüpfungen ---

  Future<GoogleLink?> link(String localId) async {
    final query = db.select(db.googleLinks)..where((r) => r.id.equals(localId) & r.deletedHlc.isNull());
    final row = await query.getSingleOrNull();
    return row == null ? null : _linkOf(row);
  }

  Future<GoogleLink?> linkByGoogleId(String calendarId, String googleId) async {
    final query = db.select(db.googleLinks)
      ..where((r) => r.calendarId.equals(calendarId) & r.googleId.equals(googleId) & r.deletedHlc.isNull())
      ..limit(1);
    final row = await query.getSingleOrNull();
    return row == null ? null : _linkOf(row);
  }

  /// Aktive Verknüpfungen, optional nur eines Kalenders.
  Future<List<GoogleLink>> links({String? calendarId}) async {
    final query = db.select(db.googleLinks)..where((r) => r.deletedHlc.isNull());
    if (calendarId != null) query.where((r) => r.calendarId.equals(calendarId));
    return (await query.get()).map(_linkOf).toList(growable: false);
  }

  /// Tage, an denen eine Ausnahme der Serie [seriesGoogleId] existiert.
  Future<Set<String>> overrideDates(String calendarId, String seriesGoogleId) async {
    final query = db.select(db.googleLinks)
      ..where((r) => r.calendarId.equals(calendarId) & r.seriesGoogleId.equals(seriesGoogleId) & r.deletedHlc.isNull());
    return {
      for (final row in await query.get())
        if (row.originalDate != null) row.originalDate!,
    };
  }

  Future<void> saveLink(GoogleLink link) {
    final values = {
      'link': {
        'calendar_id': link.calendarId,
        'google_id': link.googleId,
        'etag': link.etag,
        'base': jsonEncode(link.base ?? const {}),
        'series_google_id': link.seriesGoogleId,
        'original_date': link.originalDate,
        'updated': link.updated.millisecondsSinceEpoch,
      },
    };
    return db.transaction(() async {
      final row = await (db.select(db.googleLinks)..where((r) => r.id.equals(link.localId))).getSingleOrNull();
      if (row == null) {
        await _writer.insert('google_links', db.googleLinks, link.localId, values);
      } else if (row.deletedHlc != null) {
        await _writer.revive('google_links', db.googleLinks, link.localId, values);
      } else {
        final current = {
          'calendar_id': row.calendarId,
          'google_id': row.googleId,
          'etag': row.etag,
          'base': row.base,
          'series_google_id': row.seriesGoogleId,
          'original_date': row.originalDate,
          'updated': row.updated,
        };
        if (values['link']!.entries.any((e) => current[e.key] != e.value)) {
          await _writer.update('google_links', db.googleLinks, link.localId, values);
        }
      }
    });
  }

  Future<void> deleteLink(String localId) => _writer.delete('google_links', db.googleLinks, localId);

  static GoogleLink _linkOf(GoogleLinkRow row) {
    GooglePayload? base;
    try {
      final decoded = jsonDecode(row.base);
      if (decoded is Map && decoded.isNotEmpty) {
        base = {
          for (final MapEntry(:key, :value) in decoded.entries)
            if (value is Map) '$key': Map<String, Object?>.from(value),
        };
      }
    } on FormatException {
      base = null;
    }
    return GoogleLink(
      localId: row.id,
      calendarId: row.calendarId,
      googleId: row.googleId,
      etag: row.etag,
      base: base,
      updated: DateTime.fromMillisecondsSinceEpoch(row.updated, isUtc: true),
      seriesGoogleId: row.seriesGoogleId,
      originalDate: row.originalDate,
    );
  }

  // --- Gerätebezogen (nie synchronisiert) ---

  /// Sync-Token des Kalenders, nur gültig für dieselbe Einschaltzeit.
  Future<String?> syncToken(String calendarId, int selectedSince) async {
    final raw = await _meta.get('$_syncPrefix$calendarId');
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['since'] == selectedSince) return decoded['token'] as String?;
    } on FormatException {
      return null;
    }
    return null;
  }

  Future<void> setSyncToken(String calendarId, int selectedSince, String token) =>
      _meta.set('$_syncPrefix$calendarId', jsonEncode({'since': selectedSince, 'token': token}));

  Future<void> clearSyncTokens() async {
    await (db.delete(db.localMeta)..where((r) => r.metaKey.like('$_syncPrefix%'))).go();
  }

  Future<Map<String, Object?>> status() async {
    final raw = await _meta.get(_statusKey);
    if (raw == null) return const {};
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, Object?>.from(decoded) : const {};
    } on FormatException {
      return const {};
    }
  }

  Future<void> setStatus({int? lastSync, String? error}) =>
      _meta.set(_statusKey, jsonEncode({'lastSync': lastSync, 'error': error}));

  Future<String?> account() => _meta.get(_accountKey);

  Future<void> setAccount(String? account) =>
      account == null ? _meta.remove(_accountKey) : _meta.set(_accountKey, account);
}
