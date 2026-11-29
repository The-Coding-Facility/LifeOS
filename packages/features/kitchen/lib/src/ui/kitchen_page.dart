import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'ingredient_dialog.dart';
import 'ingredients_tab.dart';
import 'meal_plan_tab.dart';
import 'recipe_editor_page.dart';
import 'recipes_tab.dart';
import 'shopping_tab.dart';

/// Küche mit den Reitern Rezepte, Wochenplan, Einkaufsliste und Zutaten.
class KitchenPage extends ConsumerStatefulWidget {
  const KitchenPage({super.key, this.initialTab = recipesTab});

  static const recipesTab = 0;
  static const mealPlanTab = 1;
  static const shoppingTab = 2;
  static const ingredientsTab = 3;

  /// Einer der Reiter oben.
  final int initialTab;

  @override
  ConsumerState<KitchenPage> createState() => _KitchenPageState();
}

class _KitchenPageState extends ConsumerState<KitchenPage> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab)
    ..addListener(() {
      if (mounted) setState(() {});
    });

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fab = switch (_tabs.index) {
      KitchenPage.recipesTab => FloatingActionButton.extended(
          onPressed: () => openRecipeEditor(context),
          icon: const Icon(Icons.add),
          label: const Text('Neues Rezept'),
        ),
      KitchenPage.ingredientsTab => FloatingActionButton.extended(
          onPressed: () => showIngredientDialog(context, ref),
          icon: const Icon(Icons.add),
          label: const Text('Neue Zutat'),
        ),
      _ => null,
    };
    return Scaffold(
      appBar: AppBar(
        title: const Text('Küche'),
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: const [Tab(text: 'Rezepte'), Tab(text: 'Wochenplan'), Tab(text: 'Einkaufsliste'), Tab(text: 'Zutaten')],
        ),
      ),
      floatingActionButton: fab,
      body: TabBarView(
        controller: _tabs,
        children: const [RecipesTab(), MealPlanTab(), ShoppingTab(), IngredientsTab()],
      ),
    );
  }
}
