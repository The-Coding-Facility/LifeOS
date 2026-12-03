import 'dart:io';

import 'package:lifeos_security/lifeos_security.dart';
import 'package:local_auth/local_auth.dart';

/// Fingerabdruck oder Gesicht am Handy, Windows Hello am PC.
class LocalBiometricAuth implements BiometricAuth {
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  String get name => Platform.isWindows ? 'Windows Hello' : 'Fingerabdruck';

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      if (Platform.isWindows) return true;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        // Windows Hello wählt selbst; am Handy nur Biometrie, die PIN von
        // LifeOS ist der Ausweichweg.
        biometricOnly: !Platform.isWindows,
        persistAcrossBackgrounding: true,
      );
    } on Object {
      return false;
    }
  }
}
