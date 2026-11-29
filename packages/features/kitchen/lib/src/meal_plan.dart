import 'package:lifeos_core/lifeos_core.dart';

import 'model.dart';
import 'nutrition.dart';

/// Mahlzeit im Wochenplan.
enum MealSlot {
  breakfast('breakfast', 'Frühstück'),
  lunch('lunch', 'Mittag'),
  dinner('dinner', 'Abend'),
  snack('snack', 'Snack');

  const MealSlot(this.key, this.label);

  final String key;
  final String label;

  static MealSlot fromKey(String key) =>
      values.firstWhere((slot) => slot.key == key, orElse: () => MealSlot.lunch);
}

/// Ein Platz im Wochenplan: ein Rezept mit Portionen oder ein freier Text.
class MealPlanEntry {
  const MealPlanEntry({
    required this.id,
    required this.date,
    required this.slot,
    this.recipeId,
    this.note = '',
    this.servings = 1,
  });

  final String id;

  /// Lokale Mitternacht.
  final DateTime date;
  final MealSlot slot;
  final String? recipeId;
  final String note;

  /// Für wie viele Portionen eingekauft wird.
  final double servings;
}

/// Montag der Woche von [day].
DateTime weekStart(DateTime day) {
  final date = dateOnly(day);
  return DateTime(date.year, date.month, date.day - (date.weekday - 1));
}

/// Kalenderwoche nach ISO 8601 (Woche mit dem ersten Donnerstag ist KW 1).
int mealPlanWeekNumber(DateTime day) {
  final date = dateOnly(day);
  final thursday = DateTime(date.year, date.month, date.day + (4 - date.weekday));
  final firstThursday = DateTime(thursday.year, 1, 4);
  final firstWeekStart = DateTime(firstThursday.year, 1, 4 - (firstThursday.weekday - 1));
  return 1 + (DateTime.utc(thursday.year, thursday.month, thursday.day)
              .difference(DateTime.utc(firstWeekStart.year, firstWeekStart.month, firstWeekStart.day))
              .inDays ~/
          7);
}

/// Die sieben Tage ab [start].
List<DateTime> weekDays(DateTime start) => [for (var i = 0; i < 7; i++) DateTime(start.year, start.month, start.day + i)];

/// Nährwerte von [day] für eine Person: je geplantem Rezept eine Portion.
Nutrition dayNutrition(
  Iterable<MealPlanEntry> entries,
  DateTime day,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) {
  var total = Nutrition.zero;
  final key = isoDate(day);
  for (final entry in entries) {
    if (isoDate(entry.date) != key) continue;
    final recipe = recipes[entry.recipeId];
    if (recipe == null) continue;
    total = total + perServing(recipeNutrition(recipe, ingredients), recipe.servings);
  }
  return total;
}

/// Zutatenmengen für [entries]: Rezeptmenge × geplante Portionen /
/// Rezeptportionen, gleiche Zutaten zusammengezählt. Einträge ohne Rezept
/// oder mit gelöschtem Rezept zählen nicht.
List<({Ingredient ingredient, double amount, String? recipeId})> shoppingAmounts(
  Iterable<MealPlanEntry> entries,
  Map<String, Recipe> recipes,
  Map<String, Ingredient> ingredients,
) {
  final amounts = <String, double>{};
  final sources = <String, String>{};
  for (final entry in entries) {
    final recipe = recipes[entry.recipeId];
    if (recipe == null || entry.servings <= 0) continue;
    final factor = entry.servings / (recipe.servings < 1 ? 1 : recipe.servings);
    for (final item in recipe.ingredients) {
      if (!ingredients.containsKey(item.ingredientId)) continue;
      amounts[item.ingredientId] = (amounts[item.ingredientId] ?? 0) + item.amount * factor;
      sources.putIfAbsent(item.ingredientId, () => recipe.id);
    }
  }
  final result = [
    for (final MapEntry(key: id, value: amount) in amounts.entries)
      (ingredient: ingredients[id]!, amount: _rounded(amount), recipeId: sources[id]),
  ];
  result.sort((a, b) => a.ingredient.name.toLowerCase().compareTo(b.ingredient.name.toLowerCase()));
  return result;
}

/// Auf zwei Nachkommastellen, damit 3 × 33,333 g nicht 99,999 g ergibt.
double _rounded(double value) => (value * 100).roundToDouble() / 100;
