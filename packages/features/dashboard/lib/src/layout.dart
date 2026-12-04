import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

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
    this.sizes = TileSize.values,
    this.defaultSize = TileSize.wide,
  });

  final String id;
  final String title;
  final IconData icon;

  /// Anfangs sichtbar auf Handys bzw. PCs.
  final bool onPhone;
  final bool onDesktop;

  /// Größen, für die die Kachel eine Ansicht hat, von klein nach groß.
  final List<TileSize> sizes;
  final TileSize defaultSize;

  bool visibleByDefault(DeviceClass deviceClass) => deviceClass == DeviceClass.phone ? onPhone : onDesktop;

  /// [wanted], wenn die Kachel diese Größe kann, sonst die Standardgröße.
  TileSize allowedSize(TileSize? wanted) => wanted != null && sizes.contains(wanted) ? wanted : defaultSize;
}

/// Sichtbarkeit und Größe einer Kachel an ihrer Stelle.
class TileSetting {
  const TileSetting({required this.id, required this.on, this.size});

  final String id;
  final bool on;

  /// `null` = Standardgröße der Kachel (gespeichert von älteren Versionen).
  /// Nach [resolveLayout] immer gesetzt.
  final TileSize? size;

  TileSetting copyWith({bool? on, TileSize? size}) => TileSetting(id: id, on: on ?? this.on, size: size ?? this.size);

  Map<String, Object?> toJson() => {'id': id, 'on': on, 'size': ?size?.name};

  @override
  bool operator ==(Object other) => other is TileSetting && other.id == id && other.on == on && other.size == size;

  @override
  int get hashCode => Object.hash(id, on, size);

  @override
  String toString() => 'TileSetting($id, ${on ? 'an' : 'aus'}, ${size?.name})';
}

/// JSON der gespeicherten Anordnung lesen; kaputte Einträge fallen weg.
List<TileSetting> decodeTiles(String json) {
  try {
    final value = jsonDecode(json);
    if (value is! List) return const [];
    return [
      for (final item in value)
        if (item is Map && item['id'] is String)
          TileSetting(id: item['id'] as String, on: item['on'] != false, size: TileSize.byName(item['size'])),
    ];
  } on FormatException {
    return const [];
  }
}

String encodeTiles(List<TileSetting> tiles) => jsonEncode([for (final tile in tiles) tile.toJson()]);

/// Die Anordnung, die angezeigt wird: gespeicherte Reihenfolge ohne
/// unbekannte oder doppelte Kacheln, danach alle neuen Kacheln mit ihrer
/// Standard-Sichtbarkeit. Ohne gespeicherte Anordnung gilt der Katalog.
/// Jede Kachel hat danach eine Größe, die sie auch kann.
List<TileSetting> resolveLayout(List<TileSetting>? stored, List<TileInfo> catalog, DeviceClass deviceClass) {
  final known = {for (final tile in catalog) tile.id: tile};
  final result = <TileSetting>[];
  final seen = <String>{};
  for (final tile in stored ?? const <TileSetting>[]) {
    final info = known[tile.id];
    if (info == null || !seen.add(tile.id)) continue;
    result.add(TileSetting(id: tile.id, on: tile.on, size: info.allowedSize(tile.size)));
  }
  for (final tile in catalog) {
    if (seen.add(tile.id)) {
      result.add(TileSetting(id: tile.id, on: tile.visibleByDefault(deviceClass), size: tile.defaultSize));
    }
  }
  return result;
}
