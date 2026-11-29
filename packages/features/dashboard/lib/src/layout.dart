import 'dart:convert';

import 'package:flutter/widgets.dart';

/// Handy und Tablet teilen sich eine Anordnung, PCs eine andere.
enum DeviceClass {
  phone('phone', 'Handy'),
  desktop('desktop', 'PC');

  const DeviceClass(this.key, this.label);

  final String key;
  final String label;
}

/// Eine Kachel, die die App anbieten kann.
class TileInfo {
  const TileInfo({
    required this.id,
    required this.title,
    required this.icon,
    this.onPhone = true,
    this.onDesktop = true,
  });

  final String id;
  final String title;
  final IconData icon;

  /// Anfangs sichtbar auf Handys bzw. PCs.
  final bool onPhone;
  final bool onDesktop;

  bool visibleByDefault(DeviceClass deviceClass) => deviceClass == DeviceClass.phone ? onPhone : onDesktop;
}

/// Sichtbarkeit einer Kachel an ihrer Stelle.
class TileSetting {
  const TileSetting({required this.id, required this.on});

  final String id;
  final bool on;

  TileSetting copyWith({bool? on}) => TileSetting(id: id, on: on ?? this.on);

  Map<String, Object?> toJson() => {'id': id, 'on': on};

  @override
  bool operator ==(Object other) => other is TileSetting && other.id == id && other.on == on;

  @override
  int get hashCode => Object.hash(id, on);
}

/// JSON der gespeicherten Anordnung lesen; kaputte Einträge fallen weg.
List<TileSetting> decodeTiles(String json) {
  try {
    final value = jsonDecode(json);
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map && item['id'] is String) TileSetting(id: item['id'] as String, on: item['on'] != false),
    ];
  } on FormatException {
    return const [];
  }
}

String encodeTiles(List<TileSetting> tiles) => jsonEncode([for (final tile in tiles) tile.toJson()]);

/// Die Anordnung, die angezeigt wird: gespeicherte Reihenfolge ohne
/// unbekannte oder doppelte Kacheln, danach alle neuen Kacheln mit ihrer
/// Standard-Sichtbarkeit. Ohne gespeicherte Anordnung gilt der Katalog.
List<TileSetting> resolveLayout(List<TileSetting>? stored, List<TileInfo> catalog, DeviceClass deviceClass) {
  final known = {for (final tile in catalog) tile.id: tile};
  final result = <TileSetting>[];
  final seen = <String>{};
  for (final tile in stored ?? const <TileSetting>[]) {
    if (!known.containsKey(tile.id) || !seen.add(tile.id)) continue;
    result.add(tile);
  }
  for (final tile in catalog) {
    if (seen.add(tile.id)) result.add(TileSetting(id: tile.id, on: tile.visibleByDefault(deviceClass)));
  }
  return result;
}
