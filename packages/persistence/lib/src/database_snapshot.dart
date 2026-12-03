import 'package:drift/drift.dart';

import 'database.dart';
import 'record_writer.dart';

/// Alle Tabellen als Zeilen, für Sicherungen. Bewusst logisch statt als
/// Kopie der Datei: So wandert kein Datenbankschlüssel mit, und eine ältere
/// Sicherung passt in ein neueres Schema.
class DatabaseSnapshot {
  const DatabaseSnapshot._();

  /// Tabellenname → Zeilen (Spaltenname → Wert).
  static Future<Map<String, List<Map<String, Object?>>>> export(LifeosDatabase db) async {
    final result = <String, List<Map<String, Object?>>>{};
    for (final table in db.allTables) {
      final name = table.actualTableName;
      final rows = await db.customSelect('SELECT * FROM "$name"').get();
      result[name] = [for (final row in rows) Map<String, Object?>.from(row.data)];
    }
    return result;
  }

  /// Ersetzt den Inhalt aller Tabellen durch [tables] in einer Transaktion.
  /// Unbekannte Tabellen und Spalten werden übersprungen; fehlende Spalten
  /// bekommen ihre Standardwerte.
  static Future<void> restore(LifeosDatabase db, Map<String, List<Map<String, Object?>>> tables) {
    return db.transaction(() async {
      for (final table in db.allTables) {
        final name = table.actualTableName;
        final known = {for (final column in table.$columns) column.name};
        await db.customUpdate('DELETE FROM "$name"', updates: {table}, updateKind: UpdateKind.delete);
        for (final row in tables[name] ?? const <Map<String, Object?>>[]) {
          final entries = [
            for (final entry in row.entries)
              if (known.contains(entry.key)) entry,
          ];
          if (entries.isEmpty) continue;
          await db.customInsert(
            'INSERT INTO "$name" (${entries.map((e) => '"${e.key}"').join(', ')}) '
            'VALUES (${List.filled(entries.length, '?').join(', ')})',
            variables: [for (final entry in entries) RecordWriter.variableOf(entry.value)],
            updates: {table},
          );
        }
      }
    });
  }
}
