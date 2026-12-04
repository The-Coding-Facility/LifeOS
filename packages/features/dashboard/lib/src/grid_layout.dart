import 'dart:math' as math;

import 'layout.dart';

/// Abstand zwischen den Kacheln.
const double dashboardGap = 12;

/// Spalten für eine Breite: Handy 2, Tablet 3, PC 4.
int gridColumnsFor(double width) => width < 600 ? 2 : (width < 1100 ? 3 : 4);

/// Höhe einer Rasterzeile: 62 % der Zellbreite, 140 bis 180.
double cellHeightFor(double cellWidth) => (cellWidth * 0.62).clamp(140.0, 180.0).toDouble();

/// Eine Kachel, die ins Raster soll.
class GridItem {
  const GridItem(this.id, this.colSpan, this.rowSpan);

  final String id;
  final int colSpan;
  final int rowSpan;
}

/// Wo eine Kachel im Raster liegt.
class GridSlot {
  const GridSlot({required this.id, required this.col, required this.row, required this.colSpan, required this.rowSpan});

  final String id;
  final int col;
  final int row;
  final int colSpan;
  final int rowSpan;

  @override
  bool operator ==(Object other) =>
      other is GridSlot &&
      other.id == id &&
      other.col == col &&
      other.row == row &&
      other.colSpan == colSpan &&
      other.rowSpan == rowSpan;

  @override
  int get hashCode => Object.hash(id, col, row, colSpan, rowSpan);

  @override
  String toString() => 'GridSlot($id @ $col,$row ${colSpan}x$rowSpan)';
}

/// Ergebnis von [packGrid].
class GridPlacement {
  const GridPlacement(this.slots, this.rows);

  final List<GridSlot> slots;
  final int rows;
}

/// Legt die Kacheln der Reihe nach in das Raster, jede an die erste freie
/// Stelle (von oben, dann von links). Spätere kleine Kacheln füllen so
/// Lücken, die eine breite Kachel hinterlassen hat. Zu breite Kacheln
/// werden auf die Spaltenzahl gekürzt.
GridPlacement packGrid(List<GridItem> items, int columns) {
  final width = math.max(1, columns);
  final taken = <List<bool>>[];
  bool isFree(int row, int col, int w, int h) {
    for (var r = row; r < row + h; r++) {
      while (taken.length <= r) {
        taken.add(List.filled(width, false));
      }
      for (var c = col; c < col + w; c++) {
        if (taken[r][c]) return false;
      }
    }
    return true;
  }

  final slots = <GridSlot>[];
  var rows = 0;
  for (final item in items) {
    final w = math.min(math.max(item.colSpan, 1), width);
    final h = math.max(1, item.rowSpan);
    placing:
    for (var row = 0;; row++) {
      for (var col = 0; col + w <= width; col++) {
        if (!isFree(row, col, w, h)) continue;
        for (var r = row; r < row + h; r++) {
          for (var c = col; c < col + w; c++) {
            taken[r][c] = true;
          }
        }
        slots.add(GridSlot(id: item.id, col: col, row: row, colSpan: w, rowSpan: h));
        rows = math.max(rows, row + h);
        break placing;
      }
    }
  }
  return GridPlacement(slots, rows);
}

/// [fromId] nimmt den Platz von [toId] ein; die Kacheln dazwischen rücken
/// um eins. Gibt dieselbe Liste zurück, wenn sich nichts ändert.
List<TileSetting> moveTile(List<TileSetting> tiles, String fromId, String toId) {
  final from = tiles.indexWhere((t) => t.id == fromId);
  final to = tiles.indexWhere((t) => t.id == toId);
  if (from < 0 || to < 0 || from == to) return tiles;
  final next = [...tiles];
  final moved = next.removeAt(from);
  next.insert(to, moved);
  return next;
}

/// Die sichtbare Kachel vor bzw. nach [id] (`null` am Anfang bzw. Ende).
String? neighbourOf(List<TileSetting> tiles, String id, {required bool forward}) {
  final visible = [for (final t in tiles) if (t.on) t.id];
  final index = visible.indexOf(id);
  if (index < 0) return null;
  final other = forward ? index + 1 : index - 1;
  return other >= 0 && other < visible.length ? visible[other] : null;
}
