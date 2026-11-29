import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_finance/lifeos_finance.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

void main() {
  const flour = Ingredient(id: 'mehl', name: 'Mehl', kcal: 350, protein: 10, fat: 1);
  const egg = Ingredient(id: 'ei', name: 'Ei', unit: IngredientUnit.piece, kcal: 80, protein: 7, fat: 5);
  const pancakes = Recipe(
    id: 'pfannkuchen',
    title: 'Pfannkuchen',
    servings: 4,
    ingredients: [RecipeIngredient(ingredientId: 'mehl', amount: 200), RecipeIngredient(ingredientId: 'ei', amount: 4)],
  );
  const bread = Recipe(id: 'brot', title: 'Brot', servings: 0, ingredients: [RecipeIngredient(ingredientId: 'mehl', amount: 500)]);
  final recipes = {pancakes.id: pancakes, bread.id: bread};
  final ingredients = {flour.id: flour, egg.id: egg};

  group('Woche', () {
    test('Wochenbeginn und Kalenderwoche, auch über den Jahreswechsel', () {
      expect(weekStart(DateTime(2026, 11, 29, 21)), DateTime(2026, 11, 23));
      expect(weekStart(DateTime(2026, 11, 23)), DateTime(2026, 11, 23));
      expect(weekStart(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
      expect(mealPlanWeekNumber(DateTime(2026, 11, 29)), 48);
      expect(mealPlanWeekNumber(DateTime(2027, 1, 1)), 53);
      expect(mealPlanWeekNumber(DateTime(2025, 12, 29)), 1);
      expect(weekDays(DateTime(2026, 12, 28)).last, DateTime(2027, 1, 3));
    });

    test('Nährwerte eines Tages: je Rezept eine Portion, Text zählt nicht', () {
      final day = DateTime(2026, 11, 30);
      final entries = [
        MealPlanEntry(id: '1', date: day, slot: MealSlot.breakfast, recipeId: 'pfannkuchen', servings: 2),
        MealPlanEntry(id: '2', date: day, slot: MealSlot.dinner, note: 'Essen gehen'),
        MealPlanEntry(id: '3', date: DateTime(2026, 12, 1), slot: MealSlot.lunch, recipeId: 'pfannkuchen'),
      ];
      // Pfannkuchen gesamt: 700 + 320 kcal, eine von vier Portionen.
      expect(dayNutrition(entries, day, recipes, ingredients).kcal, closeTo(255, 0.001));
    });

    test('Einkaufsmengen nach Portionen, zusammengezählt, gelöschte Rezepte fehlen', () {
      final day = DateTime(2026, 11, 30);
      final amounts = shoppingAmounts([
        MealPlanEntry(id: '1', date: day, slot: MealSlot.breakfast, recipeId: 'pfannkuchen', servings: 2),
        MealPlanEntry(id: '2', date: day, slot: MealSlot.lunch, recipeId: 'brot', servings: 1),
        MealPlanEntry(id: '3', date: day, slot: MealSlot.dinner, recipeId: 'weg', servings: 3),
        MealPlanEntry(id: '4', date: day, slot: MealSlot.snack, note: 'Obst'),
      ], recipes, ingredients);
      expect([for (final a in amounts) '${a.ingredient.name}:${a.amount}'], ['Ei:2.0', 'Mehl:600.0']);
    });
  });

  group('Speichern', () {
    late LifeosDatabase dbA;
    late LifeosDatabase dbB;
    late MealPlanRepository planA;
    late MealPlanRepository planB;
    late SyncEngine engineA;
    late SyncEngine engineB;
    late ChangeRecorder recorderA;

    setUp(() async {
      dbA = LifeosDatabase(NativeDatabase.memory());
      dbB = LifeosDatabase(NativeDatabase.memory());
      recorderA = await ChangeRecorder.open(dbA);
      final recorderB = await ChangeRecorder.open(dbB);
      planA = MealPlanRepository(dbA, recorderA);
      planB = MealPlanRepository(dbB, recorderB);
      engineA = SyncEngine(dbA, recorderA);
      engineB = SyncEngine(dbB, recorderB);
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
    });

    Future<void> exchange() async {
      await engineB.applyEntries(await engineA.entriesMissingFrom(await engineB.versionVector()));
      await engineA.applyEntries(await engineB.entriesMissingFrom(await engineA.versionVector()));
    }

    test('planen, auf dem anderen Gerät ändern und löschen', () async {
      final monday = DateTime(2026, 11, 30);
      final id = await planA.add(date: monday, slot: MealSlot.lunch, recipeId: 'pfannkuchen', servings: 2);
      await planA.add(date: DateTime(2026, 12, 7), slot: MealSlot.lunch, note: 'Nächste Woche');
      await exchange();

      var week = await planB.watchRange(monday, DateTime(2026, 12, 6)).first;
      expect(week.single.servings, 2);
      expect(week.single.slot, MealSlot.lunch);

      await planB.update(week.single, note: 'Essen gehen');
      await exchange();
      week = await planA.watchRange(monday, DateTime(2026, 12, 6)).first;
      expect(week.single.recipeId, isNull);
      expect(week.single.note, 'Essen gehen');

      await planA.delete(id);
      await exchange();
      expect(await planB.watchRange(monday, DateTime(2026, 12, 6)).first, isEmpty);
      await expectLater(planA.add(date: monday, slot: MealSlot.snack), throwsArgumentError);
    });

    test('Wochenzutaten werden mit offenen Einträgen zusammengelegt', () async {
      final today = DateTime(2026, 11, 29);
      final finance = FinanceRepository(dbA, recorderA, clock: () => today);
      final shopping = ShoppingRepository(dbA, recorderA, finance, clock: () => today);
      final kitchen = IngredientRepository(dbA, recorderA);
      final mehlId = await kitchen.create(name: 'Mehl', unit: IngredientUnit.gram, kcal: 350);
      final mehl = (await kitchen.watchAll().first).single;
      expect(mehl.id, mehlId);

      await shopping.addAmounts([(ingredient: mehl, amount: 100, recipeId: null)]);
      final count = await shopping.addAmounts([(ingredient: mehl, amount: 600, recipeId: 'pfannkuchen'), (ingredient: mehl, amount: 0, recipeId: null)]);
      expect(count, 1);
      final items = await shopping.watchAll().first;
      expect(items.single.amount, 700);
    });
  });
}
