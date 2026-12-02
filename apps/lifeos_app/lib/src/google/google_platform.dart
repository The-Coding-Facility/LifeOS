import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';
import 'package:url_launcher/url_launcher.dart';

/// Refresh-Token im Schlüsselspeicher des Systems. Wird nie synchronisiert.
class SecureGoogleTokenStore implements GoogleTokenStore {
  SecureGoogleTokenStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  static const String _key = 'lifeos_google_refresh_v1';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String refreshToken) => _storage.write(key: _key, value: refreshToken);

  @override
  Future<void> delete() => _storage.delete(key: _key);
}

/// Öffnet die Google-Anmeldung im System-Browser (nie in einer WebView,
/// die Google ablehnt).
Future<bool> launchInBrowser(Uri url) => launchUrl(url, mode: LaunchMode.externalApplication);

/// Gleicht beim Start, alle 15 Minuten und beim Zurückkehren in die App ab.
class GoogleSyncScheduler {
  GoogleSyncScheduler(this._sync, {Duration interval = const Duration(minutes: 15)}) : _interval = interval;

  final GoogleCalendarSync _sync;
  final Duration _interval;
  Timer? _timer;

  void start() {
    trigger();
    _timer = Timer.periodic(_interval, (_) => trigger());
  }

  /// Startet einen Abgleich; Fehler landen im Status, nicht hier.
  void trigger() {
    unawaited(
      _sync.run().catchError((Object error) => debugPrint('Google-Abgleich fehlgeschlagen: $error')),
    );
  }

  void stop() => _timer?.cancel();
}
