import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';

import 'google_store.dart';
import 'google_sync.dart';

/// Wird in `main()` mit der echten Instanz überschrieben.
final googleSyncProvider = Provider<GoogleCalendarSync>(
  (ref) => throw UnimplementedError('googleSyncProvider muss in main() überschrieben werden.'),
);

/// Öffnet den System-Browser. Die App liefert ihn (url_launcher).
final googleBrowserProvider = Provider<BrowserLauncher>(
  (ref) => throw UnimplementedError('googleBrowserProvider muss in main() überschrieben werden.'),
);

final googleSetupProvider = StreamProvider<GoogleSetup>(
  (ref) => ref.watch(googleSyncProvider).store.watchSetup(),
);

final googleCalendarsProvider = StreamProvider<List<GoogleCalendarInfo>>(
  (ref) => ref.watch(googleSyncProvider).store.watchCalendars(),
);

final googleStatusProvider = StreamProvider<GoogleSyncStatus>(
  (ref) => ref.watch(googleSyncProvider).watchStatus(),
);

/// Ausgewählte Google-Kalender als Kalenderquellen für das Kalendermodul;
/// leer, solange Google getrennt ist.
List<CalendarSource> googleCalendarSources(GoogleSetup? setup, List<GoogleCalendarInfo> calendars) {
  if (setup == null || !setup.enabled) return const [];
  return [
    for (final calendar in calendars)
      if (calendar.selected)
        CalendarSource(
          id: calendar.id,
          name: calendar.name,
          colorValue: calendar.colorValue,
          writable: calendar.writable,
        ),
  ];
}

/// Fehler eines Abgleichs, den der Nutzer ausgelöst hat.
class GoogleSyncFailure implements Exception {
  const GoogleSyncFailure(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Gleicht ab und meldet Probleme als [GoogleSyncFailure].
Future<void> runGoogleSyncAndReport(GoogleCalendarSync sync) async {
  await sync.run();
  final status = sync.current;
  if (status.state == GoogleSyncState.error || status.state == GoogleSyncState.signedOut) {
    throw GoogleSyncFailure(status.message ?? 'Dieses Gerät ist nicht bei Google angemeldet.');
  }
  if (status.message != null) throw GoogleSyncFailure(status.message!);
}
