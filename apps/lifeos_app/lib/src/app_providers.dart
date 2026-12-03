import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_security/lifeos_security.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

/// ID dieses Geräts. Wird in `main()` überschrieben.
final deviceIdProvider = Provider<String>(
  (ref) => throw UnimplementedError('deviceIdProvider muss in main() überschrieben werden.'),
);

/// Sync-Dienst. Wird in `main()` überschrieben.
final syncServiceProvider = Provider<SyncService>(
  (ref) => throw UnimplementedError('syncServiceProvider muss in main() überschrieben werden.'),
);

/// Konflikte anzeigen und auflösen. Wird in `main()` überschrieben.
final conflictRepositoryProvider = Provider<ConflictRepository>(
  (ref) => throw UnimplementedError('conflictRepositoryProvider muss in main() überschrieben werden.'),
);

/// Sicherungen erstellen und einspielen. Wird in `main()` überschrieben.
final backupServiceProvider = Provider<BackupService>(
  (ref) => throw UnimplementedError('backupServiceProvider muss in main() überschrieben werden.'),
);

/// Wöchentliche Sicherung; nur am PC, sonst `null`.
final autoBackupProvider = Provider<AutoBackup?>((ref) => null);

/// Papierkorb. Wird in `main()` überschrieben.
final trashRepositoryProvider = Provider<TrashRepository>(
  (ref) => throw UnimplementedError('trashRepositoryProvider muss in main() überschrieben werden.'),
);

/// Inhalt des Papierkorbs, live.
final trashProvider = StreamProvider<List<TrashGroup>>((ref) => ref.watch(trashRepositoryProvider).watch());

/// Aktueller Sync-Zustand, beginnend mit dem letzten bekannten Stand.
final syncStateProvider = StreamProvider<SyncState>((ref) async* {
  final service = ref.watch(syncServiceProvider);
  yield service.state;
  yield* service.states;
});

/// Gekoppelte Geräte, live aus der Datenbank.
final pairedDevicesProvider = StreamProvider<List<PairedDevice>>(
  (ref) => ref.watch(syncServiceProvider).watchDevices(),
);

/// Dieses Gerät und alle gekoppelten Geräte für die Erinnerungs-Auswahl im
/// Kalender.
Stream<List<DeviceChoice>> deviceChoicesStream(SyncService sync, String ownId) {
  return sync.watchDevices().map(
        (paired) => [
          DeviceChoice(id: ownId, name: sync.identity.name, isThisDevice: true),
          for (final device in paired) DeviceChoice(id: device.deviceId, name: device.name),
        ],
      );
}
