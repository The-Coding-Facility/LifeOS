import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:lifeos_core/lifeos_core.dart';

import 'ingredient_repository.dart';
import 'meal_plan.dart';
import 'meal_plan_repository.dart';
import 'model.dart';
import 'recipe_repository.dart';
import 'shopping_repository.dart';

/// Werden in `main()` mit den echten Instanzen überschrieben.
final ingredientRepositoryProvider = Provider<IngredientRepository>(
  (ref) => throw UnimplementedError('ingredientRepositoryProvider muss in main() überschrieben werden.'),
);
final recipeRepositoryProvider = Provider<RecipeRepository>(
  (ref) => throw UnimplementedError('recipeRepositoryProvider muss in main() überschrieben werden.'),
);
final mealPlanRepositoryProvider = Provider<MealPlanRepository>(
  (ref) => throw UnimplementedError('mealPlanRepositoryProvider muss in main() überschrieben werden.'),
);
final shoppingRepositoryProvider = Provider<ShoppingRepository>(
  (ref) => throw UnimplementedError('shoppingRepositoryProvider muss in main() überschrieben werden.'),
);

/// Alle Zutaten, nach Namen sortiert.
final ingredientsProvider = StreamProvider<List<Ingredient>>(
  (ref) => ref.watch(ingredientRepositoryProvider).watchAll(),
);

/// Alle Rezepte, nach Titel sortiert.
final recipesProvider = StreamProvider<List<Recipe>>(
  (ref) => ref.watch(recipeRepositoryProvider).watchAll(),
);

/// Die Einkaufsliste, offene Einträge zuerst.
final shoppingItemsProvider = StreamProvider<List<ShoppingItem>>(
  (ref) => ref.watch(shoppingRepositoryProvider).watchAll(),
);

/// Essensplan der Woche, die am Montag [weekStartIso] (`yyyy-mm-dd`) beginnt.
final mealPlanWeekProvider = StreamProvider.family<List<MealPlanEntry>, String>((ref, weekStartIso) {
  final start = parseIsoDate(weekStartIso);
  return ref.watch(mealPlanRepositoryProvider).watchRange(start, DateTime(start.year, start.month, start.day + 6));
});

/// Wählt ein Foto für ein Rezept und liefert es als verkleinertes JPEG,
/// `null` bei Abbruch. [camera]: Kamera statt Galerie/Datei.
typedef RecipeImagePicker = Future<List<int>?> Function({required bool camera});

/// Bildauswahl der App; `null` = keine Fotos (Tests, ohne Plugin).
final recipeImagePickerProvider = Provider<RecipeImagePicker?>((ref) => null);

/// Ob die Kamera angeboten wird (nur am Handy).
final recipeCameraAvailableProvider = Provider<bool>((ref) => false);

/// Fotodaten je Hash; `null`, solange die Datei noch nicht übertragen ist.
/// Fehlt die Datei noch, wird es nach einigen Sekunden erneut versucht.
final recipeImageProvider = FutureProvider.family<Uint8List?, String>((ref, hash) async {
  final bytes = await ref.watch(recipeRepositoryProvider).imageBytes(hash);
  if (bytes == null) {
    final timer = Timer(const Duration(seconds: 10), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  return bytes;
});
