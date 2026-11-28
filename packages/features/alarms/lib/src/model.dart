import 'dart:convert';

import 'package:lifeos_core/lifeos_core.dart';

/// Mitgelieferter Ton. Die Dateien liegen in der App unter `assets/tones/`.
enum BuiltinTone {
  piepen('piepen', 'Piepen'),
  glocke('glocke', 'Glocke'),
  sanft('sanft', 'Sanft');

  const BuiltinTone(this.key, this.label);

  final String key;
  final String label;

  /// Pfad, wie ihn Android-Wecker und Flutter-Assets erwarten.
  String get assetPath => 'assets/tones/$key.wav';
}

/// Welcher Ton klingelt: Systemton, mitgelieferter Ton oder eigene Datei.
sealed class ToneRef {
  const ToneRef();

  /// Gespeicherte Form: `system`, `builtin:<key>`, `file:<hash>`.
  String get key;

  static ToneRef parse(String key) {
    if (key.startsWith('builtin:')) {
      final name = key.substring(8);
      for (final tone in BuiltinTone.values) {
        if (tone.key == name) return BuiltinToneRef(tone);
      }
    } else if (key.startsWith('file:') && key.length > 5) {
      return FileToneRef(key.substring(5));
    }
    return const SystemTone();
  }

  @override
  bool operator ==(Object other) => other is ToneRef && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

class SystemTone extends ToneRef {
  const SystemTone();

  @override
  String get key => 'system';
}

class BuiltinToneRef extends ToneRef {
  const BuiltinToneRef(this.tone);

  final BuiltinTone tone;

  @override
  String get key => 'builtin:${tone.key}';
}

class FileToneRef extends ToneRef {
  const FileToneRef(this.hash);

  final String hash;

  @override
  String get key => 'file:$hash';
}

/// Eigener Ton (Datei im BlobStore).
class CustomTone {
  const CustomTone({required this.hash, required this.name, required this.extension, this.size = 0});

  final String hash;
  final String name;
  final String extension;
  final int size;

  ToneRef get ref => FileToneRef(hash);
}

/// Was ein Gerät bei einem Wecker tut.
enum TargetMode {
  ring('ring', 'Klingeln'),
  notify('notify', 'Nur Meldung'),
  off('off', 'Aus');

  const TargetMode(this.key, this.label);

  final String key;
  final String label;

  static TargetMode fromKey(Object? key) =>
      values.firstWhere((mode) => mode.key == key, orElse: () => TargetMode.ring);
}

/// Abweichung für ein Gerät. Nicht genannte Geräte klingeln.
class AlarmTarget {
  const AlarmTarget({required this.deviceId, required this.mode});

  final String deviceId;
  final TargetMode mode;

  Map<String, Object?> toJson() => {'device': deviceId, 'mode': mode.key};

  static AlarmTarget? fromJson(Object? json) {
    if (json is! Map || json['device'] is! String) return null;
    return AlarmTarget(deviceId: json['device'] as String, mode: TargetMode.fromKey(json['mode']));
  }
}

/// Farben fürs Lichtwecken (Index wird gespeichert).
const lightColorNames = ['Sonnenaufgang', 'Warmweiß', 'Rot', 'Blau', 'Grün'];
const lightColorValues = [0xFFFF8A3D, 0xFFFFE3B8, 0xFFE53935, 0xFF42A5F5, 0xFF66BB6A];

/// Erlaubte Endungen eigener Töne.
const toneExtensions = ['mp3', 'wav', 'ogg', 'm4a'];

/// Eingaben für einen neuen oder geänderten Wecker.
class AlarmDraft {
  const AlarmDraft({
    this.label = '',
    this.hour = 7,
    this.minute = 0,
    this.weekdays = const {},
    this.onceDate,
    this.enabled = true,
    this.tone = const SystemTone(),
    this.volume = 80,
    this.fadeSeconds = 30,
    this.vibrate = true,
    this.snoozeMinutes = 9,
    this.lightMinutes = 0,
    this.lightColor = 0,
    this.targets = const [],
  });

  final String label;
  final int hour;
  final int minute;

  /// ISO-Wochentage 1 (Montag) bis 7 (Sonntag); leer = einmalig.
  final Set<int> weekdays;

  /// Tag eines einmaligen Weckers (lokale Mitternacht). Das Repository
  /// setzt ihn beim Speichern; danach klingelt der Wecker nicht wieder.
  final DateTime? onceDate;
  final bool enabled;
  final ToneRef tone;

  /// 0–100 %.
  final int volume;

  /// 0 = sofort volle Lautstärke.
  final int fadeSeconds;
  final bool vibrate;
  final int snoozeMinutes;

  /// Minuten Licht vor dem Klingeln, 0 = kein Lichtwecken.
  final int lightMinutes;
  final int lightColor;
  final List<AlarmTarget> targets;

  /// Gleicher Entwurf mit anderem Tag für einmalige Wecker.
  AlarmDraft withOnceDate(DateTime? date) => AlarmDraft(
        label: label,
        hour: hour,
        minute: minute,
        weekdays: weekdays,
        onceDate: date,
        enabled: enabled,
        tone: tone,
        volume: volume,
        fadeSeconds: fadeSeconds,
        vibrate: vibrate,
        snoozeMinutes: snoozeMinutes,
        lightMinutes: lightMinutes,
        lightColor: lightColor,
        targets: targets,
      );

  /// SQL-Spalten.
  Map<String, Object?> toColumns() => {
        'label': label.trim(),
        'hour': hour.clamp(0, 23),
        'minute': minute.clamp(0, 59),
        'weekdays': (weekdays.where((d) => d >= 1 && d <= 7).toList()..sort()).join(','),
        'once_date': weekdays.isEmpty && onceDate != null ? isoDate(onceDate!) : null,
        'enabled': enabled,
        'tone': tone.key,
        'volume': volume.clamp(0, 100),
        'fade_seconds': fadeSeconds < 0 ? 0 : fadeSeconds,
        'vibrate': vibrate,
        'snooze_minutes': snoozeMinutes < 1 ? 1 : snoozeMinutes,
        'light_minutes': lightMinutes < 0 ? 0 : lightMinutes,
        'light_color': lightColor.clamp(0, lightColorValues.length - 1),
        'targets': jsonEncode([
          for (final target in targets)
            if (target.mode != TargetMode.ring) target.toJson(),
        ]),
      };
}

/// Ein gespeicherter Wecker.
class AlarmItem extends AlarmDraft {
  const AlarmItem({
    required this.id,
    super.label,
    super.hour,
    super.minute,
    super.weekdays,
    super.onceDate,
    super.enabled,
    super.tone,
    super.volume,
    super.fadeSeconds,
    super.vibrate,
    super.snoozeMinutes,
    super.lightMinutes,
    super.lightColor,
    super.targets,
  });

  final String id;

  bool get isOnce => weekdays.isEmpty;

  /// Einmaliger Wecker, dessen Termin vorbei ist.
  bool isPast(DateTime now) {
    final date = onceDate;
    if (!isOnce || date == null) return false;
    return !DateTime(date.year, date.month, date.day, hour, minute).isAfter(now);
  }

  String get timeText => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  String get displayLabel => label.isEmpty ? 'Wecker' : label;

  /// Was [deviceId] tut. Nicht genannte Geräte klingeln.
  TargetMode modeFor(String deviceId) {
    for (final target in targets) {
      if (target.deviceId == deviceId) return target.mode;
    }
    return TargetMode.ring;
  }
}
