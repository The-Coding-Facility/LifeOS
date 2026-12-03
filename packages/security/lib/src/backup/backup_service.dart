import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'backup_format.dart';

/// Erstellt und spielt Sicherungen ein: alle Tabellen und alle Dateien.
class BackupService {
  BackupService(
    this.db,
    this.files, {
    required this.appVersion,
    this.params = const BackupKdfParams(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String lastBackupKey = 'backup.last';

  /// Gerätebezogene Werte, die nach dem Wiederherstellen nicht gelten:
  /// Geräte-ID, Verbund der Kopplung, Gerätename, Google-Abgleich,
  /// automatische Sicherung, Biometrie.
  static const List<String> deviceKeys = [
    'device_id',
    'sync.vault_id',
    'sync.vault_key',
    'sync.device_name',
    'security.biometric',
  ];
  static const List<String> devicePrefixes = ['google.', 'backup.auto'];

  final LifeosDatabase db;
  final BlobStore files;
  final String appVersion;
  final BackupKdfParams params;
  final DateTime Function() _clock;

  /// Vorgeschlagener Dateiname, z. B. `LifeOS-Sicherung-2026-12-03.lifeos`.
  String suggestedFileName({String prefix = 'LifeOS-Sicherung-'}) {
    final now = _clock();
    String two(int value) => value.toString().padLeft(2, '0');
    return '$prefix${now.year}-${two(now.month)}-${two(now.day)}.lifeos';
  }

  /// Verschlüsselte Sicherung aller Daten und Dateien.
  Future<Uint8List> create(String password) async {
    BackupFormat.checkPassword(password);
    final tables = await DatabaseSnapshot.export(db);
    final entries = <String, List<int>>{'db.json': utf8.encode(jsonEncode(tables))};
    for (final (hash, extension) in await files.list()) {
      final bytes = await files.read(hash, extension);
      if (bytes != null) entries['files/$hash.$extension'] = bytes;
    }
    final payload = gzip.encode(BackupContainer.encode(entries));
    return BackupFormat.encrypt(
      payload,
      password,
      params: params,
      meta: {
        'created': _clock().toUtc().millisecondsSinceEpoch,
        'app': appVersion,
        'schema': db.schemaVersion,
      },
    );
  }

  /// Merkt sich, dass gerade gesichert wurde (für die Anzeige).
  Future<void> recordBackup() =>
      LocalMetaStore(db).set(lastBackupKey, '${_clock().toUtc().millisecondsSinceEpoch}');

  Future<DateTime?> lastBackup() async {
    final value = int.tryParse(await LocalMetaStore(db).get(lastBackupKey) ?? '');
    return value == null ? null : DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  }

  /// Kopfzeile prüfen, ohne Passwort. Wirft bei fremden Dateien.
  BackupHeader inspect(Uint8List bytes) {
    final header = BackupFormat.readHeader(bytes);
    if (header.schema > db.schemaVersion) {
      throw BackupException(
        BackupProblem.newerVersion,
        'Diese Sicherung stammt aus LifeOS ${header.app}. Bitte LifeOS zuerst aktualisieren.',
      );
    }
    return header;
  }

  /// Ersetzt alle Daten dieses Geräts durch die Sicherung. Danach hat das
  /// Gerät keine Geräte-ID und keine Kopplung mehr; die App muss neu
  /// starten. Bei falschem Passwort oder kaputter Datei bleibt alles, wie
  /// es war.
  Future<void> restore(Uint8List bytes, String password) async {
    inspect(bytes);
    final plain = await BackupFormat.decrypt(bytes, password);
    final Map<String, Uint8List> entries;
    final Map<String, List<Map<String, Object?>>> tables;
    try {
      entries = BackupContainer.decode(Uint8List.fromList(gzip.decode(plain)));
      final json = jsonDecode(utf8.decode(entries['db.json'] ?? const []));
      if (json is! Map) throw const FormatException('db.json');
      tables = {
        for (final MapEntry(:key, :value) in json.entries)
          if (value is List)
            '$key': [
              for (final row in value)
                if (row is Map) Map<String, Object?>.from(row),
            ],
      };
    } on BackupException {
      rethrow;
    } on Object {
      throw const BackupException(BackupProblem.damaged, 'Die Sicherungsdatei ist beschädigt.');
    }

    for (final MapEntry(key: name, value: data) in entries.entries) {
      if (!name.startsWith('files/')) continue;
      final fileName = name.substring(6);
      final dot = fileName.indexOf('.');
      if (dot <= 0) continue;
      await files.saveVerified(fileName.substring(0, dot), fileName.substring(dot + 1), data);
    }

    await db.transaction(() async {
      await DatabaseSnapshot.restore(db, tables);
      await _forgetDeviceState();
    });
  }

  Future<void> _forgetDeviceState() async {
    final meta = LocalMetaStore(db);
    for (final key in deviceKeys) {
      await meta.remove(key);
    }
    for (final prefix in devicePrefixes) {
      await (db.delete(db.localMeta)..where((row) => row.metaKey.like('$prefix%'))).go();
    }
    await db.delete(db.pairedDevices).go();
  }
}
