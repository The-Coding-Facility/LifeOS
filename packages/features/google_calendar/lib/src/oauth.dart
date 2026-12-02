import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'http.dart';

/// Berechtigungen: Termine lesen und schreiben, Kalenderliste lesen.
const String googleCalendarEventsScope = 'https://www.googleapis.com/auth/calendar.events';
const String googleCalendarListScope = 'https://www.googleapis.com/auth/calendar.calendarlist.readonly';
const String googleScopes = '$googleCalendarEventsScope $googleCalendarListScope';

/// Was bei der Anmeldung schiefging, in Klartext für die Oberfläche.
enum GoogleAuthProblem {
  /// Anmeldung abgelaufen oder widerrufen: neu anmelden.
  expired,

  /// Im Browser abgebrochen oder Zugriff nicht erlaubt.
  denied,

  /// Client-ID oder Secret stimmen nicht.
  misconfigured,

  /// Zu lange gewartet.
  timeout,
  other,
}

class GoogleAuthException implements Exception {
  const GoogleAuthException(this.problem, this.message);

  final GoogleAuthProblem problem;
  final String message;

  @override
  String toString() => message;
}

/// Zufälliger Prüfschlüssel nach RFC 7636 (PKCE, Verfahren S256).
class PkcePair {
  const PkcePair(this.verifier, this.challenge);

  factory PkcePair.generate([Random? random]) {
    const chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~';
    final source = random ?? Random.secure();
    final verifier = String.fromCharCodes(
      List.generate(64, (_) => chars.codeUnitAt(source.nextInt(chars.length))),
    );
    return PkcePair(verifier, challengeFor(verifier));
  }

  static String challengeFor(String verifier) =>
      base64Url.encode(sha256.convert(ascii.encode(verifier)).bytes).replaceAll('=', '');

  final String verifier;
  final String challenge;
}

/// Ergebnis einer Anmeldung.
class GoogleTokens {
  const GoogleTokens({required this.accessToken, required this.refreshToken, required this.expiresAt});

  final String accessToken;
  final String refreshToken;
  final DateTime expiresAt;
}

/// Anmeldung bei Google für installierte Apps: System-Browser, Weiterleitung
/// an 127.0.0.1, PKCE. Der Client-Typ ist „Desktop-App“; sein Secret ist
/// laut Google kein Geheimnis.
class GoogleOAuth {
  GoogleOAuth(this._http, {required this.clientId, required this.clientSecret, DateTime Function()? clock})
      : _clock = clock ?? DateTime.now;

  static final Uri tokenEndpoint = Uri.https('oauth2.googleapis.com', '/token');
  static final Uri revokeEndpoint = Uri.https('oauth2.googleapis.com', '/revoke');

  final GoogleHttp _http;
  final String clientId;
  final String clientSecret;
  final DateTime Function() _clock;

  Uri authorizationUrl({required String redirectUri, required String challenge, required String state}) {
    return Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': redirectUri,
      'response_type': 'code',
      'scope': googleScopes,
      'code_challenge': challenge,
      'code_challenge_method': 'S256',
      'state': state,
      'access_type': 'offline',
      'prompt': 'consent',
    });
  }

  /// Tauscht den Code aus dem Browser gegen Tokens.
  Future<GoogleTokens> exchange({required String code, required String verifier, required String redirectUri}) async {
    final response = await _post(tokenEndpoint, {
      'code': code,
      'client_id': clientId,
      'client_secret': clientSecret,
      'redirect_uri': redirectUri,
      'grant_type': 'authorization_code',
      'code_verifier': verifier,
    });
    final json = response.json;
    if (!response.ok) throw _errorOf(json);
    final scope = '${json['scope'] ?? ''}';
    if (!scope.contains(googleCalendarEventsScope)) {
      throw const GoogleAuthException(
        GoogleAuthProblem.denied,
        'LifeOS hat keinen Zugriff auf deine Termine bekommen. Bitte bei der Anmeldung alle Häkchen setzen.',
      );
    }
    final refresh = json['refresh_token'];
    if (refresh is! String || refresh.isEmpty) {
      throw const GoogleAuthException(GoogleAuthProblem.other, 'Google hat keine dauerhafte Anmeldung geliefert.');
    }
    return GoogleTokens(
      accessToken: '${json['access_token']}',
      refreshToken: refresh,
      expiresAt: _expiry(json),
    );
  }

  /// Neues Zugriffstoken mit dem gespeicherten Refresh-Token.
  Future<({String accessToken, DateTime expiresAt})> refresh(String refreshToken) async {
    final response = await _post(tokenEndpoint, {
      'client_id': clientId,
      'client_secret': clientSecret,
      'refresh_token': refreshToken,
      'grant_type': 'refresh_token',
    });
    final json = response.json;
    if (!response.ok) throw _errorOf(json);
    return (accessToken: '${json['access_token']}', expiresAt: _expiry(json));
  }

  /// Widerruft die Anmeldung bei Google. Fehler werden ignoriert, weil das
  /// Token danach ohnehin lokal gelöscht wird.
  Future<void> revoke(String token) async {
    try {
      await _post(revokeEndpoint, {'token': token});
    } on Object {
      // Offline oder schon widerrufen: lokal trotzdem abmelden.
    }
  }

  DateTime _expiry(Map<String, Object?> json) {
    final seconds = json['expires_in'];
    final lifetime = seconds is int ? seconds : int.tryParse('$seconds') ?? 3600;
    // Eine Minute Puffer, damit kein Aufruf mit gerade abgelaufenem Token startet.
    return _clock().toUtc().add(Duration(seconds: lifetime - 60));
  }

  Future<GoogleResponse> _post(Uri url, Map<String, String> form) {
    return _http.send(
      'POST',
      url,
      headers: const {'content-type': 'application/x-www-form-urlencoded'},
      body: Uri(queryParameters: form).query,
    );
  }

  static GoogleAuthException _errorOf(Map<String, Object?> json) {
    final error = '${json['error'] ?? ''}';
    return switch (error) {
      'invalid_grant' => const GoogleAuthException(
          GoogleAuthProblem.expired,
          'Die Google-Anmeldung ist abgelaufen. Bitte melde dich neu an.',
        ),
      'invalid_client' || 'unauthorized_client' => const GoogleAuthException(
          GoogleAuthProblem.misconfigured,
          'Client-ID oder Client-Secret stimmen nicht. Bitte in den Google-Einstellungen prüfen.',
        ),
      _ => GoogleAuthException(GoogleAuthProblem.other, 'Google hat die Anmeldung abgelehnt ($error).'),
    };
  }
}

/// Nimmt die Weiterleitung aus dem Browser auf 127.0.0.1 entgegen.
class LoopbackReceiver {
  LoopbackReceiver._(this._server);

  static Future<LoopbackReceiver> start() async =>
      LoopbackReceiver._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _server;

  String get redirectUri => 'http://127.0.0.1:${_server.port}';

  /// Wartet auf den Code. Prüft [state] gegen gefälschte Weiterleitungen.
  Future<String> waitForCode({required String state, Duration timeout = const Duration(minutes: 5)}) async {
    try {
      await for (final request in _server.timeout(timeout)) {
        final query = request.uri.queryParameters;
        if (!query.containsKey('code') && !query.containsKey('error')) {
          request.response.statusCode = HttpStatus.notFound;
          await request.response.close();
          continue;
        }
        final valid = query['state'] == state;
        final code = query['code'];
        final success = valid && code != null && code.isNotEmpty;
        request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType.html;
        request.response.write(_page(success));
        await request.response.close();
        if (!valid) {
          throw const GoogleAuthException(GoogleAuthProblem.other, 'Die Antwort aus dem Browser passte nicht zur Anmeldung.');
        }
        if (!success) {
          throw const GoogleAuthException(GoogleAuthProblem.denied, 'Die Anmeldung wurde im Browser abgebrochen.');
        }
        return code;
      }
    } on TimeoutException {
      throw const GoogleAuthException(GoogleAuthProblem.timeout, 'Die Anmeldung hat zu lange gedauert. Bitte erneut versuchen.');
    } finally {
      await close();
    }
    throw const GoogleAuthException(GoogleAuthProblem.other, 'Die Anmeldung wurde beendet.');
  }

  Future<void> close() => _server.close(force: true);

  static String _page(bool success) => '''
<!DOCTYPE html><html lang="de"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>LifeOS</title></head><body style="font-family:sans-serif;max-width:32em;margin:3em auto;padding:0 1em">
<h1>${success ? 'Anmeldung abgeschlossen' : 'Anmeldung nicht abgeschlossen'}</h1>
<p>${success ? 'Du kannst dieses Fenster schließen und zu LifeOS zurückkehren.' : 'Bitte kehre zu LifeOS zurück und versuche es erneut.'}</p>
</body></html>''';
}
