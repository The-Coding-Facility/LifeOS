import 'dart:io';

import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'backup_service.dart';

/// Verwahrt einen geheimen Wert im Schlüsselspeicher des Geräts.
abstract interface class SecretValueStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// Für Tests.
class MemorySecretValueStore implements SecretValueStore {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async => this.value = value;

  @override
  Future<void> delete() async => value = null;
}

/// Zustand der automatischen Sicherung auf diesem Gerät.
class AutoBackupStatus {
  const AutoBackupStatus({this.folder, this.last, this.error});

  /// `null` = aus.
  final String? folder;
  final DateTime? last;
  final String? error;

  bool get enabled => folder != null;
}

/// Wöchentliche Sicherung in einen Ordner (gedacht für den PC). Behält die
/// [keep] neuesten eigenen Dateien und fasst andere Dateien nie an.
class AutoBackup {
  AutoBackup(
    this._service,
    this._password, {
    this.interval = const Duration(days: 7),
    this.keep = 4,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String folderKey = 'backup.auto_folder';
  static const String lastKey = 'backup.auto_last';
  static const String errorKey = 'backup.auto_error';
  static const String filePrefix = 'LifeOS-Sicherung-auto-';
  static final RegExp _ownFile = RegExp(r'^LifeOS-Sicherung-auto-\d{4}-\d{2}-\d{2}\.lifeos$');

  final BackupService _service;
  final SecretValueStore _password;
  final Duration interval;
  final int keep;
  final DateTime Function() _clock;

  LocalMetaStore get _meta => LocalMetaStore(_service.db);

  Future<AutoBackupStatus> status() async {
    final last = int.tryParse(await _meta.get(lastKey) ?? '');
    return AutoBackupStatus(
      folder: await _meta.get(folderKey),
      last: last == null ? null : DateTime.fromMillisecondsSinceEpoch(last, isUtc: true),
      error: await _meta.get(errorKey),
    );
  }

  /// Schaltet ein und sichert sofort. Wirft bei zu kurzem Passwort oder
  /// nicht beschreibbarem Ordner, ohne etwas zu speichern.
  Future<void> enable(String folder, String password) async {
    final directory = Directory(folder);
    if (!await directory.exists()) throw ArgumentError('Den Ordner gibt es nicht: $folder');
    final bytes = await _service.create(password);
    await _writeInto(directory, bytes);
    await _password.write(password);
    await _meta.set(folderKey, folder);
    await _markSuccess();
  }

  Future<void> disable() async {
    await _password.delete();
    await _meta.remove(folderKey);
    await _meta.remove(errorKey);
  }

  /// Sichert, wenn eingeschaltet und die letzte Sicherung mindestens
  /// [interval] her ist. `true`, wenn gesichert wurde.
  Future<bool> runIfDue() async {
    final current = await status();
    final last = current.last;
    if (last != null && _clock().toUtc().difference(last) < interval) return false;
    return _run(current.folder);
  }

  /// Sichert sofort, wenn eingeschaltet (z. B. vor einem Update). `true`,
  /// wenn gesichert wurde.
  Future<bool> runNow() async => _run((await status()).folder);

  Future<bool> _run(String? folder) async {
    if (folder == null) return false;
    try {
      final password = await _password.read();
      if (password == null) throw StateError('Das Backup-Passwort fehlt. Bitte die automatische Sicherung neu einschalten.');
      final bytes = await _service.create(password);
      await _writeInto(Directory(folder), bytes);
      await _markSuccess();
      return true;
    } on Object catch (error) {
      await _meta.set(errorKey, 'Automatische Sicherung fehlgeschlagen: $error');
      return false;
    }
  }

  Future<void> _writeInto(Directory directory, List<int> bytes) async {
    final name = _service.suggestedFileName(prefix: filePrefix);
    final target = File('${directory.path}${Platform.pathSeparator}$name');
    final temp = File('${target.path}.tmp');
    await temp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) await target.delete();
    await temp.rename(target.path);
    final own = [
      await for (final entity in directory.list())
        if (entity is File && _ownFile.hasMatch(entity.uri.pathSegments.last)) entity,
    ]..sort((a, b) => b.uri.pathSegments.last.compareTo(a.uri.pathSegments.last));
    for (final old in own.skip(keep)) {
      await old.delete();
    }
  }

  Future<void> _markSuccess() async {
    await _meta.set(lastKey, '${_clock().toUtc().millisecondsSinceEpoch}');
    await _meta.remove(errorKey);
    await _service.recordBackup();
  }
}
