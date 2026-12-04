import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_sport/lifeos_sport.dart';

void main() {
  final day = DateTime(2026, 11, 30);
  const flour = Ingredient(id: 'mehl', name: 'Mehl', kcal: 400);
  const pancakes = Recipe(
    id: 'p',
    title: 'Pfannkuchen',
    servings: 2,
    ingredients: [RecipeIngredient(ingredientId: 'mehl', amount: 100)],
  );

  test('geplante Rezepte je eine Portion, ohne Doppel und ohne Text-Einträge', () {
    final plan = [
      MealPlanEntry(id: '1', date: day, slot: MealSlot.dinner, recipeId: 'p', servings: 4),
      MealPlanEntry(id: '2', date: day, slot: MealSlot.lunch, note: 'Kantine'),
      MealPlanEntry(id: '3', date: day, slot: MealSlot.breakfast, recipeId: 'weg'),
      MealPlanEntry(id: '4', date: DateTime(2026, 12, 1), slot: MealSlot.lunch, recipeId: 'p'),
    ];
    final meals = plannedMealsToLog(
      plan: plan,
      day: day,
      recipes: {'p': pancakes},
      ingredients: {'mehl': flour},
      logs: const [],
    );
    expect(meals.single.label, 'Pfannkuchen');
    expect(meals.single.nutrition.kcal, 200);

    final again = plannedMealsToLog(
      plan: plan,
      day: day,
      recipes: {'p': pancakes},
      ingredients: {'mehl': flour},
      logs: [NutritionLog(id: 'x', date: day, label: 'Pfannkuchen', kcal: 200)],
    );
    expect(again, isEmpty);
  });

  testWidgets('Fortschritts-Kachel zeigt Gewicht und Trainings der Woche', (tester) async {
    await tester.pumpWidget(ProviderScope(
      overrides: [
        bodyEntriesProvider.overrideWith(
          (ref) => Stream.value([
            BodyEntry(date: DateTime(2026, 10, 1), values: const {Measure.weight: 82.5}),
            BodyEntry(date: DateTime(2026, 11, 28), values: const {Measure.weight: 81.0}),
          ]),
        ),
        workoutSessionsProvider.overrideWith(
          (ref) => Stream.value([
            WorkoutSession(id: 'a', startedAt: DateTime(2026, 11, 30, 18), duration: const Duration(minutes: 30)),
            WorkoutSession(id: 'b', startedAt: DateTime(2026, 11, 29, 18), duration: const Duration(minutes: 30)),
          ]),
        ),
      ],
      child: MaterialApp(
        theme: buildLifeosTheme(Brightness.light),
        home: Scaffold(body: SportProgressTile(onOpen: () {}, clock: () => DateTime(2026, 12, 1))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('81 kg'), findsOneWidget);
    expect(find.text('−1,5 kg in 90 Tagen'), findsOneWidget);
    expect(find.text('1 Training diese Woche'), findsOneWidget);
  });
}
