import 'dart:async';

import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'entity_schema.dart';

/// Ein gelöschter Eintrag im Papierkorb.
class TrashEntry {
  const TrashEntry({
    required this.entity,
    required this.id,
    required this.label,
    required this.title,
    required this.deletedAt,
    required this.deletedBy,
  });

  final String entity;
  final String id;

  /// Art, z. B. „Aufgabe“.
  final String label;
  final String title;
  final DateTime deletedAt;

  /// Gerät, das gelöscht hat.
  final String deletedBy;
}

/// Was ein Gerät in einem Zug gelöscht hat, z. B. ein Projekt mit seinen
/// Unterpunkten. Kommt nur zusammen zurück.
class TrashGroup {
  const TrashGroup(this.entries);

  /// Der wichtigste Eintrag zuerst.
  final List<TrashEntry> entries;

  TrashEntry get main => entries.first;
  int get others => entries.length - 1;
  DateTime get deletedAt => main.deletedAt;
}

/// Papierkorb: Tombstones der letzten [retention] aus allen Fachtabellen.
/// Wiederherstellen ist eine normale Änderung und gilt auf allen Geräten.
class TrashRepository {
  TrashRepository(
    this._db,
    ChangeRecorder recorder, {
    DateTime Function()? clock,
    this.retention = const Duration(days: 30),
    this.window = const Duration(seconds: 3),
  })  : _writer = RecordWriter(_db, recorder),
        _clock = clock ?? DateTime.now;

  /// Was im Papierkorb erscheint: Tabelle → (Art, Titelspalte). Die
  /// Reihenfolge bestimmt, welcher Eintrag eine Gruppe anführt.
  static const Map<String, (String, String?)> trashable = {
    'projects': ('Projekt', 'name'),
    'learning_areas': ('Lernbereich', 'name'),
    'recipes': ('Rezept', 'title'),
    'training_plans': ('Trainingsplan', 'name'),
    'habits': ('Habit', 'name'),
    'saving_goals': ('Sparziel', 'name'),
    'calendar_events': ('Termin', 'title'),
    'tasks': ('Aufgabe', 'title'),
    'notes': ('Notiz', 'title'),
    'finance_entries': ('Buchung', 'title'),
    'finance_recurring': ('Dauerauftrag', 'title'),
    'daily_reports': ('Daily Report', 'date'),
    'alarms': ('Wecker', 'label'),
    'ingredients': ('Zutat', 'name'),
    'shopping_items': ('Einkauf', 'name'),
    'meal_plan_entries': ('Essensplan', 'date'),
    'glossary_entries': ('Glossar', 'term'),
    'flashcards': ('Karteikarte', 'question'),
    'learning_resources': ('Lernressource', 'title'),
    'study_sessions': ('Lerneinheit', null),
    'exercises': ('Übung', 'name'),
    'workout_sessions': ('Training', null),
    'body_measurements': ('Körperdaten', 'date'),
    'nutrition_logs': ('Tracker', 'label'),
    'tags': ('Tag', 'name'),
  };

  final LifeosDatabase _db;
  final RecordWriter _writer;
  final DateTime Function() _clock;
  final Duration retention;
  final Duration window;

  Future<List<TrashGroup>> load() async {
    final cutoff = _clock().toUtc().subtract(retention);
    final entries = <TrashEntry>[];
    for (final MapEntry(key: entity, value: (label, titleColumn)) in trashable.entries) {
      final schema = defaultEntitySchemas[entity];
      if (schema == null) continue;
      final rows = await _db.customSelect('SELECT * FROM "${schema.table}" WHERE deleted_hlc IS NOT NULL').get();
      for (final row in rows) {
        final Hlc hlc;
        try {
          hlc = Hlc.parse('${row.data['deleted_hlc']}');
        } on FormatException {
          continue;
        }
        final at = DateTime.fromMillisecondsSinceEpoch(hlc.millis, isUtc: true);
        if (at.isBefore(cutoff)) continue;
        final title = titleColumn == null ? '' : '${row.data[titleColumn] ?? ''}'.trim();
        entries.add(
          TrashEntry(
            entity: entity,
            id: '${row.data['id']}',
            label: label,
            title: title.isEmpty ? label : title,
            deletedAt: at,
            deletedBy: hlc.nodeId,
          ),
        );
      }
    }
    entries.sort((a, b) => b.deletedAt.compareTo(a.deletedAt));

    // Je Gerät eine offene Gruppe, damit sich Löschungen zweier Geräte
    // nicht gegenseitig zerteilen.
    final groups = <List<TrashEntry>>[];
    final open = <String, List<TrashEntry>>{};
    for (final entry in entries) {
      final current = open[entry.deletedBy];
      if (current != null && current.last.deletedAt.difference(entry.deletedAt) <= window) {
        current.add(entry);
      } else {
        final group = [entry];
        groups.add(group);
        open[entry.deletedBy] = group;
      }
    }
    final order = trashable.keys.toList();
    return [
      for (final group in groups)
        TrashGroup(
          [...group]..sort((a, b) {
              final byEntity = order.indexOf(a.entity).compareTo(order.indexOf(b.entity));
              return byEntity != 0 ? byEntity : b.deletedAt.compareTo(a.deletedAt);
            }),
        ),
    ];
  }

  /// Aktueller Inhalt und jede Änderung.
  Stream<List<TrashGroup>> watch() {
    late final StreamController<List<TrashGroup>> controller;
    StreamSubscription<Object?>? updates;
    Future<void> emit() async {
      final groups = await load();
      if (!controller.isClosed) controller.add(groups);
    }

    controller = StreamController<List<TrashGroup>>(
      onListen: () {
        emit();
        updates = _db.tableUpdates().listen((_) => emit());
      },
      onCancel: () {
        // Nicht auf das Abmelden warten, damit Schließen nie hängt.
        updates?.cancel();
      },
    );
    return controller.stream;
  }

  /// Holt die ganze Gruppe zurück, auf allen Geräten.
  Future<void> restore(TrashGroup group) {
    return _db.transaction(() async {
      for (final entry in group.entries) {
        final schema = defaultEntitySchemas[entry.entity];
        if (schema == null) continue;
        final row = await _db
            .customSelect('SELECT * FROM "${schema.table}" WHERE id = ?', variables: [Variable<String>(entry.id)])
            .getSingleOrNull();
        if (row == null || row.data['deleted_hlc'] == null) continue;
        final groups = {
          for (final MapEntry(key: name, value: columns) in schema.groups.entries)
            name: {for (final column in columns) column: row.data[column]},
        };
        await _writer.revive(entry.entity, schema.tableOf(_db), entry.id, groups);
      }
    });
  }
}
