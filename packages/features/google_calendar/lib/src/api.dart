import 'dart:convert';

import 'http.dart';

/// Fehlerantwort der Calendar-API.
class GoogleApiException implements Exception {
  const GoogleApiException(this.status, {this.reason = '', this.message = ''});

  final int status;

  /// Googles Grund, z. B. `rateLimitExceeded`.
  final String reason;
  final String message;

  bool get isRateLimit =>
      status == 429 || (status == 403 && (reason == 'rateLimitExceeded' || reason == 'userRateLimitExceeded'));

  @override
  String toString() => switch (status) {
        401 => 'Google hat die Anmeldung nicht akzeptiert. Bitte neu anmelden.',
        403 when isRateLimit => 'Google bremst gerade die Anfragen. Der nächste Abgleich versucht es erneut.',
        403 => 'Google verweigert den Zugriff ($reason). Ist die Calendar API im Google-Projekt aktiviert?',
        _ => 'Fehler von Google ($status${reason.isEmpty ? '' : ', $reason'}).',
      };
}

/// Eine Seite aus `events.list`.
class EventPage {
  const EventPage({required this.items, this.nextPageToken, this.nextSyncToken});

  final List<Map<String, Object?>> items;
  final String? nextPageToken;
  final String? nextSyncToken;
}

/// Ein Eintrag der Kalenderliste.
class GoogleCalendarEntry {
  const GoogleCalendarEntry({
    required this.id,
    required this.name,
    required this.color,
    required this.accessRole,
    required this.timeZone,
    required this.primary,
  });

  factory GoogleCalendarEntry.fromJson(Map<String, Object?> json) => GoogleCalendarEntry(
        id: '${json['id'] ?? ''}',
        name: '${json['summaryOverride'] ?? json['summary'] ?? json['id'] ?? ''}',
        color: '${json['backgroundColor'] ?? ''}',
        accessRole: '${json['accessRole'] ?? 'reader'}',
        timeZone: '${json['timeZone'] ?? ''}',
        primary: json['primary'] == true,
      );

  final String id;
  final String name;
  final String color;
  final String accessRole;
  final String timeZone;
  final bool primary;

  bool get writable => accessRole == 'owner' || accessRole == 'writer';
}

/// Liefert ein gültiges Zugriffstoken; [forceRefresh] nach einer 401.
typedef AccessTokenProvider = Future<String> Function({bool forceRefresh});

/// Die benötigten Teile der Google Calendar API v3.
class CalendarApi {
  CalendarApi(this._http, this._token);

  static const String _base = 'https://www.googleapis.com/calendar/v3';

  final GoogleHttp _http;
  final AccessTokenProvider _token;

  Future<List<GoogleCalendarEntry>> calendarList() async {
    final entries = <GoogleCalendarEntry>[];
    String? pageToken;
    do {
      final json = await _json('GET', '/users/me/calendarList', query: {
        'maxResults': '250',
        'pageToken': ?pageToken,
      });
      for (final item in (json['items'] as List? ?? const [])) {
        if (item is Map) entries.add(GoogleCalendarEntry.fromJson(Map<String, Object?>.from(item)));
      }
      pageToken = json['nextPageToken'] as String?;
    } while (pageToken != null);
    return entries;
  }

  /// Eine Seite Änderungen. Ohne [syncToken]: alles (auch Gelöschtes).
  /// Ein ungültiges Sync-Token ergibt [GoogleApiException] mit Status 410.
  Future<EventPage> listEvents(String calendarId, {String? syncToken, String? pageToken}) async {
    final json = await _json('GET', '/calendars/${_segment(calendarId)}/events', query: {
      'showDeleted': 'true',
      'maxResults': '2500',
      'syncToken': ?syncToken,
      'pageToken': ?pageToken,
    });
    return EventPage(
      items: [
        for (final item in (json['items'] as List? ?? const []))
          if (item is Map) Map<String, Object?>.from(item),
      ],
      nextPageToken: json['nextPageToken'] as String?,
      nextSyncToken: json['nextSyncToken'] as String?,
    );
  }

  Future<Map<String, Object?>> getEvent(String calendarId, String eventId) =>
      _json('GET', '/calendars/${_segment(calendarId)}/events/${_segment(eventId)}');

  Future<Map<String, Object?>> insertEvent(String calendarId, Map<String, Object?> body) =>
      _json('POST', '/calendars/${_segment(calendarId)}/events', body: body);

  /// Ändert nur die übergebenen Felder. Mit [etag] nur, wenn Google seit
  /// dem letzten Abruf nichts geändert hat (sonst Status 412).
  Future<Map<String, Object?>> patchEvent(String calendarId, String eventId, Map<String, Object?> body, {String? etag}) =>
      _json(
        'PATCH',
        '/calendars/${_segment(calendarId)}/events/${_segment(eventId)}',
        body: body,
        headers: {if (etag != null && etag.isNotEmpty) 'if-match': etag},
      );

  /// Löscht ein Event. Schon gelöscht (404, 410) gilt als Erfolg.
  Future<void> deleteEvent(String calendarId, String eventId) async {
    try {
      await _send('DELETE', '/calendars/${_segment(calendarId)}/events/${_segment(eventId)}');
    } on GoogleApiException catch (error) {
      if (error.status != 404 && error.status != 410) rethrow;
    }
  }

  Future<Map<String, Object?>> _json(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, Object?>? body,
    Map<String, String> headers = const {},
  }) async {
    final response = await _send(method, path, query: query, body: body, headers: headers);
    return response.json;
  }

  Future<GoogleResponse> _send(
    String method,
    String path, {
    Map<String, String> query = const {},
    Map<String, Object?>? body,
    Map<String, String> headers = const {},
  }) async {
    var url = Uri.parse('$_base$path');
    if (query.isNotEmpty) url = url.replace(queryParameters: query);
    final encoded = body == null ? null : jsonEncode(body);
    Future<GoogleResponse> attempt({required bool forceRefresh}) async {
      final token = await _token(forceRefresh: forceRefresh);
      return _http.send(method, url, headers: {
        'authorization': 'Bearer $token',
        'accept': 'application/json',
        if (encoded != null) 'content-type': 'application/json; charset=utf-8',
        ...headers,
      }, body: encoded);
    }

    var response = await attempt(forceRefresh: false);
    if (response.status == 401) response = await attempt(forceRefresh: true);
    if (!response.ok) {
      final error = response.json['error'];
      var reason = '';
      var message = '';
      if (error is Map) {
        message = '${error['message'] ?? ''}';
        final errors = error['errors'];
        if (errors is List && errors.isNotEmpty && errors.first is Map) {
          reason = '${(errors.first as Map)['reason'] ?? ''}';
        }
      }
      throw GoogleApiException(response.status, reason: reason, message: message);
    }
    return response;
  }

  static String _segment(String value) => Uri.encodeComponent(value);
}
