import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';

import 'model.dart';

/// Geplante Rezepte von [day] als Tracker-Einträge, je eine Portion.
/// Rezepte, die an dem Tag schon mit gleichem Namen eingetragen sind,
/// fehlen (zweimal übernehmen erzeugt keine Doppel). Freie Texte und
/// gelöschte Rezepte zählen nicht.
List<({String label, Nutrition nutrition})> plannedMealsToLog({
  required Iterable<MealPlanEntry> plan,
  required DateTime day,
  required Map<String, Recipe> recipes,
  required Map<String, Ingredient> ingredients,
  required Iterable<NutritionLog> logs,
}) {
  final key = isoDate(day);
  final taken = {
    for (final log in logs)
      if (isoDate(log.date) == key) log.label,
  };
  final result = <({String label, Nutrition nutrition})>[];
  final entries = [for (final e in plan) if (isoDate(e.date) == key) e]
    ..sort((a, b) => a.slot.index.compareTo(b.slot.index));
  for (final entry in entries) {
    final recipe = recipes[entry.recipeId];
    if (recipe == null || !taken.add(recipe.title)) continue;
    result.add((label: recipe.title, nutrition: perServing(recipeNutrition(recipe, ingredients), recipe.servings)));
  }
  return result;
}
