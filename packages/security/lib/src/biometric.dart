import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Entsperren per Fingerabdruck, Gesicht oder Windows Hello. Die App
/// liefert die Umsetzung (local_auth); ohne sie gibt es nur die PIN.
abstract interface class BiometricAuth {
  /// Name für die Oberfläche, z. B. „Fingerabdruck“ oder „Windows Hello“.
  String get name;

  /// Ist auf diesem Gerät etwas eingerichtet?
  Future<bool> isAvailable();

  /// Fragt den Nutzer. `true` nur bei Erfolg, nie eine Ausnahme.
  Future<bool> authenticate(String reason);
}

final biometricAuthProvider = Provider<BiometricAuth?>((ref) => null);
