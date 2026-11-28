import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'model.dart';
import 'schedule.dart';

/// Wecker und eigene Töne.
class AlarmRepository {
  AlarmRepository(this._db, ChangeRecorder recorder, this.files, {DateTime Function()? clock})
      : _writer = RecordWriter(_db, recorder),
        _clock = clock ?? DateTime.now;

  final LifeosDatabase _db;
  final RecordWriter _writer;
  final DateTime Function() _clock;

  /// Ablage der Tondateien.
  final BlobStore files;

  static const alarmGroups = {
    'label': ['label'],
    'time': ['hour', 'minute'],
    'repeat': ['weekdays', 'once_date'],
    'enabled': ['enabled'],
    'sound': ['tone', 'volume', 'fade_seconds', 'vibrate'],
    'snooze': ['snooze_minutes'],
    'light': ['light_minutes', 'light_color'],
    'targets': ['targets'],
  };

  // --------------------------------------------------------------- Wecker

  Stream<List<AlarmItem>> watchAlarms() {
    final query = _db.select(_db.alarms)
      ..where((a) => a.deletedHlc.isNull())
      ..orderBy([(a) => OrderingTerm.asc(a.hour), (a) => OrderingTerm.asc(a.minute)]);
    return query.watch().map((rows) => [for (final row in rows) _alarm(row)]);
  }

  /// Einmalige Wecker bekommen beim Speichern ihren Tag: heute, wenn die
  /// Uhrzeit noch kommt, sonst morgen.
  AlarmDraft _armed(AlarmDraft draft) =>
      draft.withOnceDate(draft.weekdays.isEmpty ? nextOnceDate(draft.hour, draft.minute, _clock()) : null);

  Future<String> create(AlarmDraft draft) {
    return _db.transaction(() async {
      final id = Ids.newId();
      await _writer.insert('alarms', _db.alarms, id, RecordWriter.allGroups(alarmGroups, _armed(draft).toColumns()));
      return id;
    });
  }

  Future<void> update(AlarmItem existing, AlarmDraft draft) {
    return _db.transaction(
      () => _writer.update(
        'alarms',
        _db.alarms,
        existing.id,
        RecordWriter.changedGroups(alarmGroups, _armed(draft).toColumns(), existing.toColumns()),
      ),
    );
  }

  /// Schaltet einen Wecker an oder aus. Ein einmaliger Wecker bekommt beim
  /// Anschalten einen neuen Tag.
  Future<void> setEnabled(String id, bool enabled) {
    return _db.transaction(() async {
      final row = await (_db.select(_db.alarms)..where((a) => a.id.equals(id) & a.deletedHlc.isNull()))
          .getSingleOrNull();
      if (row == null) return;
      final alarm = _alarm(row);
      final groups = <String, Map<String, Object?>>{
        if (row.enabled != enabled) 'enabled': {'enabled': enabled},
        if (enabled && alarm.isOnce && (alarm.onceDate == null || alarm.isPast(_clock())))
          'repeat': {'weekdays': '', 'once_date': isoDate(nextOnceDate(alarm.hour, alarm.minute, _clock()))},
      };
      await _writer.update('alarms', _db.alarms, id, groups);
    });
  }

  Future<void> delete(String id) => _db.transaction(() => _writer.delete('alarms', _db.alarms, id));

  // ------------------------------------------------------------------ Töne

  Stream<List<CustomTone>> watchTones() {
    final query = _db.select(_db.blobs)
      ..where((b) => b.deletedHlc.isNull() & b.kind.equals('tone'))
      ..orderBy([(b) => OrderingTerm.asc(b.name)]);
    return query.watch().map((rows) => [
          for (final row in rows)
            CustomTone(hash: row.id, name: row.name, extension: row.extension, size: row.size),
        ]);
  }

  /// Speichert einen eigenen Ton und liefert seine Referenz. Dieselbe Datei
  /// ein zweites Mal ergibt denselben Ton.
  Future<FileToneRef> addTone({required String name, required String extension, required List<int> bytes}) async {
    final ext = extension.toLowerCase().replaceFirst('.', '');
    if (!toneExtensions.contains(ext)) {
      throw ArgumentError('Erlaubt sind ${toneExtensions.map((e) => e.toUpperCase()).join(', ')}.');
    }
    if (bytes.isEmpty) throw ArgumentError('Die Datei ist leer.');
    if (bytes.length > BlobStore.maxBytes) {
      throw ArgumentError('Die Datei ist größer als ${BlobStore.maxBytes ~/ (1024 * 1024)} MB.');
    }
    final hash = await files.save(bytes, ext);
    final meta = {
      'meta': {'name': name.trim().isEmpty ? 'Eigener Ton' : name.trim(), 'kind': 'tone', 'extension': ext, 'size': bytes.length},
    };
    await _db.transaction(() async {
      final row = await (_db.select(_db.blobs)..where((b) => b.id.equals(hash))).getSingleOrNull();
      if (row == null) {
        await _writer.insert('blobs', _db.blobs, hash, meta);
      } else if (row.deletedHlc != null) {
        await _writer.revive('blobs', _db.blobs, hash, meta);
      }
    });
    return FileToneRef(hash);
  }

  /// Entfernt einen eigenen Ton. Wecker damit klingeln danach mit dem
  /// Systemton.
  Future<void> deleteTone(CustomTone tone) async {
    await _db.transaction(() => _writer.delete('blobs', _db.blobs, tone.hash));
    await files.remove(tone.hash, tone.extension);
  }

  /// Die Datei eines eigenen Tons, falls sie auf diesem Gerät schon liegt.
  File? toneFile(CustomTone tone) {
    if (!files.has(tone.hash, tone.extension)) return null;
    return files.file(tone.hash, tone.extension);
  }

  // ---------------------------------------------------------------- Intern

  static AlarmItem _alarm(AlarmRow row) => AlarmItem(
        id: row.id,
        label: row.label,
        hour: row.hour,
        minute: row.minute,
        weekdays: {
          for (final part in row.weekdays.split(','))
            if (int.tryParse(part.trim()) case final day? when day >= 1 && day <= 7) day,
        },
        onceDate: _date(row.onceDate),
        enabled: row.enabled,
        tone: ToneRef.parse(row.tone),
        volume: row.volume,
        fadeSeconds: row.fadeSeconds,
        vibrate: row.vibrate,
        snoozeMinutes: row.snoozeMinutes,
        lightMinutes: row.lightMinutes,
        lightColor: row.lightColor,
        targets: _targets(row.targets),
      );

  static DateTime? _date(String? text) {
    if (text == null) return null;
    try {
      return parseIsoDate(text);
    } on FormatException {
      return null;
    }
  }

  static List<AlarmTarget> _targets(String json) {
    try {
      final value = jsonDecode(json);
      if (value is! List) return const [];
      return [
        for (final item in value)
          if (AlarmTarget.fromJson(item) case final target?) target,
      ];
    } on FormatException {
      return const [];
    }
  }
}
