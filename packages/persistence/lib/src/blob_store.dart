import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Ver- und Entschlüsselt Dateiinhalte (Bilder) mit dem Datei-Schlüssel.
abstract interface class BlobCipher {
  Future<List<int>> encrypt(List<int> plain);
  Future<List<int>> decrypt(List<int> sealed);
}

/// Dateien neben der Datenbank, benannt nach dem SHA-256 ihres Inhalts
/// plus Endung (`<hash>.<ext>`). Gleiche Datei auf zwei Geräten ergibt
/// denselben Namen. Der Hash gilt immer für den Klartext.
///
/// Bilder werden mit [cipher] verschlüsselt abgelegt (ADR-0013). Töne
/// bleiben unverschlüsselt im privaten App-Ordner (ADR-0009): Der
/// Android-Wecker muss sie direkt abspielen.
class BlobStore {
  BlobStore(this.directory, {this.cipher});

  final Directory directory;

  /// `null`: alles unverschlüsselt (Tests, Plattformen ohne Schlüsselspeicher).
  final BlobCipher? cipher;

  /// Endungen, die verschlüsselt gespeichert werden.
  static const Set<String> encryptedExtensions = {'jpg', 'jpeg', 'png', 'webp'};

  bool _encrypts(String extension) => cipher != null && encryptedExtensions.contains(extension);

  /// Größte erlaubte Datei.
  static const int maxBytes = 15 * 1024 * 1024;

  static final _hashPattern = RegExp(r'^[0-9a-f]{64}$');
  static final _extensionPattern = RegExp(r'^[a-z0-9]{1,5}$');

  static String hashOf(List<int> bytes) => sha256.convert(bytes).toString();

  static bool validHash(String hash) => _hashPattern.hasMatch(hash);

  static bool validExtension(String extension) => _extensionPattern.hasMatch(extension);

  /// Datei für [hash] und [extension]. Wirft bei ungültigen Werten, damit
  /// nie ein Pfad aus fremden Daten entsteht.
  File file(String hash, String extension) {
    if (!validHash(hash)) throw ArgumentError.value(hash, 'hash', 'Kein SHA-256');
    if (!validExtension(extension)) throw ArgumentError.value(extension, 'extension', 'Ungültige Endung');
    return File('${directory.path}${Platform.pathSeparator}$hash.$extension');
  }

  bool has(String hash, String extension) {
    if (!validHash(hash) || !validExtension(extension)) return false;
    return file(hash, extension).existsSync();
  }

  /// Speichert [bytes] und liefert den Hash.
  Future<String> save(List<int> bytes, String extension) async {
    if (bytes.length > maxBytes) {
      throw ArgumentError('Die Datei ist größer als ${maxBytes ~/ (1024 * 1024)} MB.');
    }
    final hash = hashOf(bytes);
    await _write(file(hash, extension), await _seal(extension, bytes));
    return hash;
  }

  /// Speichert [bytes] nur, wenn ihr Hash [hash] ist. Für Dateien von
  /// anderen Geräten.
  Future<bool> saveVerified(String hash, String extension, List<int> bytes) async {
    if (bytes.length > maxBytes || !validHash(hash) || !validExtension(extension)) return false;
    if (hashOf(bytes) != hash) return false;
    await _write(file(hash, extension), await _seal(extension, bytes));
    return true;
  }

  /// Klartext der Datei oder `null`, wenn sie fehlt oder nicht lesbar ist.
  Future<Uint8List?> read(String hash, String extension) async {
    if (!has(hash, extension)) return null;
    final bytes = await file(hash, extension).readAsBytes();
    final cipher = this.cipher;
    if (cipher == null || !_encrypts(extension)) return bytes;
    try {
      final plain = Uint8List.fromList(await cipher.decrypt(bytes));
      if (hashOf(plain) == hash) return plain;
    } on Object {
      // Fällt durch: vielleicht eine unverschlüsselte ältere Datei.
    }
    return hashOf(bytes) == hash ? bytes : null;
  }

  /// Alle vorhandenen Dateien als (Hash, Endung).
  Future<List<(String, String)>> list() async {
    if (!await directory.exists()) return const [];
    final result = <(String, String)>[];
    await for (final entity in directory.list()) {
      if (entity is! File) continue;
      final name = entity.uri.pathSegments.last;
      final dot = name.indexOf('.');
      if (dot <= 0) continue;
      final hash = name.substring(0, dot);
      final extension = name.substring(dot + 1);
      if (validHash(hash) && validExtension(extension)) result.add((hash, extension));
    }
    return result;
  }

  Future<void> remove(String hash, String extension) async {
    if (!has(hash, extension)) return;
    await file(hash, extension).delete();
  }

  Future<List<int>> _seal(String extension, List<int> bytes) async {
    final cipher = this.cipher;
    return cipher != null && _encrypts(extension) ? cipher.encrypt(bytes) : bytes;
  }

  /// Erst in eine temporäre Datei, dann umbenennen: Eine halb geschriebene
  /// Datei gilt nie als vorhanden.
  Future<void> _write(File target, List<int> bytes) async {
    await directory.create(recursive: true);
    if (await target.exists()) return;
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    await temp.rename(target.path);
  }
}
