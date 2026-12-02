import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';

void main() {
  Widget page({
    GoogleSetup setup = const GoogleSetup(),
    GoogleSyncStatus status = const GoogleSyncStatus(GoogleSyncState.notConfigured),
    List<GoogleCalendarInfo> calendars = const [],
  }) {
    return ProviderScope(
      overrides: [
        googleSetupProvider.overrideWith((ref) => Stream.value(setup)),
        googleStatusProvider.overrideWith((ref) => Stream.value(status)),
        googleCalendarsProvider.overrideWith((ref) => Stream.value(calendars)),
        eventsProvider.overrideWith((ref) => Stream.value(const <CalendarEvent>[])),
      ],
      child: const MaterialApp(home: GoogleSettingsPage()),
    );
  }

  const configured = GoogleSetup(clientId: '123-abc.apps.googleusercontent.com', clientSecret: 'geheim');

  testWidgets('nicht eingerichtet: Eingabe der Zugangsdaten, keine Anmeldung', (tester) async {
    await tester.pumpWidget(page());
    await tester.pumpAndSettle();
    expect(find.text('Client-ID'), findsOneWidget);
    expect(find.text('Client-Secret'), findsOneWidget);
    expect(find.text('Mit Google anmelden'), findsNothing);
  });

  testWidgets('eingerichtet, Gerät nicht angemeldet: Anmelde-Knopf', (tester) async {
    await tester.pumpWidget(page(setup: configured, status: const GoogleSyncStatus(GoogleSyncState.signedOut)));
    await tester.pumpAndSettle();
    expect(find.text('Client 123-…'), findsOneWidget);
    expect(find.text('Mit Google anmelden'), findsOneWidget);
    expect(find.text('Google trennen'), findsNothing);
  });

  testWidgets('verbunden: Kalenderauswahl, Standard-Kalender und Trennen', (tester) async {
    await tester.pumpWidget(
      page(
        setup: const GoogleSetup(
          clientId: '123-abc.apps.googleusercontent.com',
          clientSecret: 'geheim',
          enabled: true,
          uploadAsked: true,
          defaultCalendarId: 'ich@example.com',
        ),
        status: GoogleSyncStatus(GoogleSyncState.ready, lastSync: DateTime.utc(2026, 12, 2, 17)),
        calendars: const [
          GoogleCalendarInfo(
            id: 'ich@example.com',
            name: 'Ich',
            color: '#4285f4',
            accessRole: 'owner',
            timeZone: 'Europe/Berlin',
            isPrimary: true,
            selected: true,
            selectedSince: 1,
          ),
          GoogleCalendarInfo(
            id: 'feiertage',
            name: 'Feiertage',
            color: '#0b8043',
            accessRole: 'reader',
            timeZone: 'Europe/Berlin',
            isPrimary: false,
            selected: false,
            selectedSince: 0,
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Jetzt abgleichen'), findsOneWidget);
    expect(find.text('Feiertage'), findsOneWidget);
    expect(find.text('nur lesen'), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(2));
    await tester.scrollUntilVisible(find.text('Google trennen'), 200);
    expect(find.text('Google trennen'), findsOneWidget);
  });

  test('Kalenderquellen nur bei Verbindung und nur ausgewählte', () {
    const calendar = GoogleCalendarInfo(
      id: 'k',
      name: 'K',
      color: '#ff0000',
      accessRole: 'reader',
      timeZone: '',
      isPrimary: false,
      selected: true,
      selectedSince: 1,
    );
    expect(googleCalendarSources(const GoogleSetup(), const [calendar]), isEmpty);
    final sources = googleCalendarSources(const GoogleSetup(enabled: true), const [calendar]);
    expect(sources.single.writable, isFalse);
    expect(sources.single.colorValue, 0xFFFF0000);
  });
}
