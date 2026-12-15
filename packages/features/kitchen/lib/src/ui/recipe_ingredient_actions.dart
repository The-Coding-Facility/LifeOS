import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart';
import '../nutrition.dart';
import '../providers.dart';
import 'ingredient_dialog.dart';

/// Sucht eine Zutat aus oder legt eine neue an. Gibt ihre ID zurück.
Future<String?> pickIngredient(BuildContext context, WidgetRef ref, {String title = 'Zutat wählen'}) async {
  final choice = await showDialog<({String? id, String? newName})>(
    context: context,
    builder: (context) => _IngredientPicker(title: title),
  );
  if (choice == null) return null;
  if (choice.id case final id?) return id;
  if (!context.mounted) return null;
  return showIngredientDialog(context, ref, initialName: choice.newName ?? '');
}

class _IngredientPicker extends ConsumerStatefulWidget {
  const _IngredientPicker({required this.title});

  final String title;

  @override
  ConsumerState<_IngredientPicker> createState() => _IngredientPickerState();
}

class _IngredientPickerState extends ConsumerState<_IngredientPicker> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(ingredientsProvider).value ?? const <Ingredient>[];
    final query = _query.text.trim().toLowerCase();
    final matches = [
      for (final ingredient in all)
        if (query.isEmpty || ingredient.name.toLowerCase().contains(query)) ingredient,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final exact = all.any((ingredient) => ingredient.name.toLowerCase() == query);
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 360,
        height: 360,
        child: Column(
          children: [
            TextField(
              controller: _query,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Suchen oder neu anlegen', prefixIcon: Icon(Icons.search)),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView(
                children: [
                  if (query.isNotEmpty && !exact)
                    ListTile(
                      leading: const Icon(Icons.add),
                      title: Text('„${_query.text.trim()}“ neu anlegen'),
                      onTap: () => Navigator.of(context).pop((id: null, newName: _query.text.trim())),
                    ),
                  for (final ingredient in matches.take(50))
                    ListTile(
                      title: Text(ingredient.name),
                      subtitle: Text(ingredient.unit.label),
                      onTap: () => Navigator.of(context).pop((id: ingredient.id, newName: null)),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen'))],
    );
  }
}

enum _AmountAction { save, remove, editIngredient }

/// Menge einer Zutat direkt in der Rezeptansicht ändern, die Zutat selbst
/// bearbeiten oder aus dem Rezept entfernen.
Future<void> editRecipeIngredient(
  BuildContext context,
  WidgetRef ref, {
  required Recipe recipe,
  required RecipeIngredient item,
  required Ingredient? ingredient,
}) async {
  final controller = TextEditingController(text: formatAmount(item.amount));
  String? error;
  final result = await showDialog<_AmountAction>(
    context: context,
    builder: (dialogContext) => StatefulBuilder(
      builder: (dialogContext, setState) {
        void save() {
          final amount = parseAmount(controller.text);
          if (amount == null || amount <= 0) {
            setState(() => error = 'Menge als Zahl eingeben, z. B. 250 oder 1,5.');
            return;
          }
          Navigator.of(dialogContext).pop(_AmountAction.save);
        }

        final theme = Theme.of(dialogContext);
        return AlertDialog(
          title: Text(ingredient?.name ?? 'Gelöschte Zutat'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(labelText: 'Menge', suffixText: ingredient?.unit.label),
                onSubmitted: (_) => save(),
              ),
              if (error case final message?) ...[
                const SizedBox(height: 8),
                Text(message, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 8,
                  children: [
                    if (ingredient != null)
                      OutlinedButton.icon(
                        onPressed: () => Navigator.of(dialogContext).pop(_AmountAction.editIngredient),
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Zutat bearbeiten'),
                      ),
                    TextButton.icon(
                      onPressed: () => Navigator.of(dialogContext).pop(_AmountAction.remove),
                      icon: Icon(Icons.remove_circle_outline, size: 18, color: theme.colorScheme.error),
                      label: Text('Aus dem Rezept', style: TextStyle(color: theme.colorScheme.error)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Abbrechen')),
            FilledButton(onPressed: save, child: const Text('Speichern')),
          ],
        );
      },
    ),
  );
  // Nicht sofort freigeben: der Dialog blendet noch aus und liest das Feld.
  final amount = parseAmount(controller.text);
  if (result == null) return;
  final repository = ref.read(recipeRepositoryProvider);
  final draft = RecipeDraft.fromRecipe(recipe);
  switch (result) {
    case _AmountAction.save:
      if (amount == null || amount == item.amount) return;
      await repository.update(
        recipe.id,
        draft.copyWith(ingredients: [
          for (final other in recipe.ingredients)
            other.ingredientId == item.ingredientId ? RecipeIngredient(ingredientId: other.ingredientId, amount: amount) : other,
        ]),
      );
    case _AmountAction.remove:
      await repository.update(
        recipe.id,
        draft.copyWith(ingredients: [
          for (final other in recipe.ingredients)
            if (other.ingredientId != item.ingredientId) other,
        ]),
      );
    case _AmountAction.editIngredient:
      if (ingredient != null && context.mounted) await showIngredientDialog(context, ref, ingredient: ingredient);
  }
}
