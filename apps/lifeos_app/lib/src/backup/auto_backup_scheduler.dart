import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:lifeos_security/lifeos_security.dart';

/// Prüft beim Start und alle 6 Stunden, ob die wöchentliche Sicherung
/// fällig ist. Fehler landen im Status der Sicherung.
class AutoBackupScheduler {
  AutoBackupScheduler(this._auto, {Duration interval = const Duration(hours: 6)}) : _interval = interval;

  final AutoBackup _auto;
  final Duration _interval;
  Timer? _timer;
  var _running = false;

  void start() {
    // Etwas warten, damit der Start nicht gebremst wird.
    _timer = Timer(const Duration(minutes: 1), () {
      _check();
      _timer = Timer.periodic(_interval, (_) => _check());
    });
  }

  void _check() {
    if (_running) return;
    _running = true;
    unawaited(
      _auto
          .runIfDue()
          .catchError((Object error) {
            debugPrint('Automatische Sicherung fehlgeschlagen: $error');
            return false;
          })
          .whenComplete(() => _running = false),
    );
  }

  void stop() => _timer?.cancel();
}
