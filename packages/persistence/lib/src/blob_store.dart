import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

/// Dateien neben der Datenbank, benannt nach dem SHA-256 ihres Inhalts
/// plus Endung (`<hash>.<ext>`). Gleiche Datei auf zwei Geräten ergibt
/// denselben Namen.
///
/// Die Dateien liegen im privaten App-Ordner, aber nicht zusätzlich
/// verschlüsselt (ADR-0009): Der Android-Wecker muss sie direkt abspielen.
class BlobStore {
  BlobStore(this.directory);

  final Directory directory;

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
    await _write(file(hash, extension), bytes);
    return hash;
  }

  /// Speichert [bytes] nur, wenn ihr Hash [hash] ist. Für Dateien von
  /// anderen Geräten.
  Future<bool> saveVerified(String hash, String extension, List<int> bytes) async {
    if (bytes.length > maxBytes || !validHash(hash) || !validExtension(extension)) return false;
    if (hashOf(bytes) != hash) return false;
    await _write(file(hash, extension), bytes);
    return true;
  }

  Future<Uint8List?> read(String hash, String extension) async {
    if (!has(hash, extension)) return null;
    return file(hash, extension).readAsBytes();
  }

  Future<void> remove(String hash, String extension) async {
    if (!has(hash, extension)) return;
    await file(hash, extension).delete();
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
