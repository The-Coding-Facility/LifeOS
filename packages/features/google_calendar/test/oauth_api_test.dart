import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';

import 'fake_google.dart';

void main() {
  group('Anmeldung', () {
    test('PKCE-Prüfwert nach RFC 7636', () {
      expect(
        PkcePair.challengeFor('dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk'),
        'E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM',
      );
      final pair = PkcePair.generate();
      expect(pair.verifier.length, 64);
      expect(pair.challenge, PkcePair.challengeFor(pair.verifier));
    });

    test('Anmelde-Adresse enthält Loopback, PKCE und genau die Kalender-Berechtigungen', () {
      final oauth = GoogleOAuth(FakeGoogle(), clientId: 'client', clientSecret: 'secret');
      final url = oauth.authorizationUrl(redirectUri: 'http://127.0.0.1:5555', challenge: 'abc', state: 'xyz');
      expect(url.host, 'accounts.google.com');
      expect(url.queryParameters['redirect_uri'], 'http://127.0.0.1:5555');
      expect(url.queryParameters['code_challenge_method'], 'S256');
      expect(url.queryParameters['scope'], googleScopes);
      expect(url.queryParameters['state'], 'xyz');
      expect(url.queryParameters.containsKey('client_secret'), isFalse);
    });

    test('Loopback nimmt den Code an und prüft state', () async {
      final receiver = await LoopbackReceiver.start();
      expect(receiver.redirectUri, startsWith('http://127.0.0.1:'));
      final code = receiver.waitForCode(state: 's1');
      final client = HttpClient();
      addTearDown(client.close);
      final request = await client.getUrl(Uri.parse('${receiver.redirectUri}/?state=s1&code=code-ok'));
      final response = await request.close();
      final page = await response.transform(utf8.decoder).join();
      expect(await code, 'code-ok');
      expect(page, contains('Anmeldung abgeschlossen'));

      final second = await LoopbackReceiver.start();
      final failing = second.waitForCode(state: 'richtig');
      final expectation = expectLater(failing, throwsA(isA<GoogleAuthException>()));
      final other = await client.getUrl(Uri.parse('${second.redirectUri}/?state=falsch&code=x'));
      await (await other.close()).drain<void>();
      await expectation;
    });

    test('Code gegen Tokens tauschen, erneuern, widerrufen', () async {
      final google = FakeGoogle();
      final oauth = GoogleOAuth(google, clientId: 'client', clientSecret: 'secret');
      final tokens = await oauth.exchange(code: 'code-ok', verifier: 'v', redirectUri: 'http://127.0.0.1:1');
      expect(tokens.refreshToken, 'refresh-1');
      final refreshed = await oauth.refresh('refresh-1');
      expect(refreshed.accessToken, 'access-2');
      await oauth.revoke('refresh-1');
      expect(google.revoked, {'refresh-1'});

      google.refreshRevoked = true;
      await expectLater(
        oauth.refresh('refresh-1'),
        throwsA(isA<GoogleAuthException>().having((e) => e.problem, 'problem', GoogleAuthProblem.expired)),
      );
    });

    test('ohne Kalender-Häkchen oder mit falschem Secret gibt es klare Fehler', () async {
      final google = FakeGoogle()..grantedScope = googleCalendarListScope;
      final oauth = GoogleOAuth(google, clientId: 'client', clientSecret: 'secret');
      await expectLater(
        oauth.exchange(code: 'code-ok', verifier: 'v', redirectUri: 'x'),
        throwsA(isA<GoogleAuthException>().having((e) => e.problem, 'problem', GoogleAuthProblem.denied)),
      );
      final wrong = GoogleOAuth(FakeGoogle(), clientId: 'client', clientSecret: 'falsch');
      await expectLater(
        wrong.exchange(code: 'code-ok', verifier: 'v', redirectUri: 'x'),
        throwsA(isA<GoogleAuthException>().having((e) => e.problem, 'problem', GoogleAuthProblem.misconfigured)),
      );
    });
  });

  group('Calendar API', () {
    late FakeGoogle google;
    late CalendarApi api;
    var refreshes = 0;

    setUp(() {
      google = FakeGoogle(pageSize: 2);
      refreshes = 0;
      var token = 'veraltet';
      api = CalendarApi(google, ({bool forceRefresh = false}) async {
        if (forceRefresh) {
          refreshes++;
          token = google.accessToken;
        }
        return token;
      });
    });

    test('401 erneuert das Token einmal und wiederholt', () async {
      google.addCalendar('primär@example.com', primary: true);
      final list = await api.calendarList();
      expect(list.single.primary, isTrue);
      expect(list.single.writable, isTrue);
      expect(refreshes, 1);
    });

    test('Kalender-IDs mit # und @ werden korrekt kodiert, Seiten werden verfolgt', () async {
      const id = 'de.german#holiday@group.v.calendar.google.com';
      google.addCalendar(id, accessRole: 'reader');
      for (var i = 1; i <= 3; i++) {
        google.put(id, {'id': 'f$i', 'summary': 'Feiertag $i', 'start': {'date': '2026-12-2$i'}, 'end': {'date': '2026-12-2${i + 1}'}});
      }
      final first = await api.listEvents(id);
      expect(first.items.length, 2);
      expect(first.nextSyncToken, isNull);
      final second = await api.listEvents(id, pageToken: first.nextPageToken);
      expect(second.items.length, 1);
      expect(second.nextSyncToken, 's3');
      final none = await api.listEvents(id, syncToken: 's3');
      expect(none.items, isEmpty);
    });

    test('Statuscodes: 410 bei altem Sync-Token, 409 bei doppelter ID, 412 bei veraltetem ETag', () async {
      google.addCalendar('k');
      google.invalidSyncTokens.add('s9');
      await expectLater(api.listEvents('k', syncToken: 's9'), throwsA(isA<GoogleApiException>().having((e) => e.status, 'status', 410)));

      final created = await api.insertEvent('k', {'id': 'abc12345', 'summary': 'A', 'start': {'date': '2026-12-01'}, 'end': {'date': '2026-12-02'}});
      await expectLater(api.insertEvent('k', {'id': 'abc12345'}), throwsA(isA<GoogleApiException>().having((e) => e.status, 'status', 409)));

      final patched = await api.patchEvent('k', 'abc12345', {'summary': 'B'}, etag: created['etag'] as String?);
      expect(patched['summary'], 'B');
      await expectLater(
        api.patchEvent('k', 'abc12345', {'summary': 'C'}, etag: created['etag'] as String?),
        throwsA(isA<GoogleApiException>().having((e) => e.status, 'status', 412)),
      );
      await api.deleteEvent('k', 'abc12345');
      await api.deleteEvent('k', 'abc12345');
      expect(google.event('k', 'abc12345')!['status'], 'cancelled');
    });

    test('Ratenbegrenzung wird erkannt', () async {
      google.addCalendar('k');
      google.failNextApiWith = 403;
      try {
        await api.calendarList();
        fail('erwartet Fehler');
      } on GoogleApiException catch (error) {
        expect(error.isRateLimit, isTrue);
        expect('$error', contains('bremst'));
      }
    });
  });
}
