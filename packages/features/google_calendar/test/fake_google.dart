import 'dart:convert';

import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';

/// Ein Kalender im Fake-Google.
class FakeCalendar {
  FakeCalendar(this.id, {this.name = 'Kalender', this.accessRole = 'owner', this.primary = false, this.color = '#4285f4'});

  final String id;
  final String name;
  final String accessRole;
  final bool primary;
  final String color;

  /// Event-ID → Event (vollständiges JSON wie bei Google).
  final Map<String, Map<String, Object?>> events = {};

  /// Event-ID → Änderungsstand, für Sync-Tokens.
  final Map<String, int> changedAt = {};
  int version = 0;
}

/// Nachgebautes Google (Token-Endpunkt und Calendar API v3) für Tests.
/// Zählt alle Aufrufe in [calls] als `METHODE Pfad`.
class FakeGoogle implements GoogleHttp {
  FakeGoogle({this.pageSize = 100});

  final int pageSize;
  final Map<String, FakeCalendar> calendars = {};
  final List<String> calls = [];
  final Set<String> revoked = {};
  final Set<String> invalidSyncTokens = {};
  var now = DateTime.utc(2026, 12, 1, 12);
  var accessToken = 'access-1';
  var refreshToken = 'refresh-1';
  var grantedScope = googleScopes;
  var refreshRevoked = false;
  var _tokens = 1;
  var _etags = 0;

  /// Nächster Kalender-API-Aufruf antwortet mit diesem Status.
  int? failNextApiWith;

  /// Wird vor jedem Aufruf gerufen, z. B. um ein anderes Gerät dazwischen
  /// schreiben zu lassen.
  void Function(String method, Uri url)? onRequest;

  FakeCalendar addCalendar(String id, {String name = 'Kalender', String accessRole = 'owner', bool primary = false}) =>
      calendars[id] = FakeCalendar(id, name: name, accessRole: accessRole, primary: primary);

  /// Legt ein Event „von Google aus“ an oder ändert es (wie im Web).
  Map<String, Object?> put(String calendarId, Map<String, Object?> event) {
    final calendar = calendars[calendarId]!;
    final id = event['id']! as String;
    final merged = {...?calendar.events[id], ...event, 'status': event['status'] ?? 'confirmed'};
    _touch(calendar, id, merged);
    return merged;
  }

  /// Löscht „von Google aus“.
  void cancel(String calendarId, String id) {
    final calendar = calendars[calendarId]!;
    _touch(calendar, id, {...calendar.events[id]!, 'status': 'cancelled'});
  }

  Map<String, Object?>? event(String calendarId, String id) => calendars[calendarId]!.events[id];

  int count(String call) => calls.where((entry) => entry.startsWith(call)).length;

  void _touch(FakeCalendar calendar, String id, Map<String, Object?> event) {
    calendar.version++;
    _etags++;
    now = now.add(const Duration(seconds: 1));
    calendar.events[id] = {...event, 'etag': '"e$_etags"', 'updated': now.toIso8601String()};
    calendar.changedAt[id] = calendar.version;
  }

  @override
  Future<GoogleResponse> send(String method, Uri url, {Map<String, String> headers = const {}, String? body}) async {
    calls.add('$method ${url.path}');
    onRequest?.call(method, url);
    if (url.host == 'oauth2.googleapis.com') return _oauth(url, body ?? '');
    if (headers['authorization'] != 'Bearer $accessToken') return _error(401, 'authError');
    final fail = failNextApiWith;
    if (fail != null) {
      failNextApiWith = null;
      return _error(fail, fail == 403 ? 'rateLimitExceeded' : 'failed');
    }
    final segments = url.pathSegments;
    if (segments.length == 5 && segments[2] == 'users' && segments[4] == 'calendarList') {
      return _ok({
        'items': [
          for (final calendar in calendars.values)
            {
              'id': calendar.id,
              'summary': calendar.name,
              'backgroundColor': calendar.color,
              'accessRole': calendar.accessRole,
              'timeZone': 'Europe/Berlin',
              if (calendar.primary) 'primary': true,
            },
        ],
      });
    }
    if (segments.length < 5 || segments[2] != 'calendars' || segments[4] != 'events') return _error(404, 'notFound');
    final calendar = calendars[segments[3]];
    if (calendar == null) return _error(404, 'notFound');
    final eventId = segments.length > 5 ? segments[5] : null;
    final payload = body == null ? const <String, Object?>{} : Map<String, Object?>.from(jsonDecode(body) as Map);

    switch ((method, eventId)) {
      case ('GET', null):
        return _list(calendar, url.queryParameters);
      case ('GET', final String id):
        final event = calendar.events[id];
        return event == null ? _error(404, 'notFound') : _ok(event);
      case ('POST', null):
        final id = payload['id'] as String? ?? 'g${calendar.events.length + 1}';
        if (calendar.events.containsKey(id)) return _error(409, 'duplicate');
        _touch(calendar, id, {..._clean(payload), 'id': id, 'status': 'confirmed'});
        return _ok(calendar.events[id]!);
      case ('PATCH', final String id):
        final event = calendar.events[id];
        if (event == null) return _error(404, 'notFound');
        final ifMatch = headers['if-match'];
        if (ifMatch != null && ifMatch != event['etag']) return _error(412, 'conditionNotMet');
        _touch(calendar, id, {...event, ..._clean(payload)});
        return _ok(calendar.events[id]!);
      case ('DELETE', final String id):
        final event = calendar.events[id];
        if (event == null) return _error(404, 'notFound');
        if (event['status'] == 'cancelled') return _error(410, 'deleted');
        _touch(calendar, id, {...event, 'status': 'cancelled'});
        return const GoogleResponse(204, '');
    }
    return _error(400, 'badRequest');
  }

  GoogleResponse _list(FakeCalendar calendar, Map<String, String> query) {
    final syncToken = query['syncToken'];
    var since = 0;
    if (syncToken != null) {
      if (invalidSyncTokens.contains(syncToken) || !syncToken.startsWith('s')) return _error(410, 'fullSyncRequired');
      since = int.parse(syncToken.substring(1));
    }
    final all = [
      for (final MapEntry(key: id, value: event) in calendar.events.entries)
        if ((calendar.changedAt[id] ?? 0) > since) event,
    ];
    final offset = int.tryParse(query['pageToken'] ?? '0') ?? 0;
    final page = all.skip(offset).take(pageSize).toList();
    final more = offset + pageSize < all.length;
    return _ok({
      'items': page,
      if (more) 'nextPageToken': '${offset + pageSize}',
      if (!more) 'nextSyncToken': 's${calendar.version}',
    });
  }

  GoogleResponse _oauth(Uri url, String body) {
    final form = Uri.splitQueryString(body);
    if (url.path == '/revoke') {
      revoked.add(form['token'] ?? '');
      return const GoogleResponse(200, '{}');
    }
    if (form['client_id'] != 'client' || form['client_secret'] != 'secret') {
      return GoogleResponse(401, jsonEncode({'error': 'invalid_client'}));
    }
    switch (form['grant_type']) {
      case 'authorization_code':
        if (form['code'] != 'code-ok') return GoogleResponse(400, jsonEncode({'error': 'invalid_grant'}));
        return _ok({
          'access_token': accessToken,
          'refresh_token': refreshToken,
          'expires_in': 3599,
          'scope': grantedScope,
          'token_type': 'Bearer',
        });
      case 'refresh_token':
        if (refreshRevoked || form['refresh_token'] != refreshToken) {
          return GoogleResponse(400, jsonEncode({'error': 'invalid_grant'}));
        }
        accessToken = 'access-${++_tokens}';
        return _ok({'access_token': accessToken, 'expires_in': 3599, 'token_type': 'Bearer'});
    }
    return GoogleResponse(400, jsonEncode({'error': 'unsupported_grant_type'}));
  }

  /// Nullwerte entfernen (so wirkt `null` in einem PATCH bei Google).
  static Map<String, Object?> _clean(Map<String, Object?> json) => {
        for (final MapEntry(:key, :value) in json.entries)
          if (value != null) key: value is Map ? _clean(Map<String, Object?>.from(value)) : value,
      };

  static GoogleResponse _ok(Map<String, Object?> json) => GoogleResponse(200, jsonEncode(json));

  static GoogleResponse _error(int status, String reason) => GoogleResponse(
        status,
        jsonEncode({
          'error': {
            'code': status,
            'message': reason,
            'errors': [
              {'reason': reason},
            ],
          },
        }),
      );
}
