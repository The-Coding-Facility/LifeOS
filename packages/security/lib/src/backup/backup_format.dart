import 'dart:convert';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../pin_hasher.dart';

/// Was mit einer Sicherungsdatei nicht stimmt, in Klartext.
enum BackupProblem { notBackup, wrongPassword, newerVersion, damaged, weakPassword }

class BackupException implements Exception {
  const BackupException(this.problem, this.message);

  final BackupProblem problem;
  final String message;

  @override
  String toString() => message;
}

/// Kosten der Schlüsselableitung aus dem Backup-Passwort.
class BackupKdfParams {
  const BackupKdfParams({this.memoryKib = 32 * 1024, this.iterations = 3, this.parallelism = 1});

  /// Schnelle Werte nur für Tests.
  static const BackupKdfParams fastForTests = BackupKdfParams(memoryKib: 64, iterations: 1);

  final int memoryKib;
  final int iterations;
  final int parallelism;
}

/// Offen lesbare Kopfzeile einer Sicherung.
class BackupHeader {
  const BackupHeader(this.json, this.bytes);

  final Map<String, Object?> json;

  /// Die Kopfzeile genau so, wie sie in der Datei steht (AAD).
  final Uint8List bytes;

  int get schema => (json['schema'] as int?) ?? 0;
  String get app => '${json['app'] ?? ''}';
  DateTime? get created {
    final value = json['created'];
    return value is int ? DateTime.fromMillisecondsSinceEpoch(value, isUtc: true) : null;
  }
}

/// Dateiformat Version 1: `LIFEOS-BACKUP\n`, Kopfzeile (JSON) und `\n`,
/// dann XChaCha20-Poly1305-Chiffrat mit 16-Byte-MAC am Ende. Der Schlüssel
/// kommt per Argon2id aus dem Passwort. Die Kopfzeile ist zusätzliche
/// authentifizierte Information und lässt sich nicht unbemerkt ändern.
class BackupFormat {
  const BackupFormat._();

  static const String magic = 'LIFEOS-BACKUP\n';
  static const int minPasswordLength = 10;
  static const int _macLength = 16;

  static void checkPassword(String password) {
    if (password.length < minPasswordLength) {
      throw const BackupException(
        BackupProblem.weakPassword,
        'Das Backup-Passwort braucht mindestens $minPasswordLength Zeichen.',
      );
    }
  }

  /// Verschlüsselt [plain]. [meta] landet offen in der Kopfzeile.
  static Future<Uint8List> encrypt(
    List<int> plain,
    String password, {
    required Map<String, Object?> meta,
    BackupKdfParams params = const BackupKdfParams(),
  }) async {
    checkPassword(password);
    final salt = randomBytes(16);
    final nonce = randomBytes(24);
    final header = utf8.encode(jsonEncode({
      'format': 1,
      ...meta,
      'kdf': {
        'alg': 'argon2id',
        'memory': params.memoryKib,
        'iterations': params.iterations,
        'parallelism': params.parallelism,
        'salt': base64Encode(salt),
      },
      'cipher': 'xchacha20-poly1305',
      'nonce': base64Encode(nonce),
    }));
    final sealed = await Isolate.run(() async {
      final key = await _derive(password, salt, params);
      final box = await Xchacha20.poly1305Aead().encrypt(plain, secretKey: key, nonce: nonce, aad: header);
      return Uint8List.fromList([...box.cipherText, ...box.mac.bytes]);
    });
    return Uint8List.fromList([...ascii.encode(magic), ...header, 10, ...sealed]);
  }

  /// Liest die Kopfzeile, ohne zu entschlüsseln.
  static BackupHeader readHeader(Uint8List bytes) {
    final prefix = ascii.encode(magic);
    if (bytes.length < prefix.length + 2) throw _notBackup;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) throw _notBackup;
    }
    final end = bytes.indexOf(10, prefix.length);
    if (end < 0 || end - prefix.length > 8192) throw _notBackup;
    final headerBytes = Uint8List.sublistView(bytes, prefix.length, end);
    try {
      final json = jsonDecode(utf8.decode(headerBytes));
      if (json is! Map || json['format'] != 1) throw _notBackup;
      return BackupHeader(Map<String, Object?>.from(json), Uint8List.fromList(headerBytes));
    } on FormatException {
      throw _notBackup;
    }
  }

  /// Entschlüsselt eine Sicherung. Wirft [BackupException], ohne etwas zu
  /// verändern, wenn Passwort oder Datei nicht stimmen.
  static Future<Uint8List> decrypt(Uint8List bytes, String password) async {
    final header = readHeader(bytes);
    final kdf = header.json['kdf'];
    final nonceText = header.json['nonce'];
    if (kdf is! Map || nonceText is! String || header.json['cipher'] != 'xchacha20-poly1305') throw _damaged;
    final params = BackupKdfParams(
      memoryKib: (kdf['memory'] as int?) ?? 0,
      iterations: (kdf['iterations'] as int?) ?? 0,
      parallelism: (kdf['parallelism'] as int?) ?? 1,
    );
    if (params.memoryKib < 8 || params.memoryKib > 1024 * 1024 || params.iterations < 1 || params.iterations > 64) {
      throw _damaged;
    }
    final List<int> salt;
    final List<int> nonce;
    try {
      salt = base64Decode('${kdf['salt']}');
      nonce = base64Decode(nonceText);
    } on FormatException {
      throw _damaged;
    }
    if (nonce.length != 24 || salt.length < 8) throw _damaged;
    final start = ascii.encode(magic).length + header.bytes.length + 1;
    if (bytes.length < start + _macLength) throw _damaged;
    final cipherText = Uint8List.sublistView(bytes, start, bytes.length - _macLength);
    final mac = Uint8List.sublistView(bytes, bytes.length - _macLength);
    final aad = header.bytes;
    final plain = await Isolate.run(() async {
      final key = await _derive(password, salt, params);
      try {
        return Uint8List.fromList(
          await Xchacha20.poly1305Aead().decrypt(
            SecretBox(cipherText, nonce: nonce, mac: Mac(mac)),
            secretKey: key,
            aad: aad,
          ),
        );
      } on SecretBoxAuthenticationError {
        return null;
      }
    });
    if (plain == null) {
      throw const BackupException(
        BackupProblem.wrongPassword,
        'Das Passwort stimmt nicht, oder die Datei ist beschädigt.',
      );
    }
    return plain;
  }

  static Future<SecretKey> _derive(String password, List<int> salt, BackupKdfParams params) {
    final algorithm = Argon2id(
      memory: params.memoryKib,
      parallelism: params.parallelism,
      iterations: params.iterations,
      hashLength: 32,
    );
    return algorithm.deriveKeyFromPassword(password: password, nonce: salt);
  }

  static const BackupException _notBackup =
      BackupException(BackupProblem.notBackup, 'Das ist keine LifeOS-Sicherung.');
  static const BackupException _damaged =
      BackupException(BackupProblem.damaged, 'Die Sicherungsdatei ist beschädigt.');
}

/// Einfacher Container: je Eintrag Namenslänge (u16), Name (UTF-8),
/// Datenlänge (u32), Daten.
class BackupContainer {
  const BackupContainer._();

  static Uint8List encode(Map<String, List<int>> entries) {
    final builder = BytesBuilder(copy: false);
    for (final MapEntry(key: name, value: data) in entries.entries) {
      final nameBytes = utf8.encode(name);
      builder
        ..add((ByteData(2)..setUint16(0, nameBytes.length)).buffer.asUint8List())
        ..add(nameBytes)
        ..add((ByteData(4)..setUint32(0, data.length)).buffer.asUint8List())
        ..add(data);
    }
    return builder.takeBytes();
  }

  static Map<String, Uint8List> decode(Uint8List bytes) {
    final result = <String, Uint8List>{};
    final view = ByteData.sublistView(bytes);
    var offset = 0;
    while (offset < bytes.length) {
      if (offset + 2 > bytes.length) throw BackupFormat._damaged;
      final nameLength = view.getUint16(offset);
      offset += 2;
      if (offset + nameLength + 4 > bytes.length) throw BackupFormat._damaged;
      final name = utf8.decode(Uint8List.sublistView(bytes, offset, offset + nameLength));
      offset += nameLength;
      final length = view.getUint32(offset);
      offset += 4;
      if (offset + length > bytes.length) throw BackupFormat._damaged;
      result[name] = Uint8List.sublistView(bytes, offset, offset + length);
      offset += length;
    }
    return result;
  }
}
