import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'backup/auto_backup.dart';
import 'pin_hasher.dart';

/// AES-256-GCM für Bilddateien: 12-Byte-Nonce, Chiffrat, 16-Byte-MAC.
class AesGcmBlobCipher implements BlobCipher {
  AesGcmBlobCipher(List<int> key) : _key = SecretKey(List<int>.unmodifiable(key)) {
    if (key.length != 32) throw ArgumentError('Der Datei-Schlüssel muss 32 Byte lang sein.');
  }

  static final AesGcm _algorithm = AesGcm.with256bits();

  final SecretKey _key;

  @override
  Future<List<int>> encrypt(List<int> plain) async {
    final box = await _algorithm.encrypt(plain, secretKey: _key);
    return box.concatenation();
  }

  @override
  Future<List<int>> decrypt(List<int> sealed) async {
    final box = SecretBox.fromConcatenation(
      sealed,
      nonceLength: _algorithm.nonceLength,
      macLength: _algorithm.macAlgorithm.macLength,
    );
    return _algorithm.decrypt(box, secretKey: _key);
  }
}

/// Datei-Schlüssel dieses Geräts im Schlüsselspeicher. Wird nie
/// synchronisiert; andere Geräte bekommen die Dateien im Klartext über die
/// verschlüsselte Verbindung und verschlüsseln sie mit ihrem Schlüssel.
class FileKeyStore {
  FileKeyStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  static const String _keyName = 'lifeos_file_key_v1';

  final FlutterSecureStorage _storage;

  /// Vorhandener oder neu erzeugter Schlüssel.
  Future<List<int>> readOrCreate() async {
    final value = await _storage.read(key: _keyName);
    if (value != null) {
      final decoded = base64Decode(value);
      if (decoded.length == 32) return decoded;
    }
    final key = randomBytes(32);
    await _storage.write(key: _keyName, value: base64Encode(key));
    return key;
  }
}

/// Ein Wert im Schlüsselspeicher unter festem Namen, z. B. das Passwort
/// der automatischen Sicherung.
class SecureSecretValueStore implements SecretValueStore {
  SecureSecretValueStore(this.name, {FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
            );

  final String name;
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: name);

  @override
  Future<void> write(String value) => _storage.write(key: name, value: value);

  @override
  Future<void> delete() => _storage.delete(key: name);
}
