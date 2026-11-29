import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../meal_plan.dart';
import '../model.dart';
import '../providers.dart';
import 'meal_plan_tab.dart';

/// Dashboard-Kachel: was heute laut Wochenplan auf dem Tisch steht.
class MealPlanTodayTile extends ConsumerWidget {
  const MealPlanTodayTile({super.key, required this.onOpen, this.clock});

  final VoidCallback onOpen;
  final DateTime Function()? clock;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final today = dateOnly((clock ?? DateTime.now)());
    final entries = [
      for (final entry in ref.watch(mealPlanWeekProvider(isoDate(weekStart(today)))).value ?? const <MealPlanEntry>[])
        if (entry.date == today) entry,
    ];
    final recipes = {for (final r in ref.watch(recipesProvider).value ?? const <Recipe>[]) r.id: r};
    final ingredients = {for (final i in ref.watch(ingredientsProvider).value ?? const <Ingredient>[]) i.id: i};
    final nutrition = dayNutrition(entries, today, recipes, ingredients);

    return SectionCard(
      title: 'Essen heute',
      icon: Icons.restaurant_outlined,
      action: TextButton(onPressed: onOpen, child: const Text('Wochenplan')),
      child: entries.isEmpty
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Text('Für heute ist nichts geplant.'))
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final slot in MealSlot.values)
                  for (final entry in entries.where((e) => e.slot == slot))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(
                        children: [
                          SizedBox(width: 78, child: Text(slot.label, style: theme.textTheme.labelMedium)),
                          Expanded(
                            child: Text(describeMeal(entry, recipes), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                if (nutrition.kcal > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text('Pro Person: ${nutrition.describe()}', style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
    );
  }
}
