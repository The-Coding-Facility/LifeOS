import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'entity_schema.dart';

/// Ein offener Konflikt, lesbar aufbereitet.
class ConflictItem {
  const ConflictItem({
    required this.id,
    required this.entity,
    required this.entityLabel,
    required this.recordId,
    required this.title,
    required this.group,
    required this.groupLabel,
    required this.other,
    required this.current,
    required this.detectedAt,
    required this.recordExists,
    this.currentLabel = 'Angezeigt',
    this.otherLabel = 'Andere Version',
  });

  final String id;
  final String entity;

  /// z. B. „Termin“.
  final String entityLabel;
  final String recordId;

  /// Titel des Eintrags, z. B. „Zahnarzt“.
  final String title;
  final String group;

  /// z. B. „Zeit“.
  final String groupLabel;

  /// Die nicht angezeigte Version (Spalte → Wert).
  final Map<String, Object?> other;

  /// Die aktuell angezeigte Version.
  final Map<String, Object?> current;
  final DateTime detectedAt;

  /// `false`, wenn der Eintrag inzwischen gelöscht ist.
  final bool recordExists;

  /// Beschriftung der angezeigten Version, z. B. „Google-Version“.
  final String currentLabel;

  /// Beschriftung der anderen Version.
  final String otherLabel;
}

/// Kennzeichen in `losing_hlc`/`winning_hlc` für Fassungen von Google.
const String googleConflictMarker = 'google:';

/// Lesbare Namen für Tabellen und ihre Titelspalte.
const _entities = <String, (String label, String? titleColumn)>{
  'tasks': ('Aufgabe', 'title'),
  'notes': ('Notiz', 'title'),
  'tags': ('Tag', 'name'),
  'calendar_events': ('Termin', 'title'),
  'finance_entries': ('Buchung', 'title'),
  'finance_recurring': ('Dauerauftrag', 'title'),
  'saving_goals': ('Sparziel', 'name'),
  'daily_reports': ('Daily Report', 'date'),
  'habits': ('Habit', 'name'),
  'habit_checks': ('Habit-Haken', 'date'),
  'projects': ('Projekt', 'name'),
  'ingredients': ('Zutat', 'name'),
  'recipes': ('Rezept', 'title'),
  'shopping_items': ('Einkauf', 'name'),
  'learning_areas': ('Lernbereich', 'name'),
  'glossary_entries': ('Glossar', 'term'),
  'flashcards': ('Karteikarte', 'question'),
  'learning_resources': ('Lernressource', 'title'),
  'study_sessions': ('Lerneinheit', null),
  'body_measurements': ('Körperdaten', 'date'),
  'nutrition_logs': ('Tracker', 'label'),
  'sport_goals': ('Sportziele', null),
  'exercises': ('Übung', 'name'),
  'training_plans': ('Trainingsplan', 'name'),
  'workout_sessions': ('Training', null),
  'alarms': ('Wecker', 'label'),
  'blobs': ('Datei', 'name'),
  'meal_plan_entries': ('Essensplan', 'date'),
  'dashboard_layouts': ('Übersicht', 'id'),
  'google_config': ('Google-Einstellung', null),
  'google_calendars': ('Google-Kalender', 'name'),
  'google_links': ('Google-Verknüpfung', null),
};

/// Lesbare Namen der Feldgruppen; unbekannte bleiben, wie sie sind.
const _groups = <String, String>{
  'title': 'Titel',
  'details': 'Details',
  'done': 'Erledigt',
  'due': 'Fälligkeit',
  'project': 'Projekt',
  'body': 'Text',
  'pinned': 'Angeheftet',
  'learning_area': 'Lernbereich',
  'scope': 'Bereich',
  'name': 'Name',
  'color': 'Farbe',
  'limit': 'Budget',
  'time': 'Zeit',
  'recurrence': 'Wiederholung',
  'tags': 'Tags',
  'reminder': 'Erinnerung',
  'training_plan': 'Trainingsplan',
  'amount': 'Betrag',
  'date': 'Datum',
  'link': 'Verknüpfung',
  'schedule': 'Rhythmus',
  'target': 'Ziel',
  'successes': 'Erfolge',
  'learned': 'Gelerntes',
  'checks': 'Haken',
  'sleep': 'Schlaf',
  'activities': 'Aktivitäten',
  'archived': 'Archiviert',
  'description': 'Beschreibung',
  'deadline': 'Deadline',
  'status': 'Status',
  'unit': 'Einheit',
  'nutrition': 'Nährwerte',
  'ingredients': 'Zutaten',
  'preparation': 'Zubereitung',
  'item': 'Eintrag',
  'checked': 'Abgehakt',
  'term': 'Begriff',
  'explanation': 'Erklärung',
  'question': 'Frage',
  'answer': 'Antwort',
  'note': 'Notiz',
  'entry': 'Eintrag',
  'category': 'Kategorie',
  'kind': 'Art',
  'steps': 'Schritte',
  'label': 'Name',
  'repeat': 'Wiederholung',
  'enabled': 'An/Aus',
  'sound': 'Ton',
  'snooze': 'Schlummern',
  'light': 'Lichtwecken',
  'targets': 'Geräte',
  'weight': 'Gewicht',
  'plan': 'Tag und Mahlzeit',
  'meal': 'Gericht',
  'calendar': 'Kalender',
  'client': 'Zugangsdaten',
  'defaults': 'Standard-Kalender',
  'state': 'Verbindung',
  'upload': 'Übernahme',
  'info': 'Angaben',
  'selected': 'Auswahl',
  'image': 'Bild',
};

/// Konflikte anzeigen und auflösen. Eine Entscheidung ist ein normaler
/// synchronisierter Datensatz in `conflict_decisions`; dadurch schließt
/// sie den Konflikt auf allen Geräten.
class ConflictRepository {
  ConflictRepository(this._db, ChangeRecorder recorder, {Map<String, EntitySchema>? schemas})
      : _writer = RecordWriter(_db, recorder),
        _schemas = schemas ?? defaultEntitySchemas;

  final LifeosDatabase _db;
  final RecordWriter _writer;
  final Map<String, EntitySchema> _schemas;

  static String entityLabel(String entity) => _entities[entity]?.$1 ?? entity;

  static String groupLabel(String group) => _groups[group] ?? group;

  /// Offene, noch nicht entschiedene Konflikte, neueste zuerst.
  Stream<List<ConflictItem>> watchOpen() {
    final query = _db.customSelect(
      'SELECT * FROM sync_conflicts WHERE resolved = 0 '
      'AND id NOT IN (SELECT id FROM conflict_decisions) ORDER BY created_at DESC',
      readsFrom: {_db.syncConflicts, _db.conflictDecisions},
    );
    return query.watch().asyncMap((rows) async {
      final items = <ConflictItem>[];
      for (final row in rows) {
        final item = await _item(row.data);
        if (item != null) items.add(item);
      }
      return items;
    });
  }

  Future<ConflictItem?> _item(Map<String, Object?> data) async {
    final entity = data['entity'] as String;
    final recordId = data['record_id'] as String;
    final group = data['field_group'] as String;
    final schema = _schemas[entity];
    Map<String, Object?> other;
    try {
      final decoded = jsonDecode(data['losing_values'] as String);
      other = decoded is Map ? Map<String, Object?>.from(decoded) : const {};
    } on FormatException {
      other = const {};
    }
    final columns = schema?.groups[group] ?? other.keys.toList();
    final titleColumn = _entities[entity]?.$2;
    final row = schema == null
        ? null
        : await _db.customSelect(
            'SELECT * FROM ${schema.table} WHERE id = ?',
            variables: [Variable<String>(recordId)],
          ).getSingleOrNull();
    final exists = row != null && row.data['deleted_hlc'] == null;
    final googleLost = '${data['losing_hlc']}'.startsWith(googleConflictMarker);
    final googleWon = '${data['winning_hlc']}'.startsWith(googleConflictMarker);
    final title = titleColumn == null ? '' : '${row?.data[titleColumn] ?? ''}'.trim();
    return ConflictItem(
      id: data['id'] as String,
      entity: entity,
      entityLabel: entityLabel(entity),
      recordId: recordId,
      title: title.isEmpty ? '(ohne Titel)' : title,
      group: group,
      groupLabel: groupLabel(group),
      other: {for (final column in columns) if (other.containsKey(column)) column: other[column]},
      current: {
        for (final column in columns)
          if (other.containsKey(column)) column: row?.data[column],
      },
      detectedAt: DateTime.fromMillisecondsSinceEpoch(data['created_at'] as int, isUtc: true).toLocal(),
      recordExists: exists,
      currentLabel: googleWon ? 'Google-Version' : (googleLost ? 'LifeOS-Version' : 'Angezeigt'),
      otherLabel: googleLost ? 'Google-Version' : (googleWon ? 'LifeOS-Version' : 'Andere Version'),
    );
  }

  /// Übernimmt die andere Version als neue Änderung. Ist der Eintrag
  /// inzwischen gelöscht, wird nur entschieden.
  Future<void> takeOther(ConflictItem conflict) {
    return _db.transaction(() async {
      final schema = _schemas[conflict.entity];
      if (schema != null && conflict.recordExists && conflict.other.isNotEmpty) {
        final row = await _db.customSelect(
          'SELECT deleted_hlc FROM ${schema.table} WHERE id = ?',
          variables: [Variable<String>(conflict.recordId)],
        ).getSingleOrNull();
        if (row != null && row.data['deleted_hlc'] == null) {
          await _writer.update(conflict.entity, schema.tableOf(_db), conflict.recordId, {
            conflict.group: conflict.other,
          });
        }
      }
      await _decide(conflict.id, 'theirs');
    });
  }

  /// Behält die angezeigte Version.
  Future<void> keepCurrent(ConflictItem conflict) => _db.transaction(() => _decide(conflict.id, 'mine'));

  Future<void> _decide(String id, String choice) async {
    final existing = await (_db.select(_db.conflictDecisions)..where((d) => d.id.equals(id))).getSingleOrNull();
    if (existing == null) {
      await _writer.insert('conflict_decisions', _db.conflictDecisions, id, {
        'choice': {'choice': choice},
      });
    }
    await (_db.update(_db.syncConflicts)..where((c) => c.id.equals(id)))
        .write(const SyncConflictsCompanion(resolved: Value(true)));
  }
}
