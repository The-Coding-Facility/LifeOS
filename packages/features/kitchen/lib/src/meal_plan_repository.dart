import 'package:drift/drift.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'meal_plan.dart';

/// Einträge des Wochen-Essensplans.
class MealPlanRepository {
  MealPlanRepository(this._db, ChangeRecorder recorder) : _writer = RecordWriter(_db, recorder);

  final LifeosDatabase _db;
  final RecordWriter _writer;

  static const _entity = 'meal_plan_entries';

  /// Einträge von [from] bis einschließlich [to].
  Stream<List<MealPlanEntry>> watchRange(DateTime from, DateTime to) {
    final query = _db.select(_db.mealPlanEntries)
      ..where(
        (m) =>
            m.deletedHlc.isNull() &
            m.date.isBiggerOrEqualValue(isoDate(from)) &
            m.date.isSmallerOrEqualValue(isoDate(to)),
      )
      ..orderBy([(m) => OrderingTerm.asc(m.date), (m) => OrderingTerm.asc(m.createdAt)]);
    return query.watch().map((rows) => [for (final row in rows) _entry(row)]);
  }

  /// Plant ein Rezept oder (ohne [recipeId]) einen freien Text ein.
  Future<String> add({
    required DateTime date,
    required MealSlot slot,
    String? recipeId,
    String note = '',
    double servings = 1,
  }) async {
    if (recipeId == null && note.trim().isEmpty) throw ArgumentError('Rezept oder Text fehlt.');
    return _db.transaction(() async {
      final id = Ids.newId();
      await _writer.insert(_entity, _db.mealPlanEntries, id, {
        'plan': {'date': isoDate(date), 'slot': slot.key},
        'meal': {'recipe_id': recipeId, 'note': note.trim(), 'servings': servings <= 0 ? 1.0 : servings},
      });
      return id;
    });
  }

  /// Ändert Rezept, Text oder Portionen.
  Future<void> update(MealPlanEntry entry, {String? recipeId, String note = '', double servings = 1}) {
    return _db.transaction(
      () => _writer.update(_entity, _db.mealPlanEntries, entry.id, RecordWriter.changedGroups(
        const {
          'meal': ['recipe_id', 'note', 'servings'],
        },
        {'recipe_id': recipeId, 'note': note.trim(), 'servings': servings <= 0 ? 1.0 : servings},
        {'recipe_id': entry.recipeId, 'note': entry.note, 'servings': entry.servings},
      )),
    );
  }

  Future<void> delete(String id) => _db.transaction(() => _writer.delete(_entity, _db.mealPlanEntries, id));

  static MealPlanEntry _entry(MealPlanEntryRow row) {
    DateTime date;
    try {
      date = parseIsoDate(row.date);
    } on FormatException {
      date = DateTime(1970);
    }
    return MealPlanEntry(
      id: row.id,
      date: date,
      slot: MealSlot.fromKey(row.slot),
      recipeId: row.recipeId,
      note: row.note,
      servings: row.servings,
    );
  }
}
