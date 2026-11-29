import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../meal_plan.dart';
import '../model.dart';
import '../nutrition.dart';
import '../providers.dart';

const _weekdayShort = ['Mo', 'Di', 'Mi', 'Do', 'Fr', 'Sa', 'So'];

/// `Mo 30.11.`
String formatPlanDay(DateTime day) =>
    '${_weekdayShort[day.weekday - 1]} ${day.day.toString().padLeft(2, '0')}.${day.month.toString().padLeft(2, '0')}.';

/// Text eines Plan-Eintrags: Rezept mit Portionen oder der freie Text.
String describeMeal(MealPlanEntry entry, Map<String, Recipe> recipes) {
  if (entry.recipeId == null) return entry.note;
  final recipe = recipes[entry.recipeId];
  final title = recipe?.title ?? 'Gelöschtes Rezept';
  final servings = formatAmount(entry.servings, maxDecimals: 1);
  return '$title · $servings ${entry.servings == 1 ? 'Portion' : 'Portionen'}';
}

/// Reiter „Wochenplan“: Woche Mo–So mit vier Mahlzeiten je Tag.
class MealPlanTab extends ConsumerStatefulWidget {
  const MealPlanTab({super.key, this.clock});

  final DateTime Function()? clock;

  @override
  ConsumerState<MealPlanTab> createState() => _MealPlanTabState();
}

class _MealPlanTabState extends ConsumerState<MealPlanTab> {
  late DateTime _start = weekStart((widget.clock ?? DateTime.now)());

  void _shift(int weeks) => setState(() => _start = DateTime(_start.year, _start.month, _start.day + 7 * weeks));

  Future<void> _toShoppingList(
    List<MealPlanEntry> entries,
    Map<String, Recipe> recipes,
    Map<String, Ingredient> ingredients,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    final amounts = shoppingAmounts(entries, recipes, ingredients);
    if (amounts.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('In dieser Woche sind keine Rezepte geplant.')));
      return;
    }
    final count = await ref.read(shoppingRepositoryProvider).addAmounts(amounts);
    messenger.showSnackBar(SnackBar(content: Text('$count Zutaten auf der Einkaufsliste.')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dateOnly((widget.clock ?? DateTime.now)());
    final entries = ref.watch(mealPlanWeekProvider(isoDate(_start))).value ?? const <MealPlanEntry>[];
    final recipes = {for (final r in ref.watch(recipesProvider).value ?? const <Recipe>[]) r.id: r};
    final ingredients = {for (final i in ref.watch(ingredientsProvider).value ?? const <Ingredient>[]) i.id: i};
    final days = weekDays(_start);
    final end = days.last;

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
      children: [
        Row(
          children: [
            IconButton(tooltip: 'Vorige Woche', icon: const Icon(Icons.chevron_left), onPressed: () => _shift(-1)),
            Expanded(
              child: Text(
                'KW ${mealPlanWeekNumber(_start)} · ${formatPlanDay(_start).substring(3)}–${formatPlanDay(end).substring(3)}',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium,
              ),
            ),
            IconButton(tooltip: 'Nächste Woche', icon: const Icon(Icons.chevron_right), onPressed: () => _shift(1)),
          ],
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (weekStart(today) != _start)
              TextButton(onPressed: () => setState(() => _start = weekStart(today)), child: const Text('Diese Woche')),
            FilledButton.tonalIcon(
              onPressed: () => _toShoppingList(entries, recipes, ingredients),
              icon: const Icon(Icons.add_shopping_cart),
              label: const Text('Zutaten der Woche auf die Einkaufsliste'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        for (final day in days)
          _DayCard(
            day: day,
            isToday: day == today,
            entries: [for (final e in entries) if (e.date == day) e],
            recipes: recipes,
            nutrition: dayNutrition(entries, day, recipes, ingredients),
          ),
      ],
    );
  }
}

class _DayCard extends ConsumerWidget {
  const _DayCard({
    required this.day,
    required this.isToday,
    required this.entries,
    required this.recipes,
    required this.nutrition,
  });

  final DateTime day;
  final bool isToday;
  final List<MealPlanEntry> entries;
  final Map<String, Recipe> recipes;
  final Nutrition nutrition;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Card(
      shape: isToday
          ? RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.primary, width: 1.5),
            )
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(formatPlanDay(day), style: theme.textTheme.titleSmall),
                if (isToday) ...[
                  const SizedBox(width: 8),
                  Text('heute', style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.primary)),
                ],
                const Spacer(),
                if (nutrition.kcal > 0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text('${nutrition.describe()} p. P.', style: theme.textTheme.bodySmall),
                  ),
              ],
            ),
            for (final slot in MealSlot.values)
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(width: 78, child: Text(slot.label, style: theme.textTheme.labelMedium)),
                  Expanded(
                    child: Wrap(
                      spacing: 6,
                      children: [
                        for (final entry in entries.where((e) => e.slot == slot))
                          ActionChip(
                            label: Text(describeMeal(entry, recipes), overflow: TextOverflow.ellipsis),
                            onPressed: () => showMealDialog(context, ref, day: day, slot: slot, entry: entry),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: '${slot.label} planen',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.add_circle_outline),
                    onPressed: () => showMealDialog(context, ref, day: day, slot: slot),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Dialog zum Planen oder Ändern einer Mahlzeit.
Future<void> showMealDialog(
  BuildContext context,
  WidgetRef ref, {
  required DateTime day,
  required MealSlot slot,
  MealPlanEntry? entry,
}) async {
  final recipes = ref.read(recipesProvider).value ?? const <Recipe>[];
  final result = await showDialog<_MealResult>(
    context: context,
    builder: (_) => _MealDialog(day: day, slot: slot, entry: entry, recipes: recipes),
  );
  if (result == null) return;
  final repository = ref.read(mealPlanRepositoryProvider);
  if (result.delete) {
    if (entry != null) await repository.delete(entry.id);
    return;
  }
  if (entry == null) {
    await repository.add(date: day, slot: slot, recipeId: result.recipeId, note: result.note, servings: result.servings);
  } else {
    await repository.update(entry, recipeId: result.recipeId, note: result.note, servings: result.servings);
  }
}

class _MealResult {
  const _MealResult({this.recipeId, this.note = '', this.servings = 1, this.delete = false});

  final String? recipeId;
  final String note;
  final double servings;
  final bool delete;
}

class _MealDialog extends StatefulWidget {
  const _MealDialog({required this.day, required this.slot, required this.entry, required this.recipes});

  final DateTime day;
  final MealSlot slot;
  final MealPlanEntry? entry;
  final List<Recipe> recipes;

  @override
  State<_MealDialog> createState() => _MealDialogState();
}

class _MealDialogState extends State<_MealDialog> {
  late bool _useRecipe = widget.entry == null ? widget.recipes.isNotEmpty : widget.entry!.recipeId != null;
  late String? _recipeId = widget.entry?.recipeId ??
      (widget.recipes.isEmpty ? null : widget.recipes.first.id);
  late final _servings = TextEditingController(
    text: formatAmount(widget.entry?.servings ?? _defaultServings(), maxDecimals: 1),
  );
  late final _note = TextEditingController(text: widget.entry?.note ?? '');
  String? _error;

  double _defaultServings() {
    final recipe = widget.recipes.where((r) => r.id == _recipeId).firstOrNull;
    return (recipe?.servings ?? 1).toDouble();
  }

  @override
  void dispose() {
    _servings.dispose();
    _note.dispose();
    super.dispose();
  }

  void _save() {
    if (_useRecipe) {
      final servings = parseAmount(_servings.text);
      if (_recipeId == null || servings == null || servings <= 0) {
        setState(() => _error = 'Bitte ein Rezept und die Portionen angeben.');
        return;
      }
      Navigator.of(context).pop(_MealResult(recipeId: _recipeId, servings: servings));
    } else {
      if (_note.text.trim().isEmpty) {
        setState(() => _error = 'Bitte einen Text eingeben, z. B. „Essen gehen“.');
        return;
      }
      Navigator.of(context).pop(_MealResult(note: _note.text.trim()));
    }
  }

  @override
  Widget build(BuildContext context) {
    final knownRecipe = widget.recipes.any((r) => r.id == _recipeId);
    return AlertDialog(
      title: Text('${widget.slot.label} · ${formatPlanDay(widget.day)}'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: true, label: Text('Rezept')),
                ButtonSegment(value: false, label: Text('Freier Text')),
              ],
              selected: {_useRecipe},
              onSelectionChanged: (s) => setState(() => _useRecipe = s.first),
            ),
            const SizedBox(height: 12),
            if (_useRecipe) ...[
              if (widget.recipes.isEmpty)
                const Text('Noch keine Rezepte. Lege zuerst eins im Reiter „Rezepte“ an.')
              else
                DropdownButtonFormField<String>(
                  initialValue: knownRecipe ? _recipeId : null,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Rezept'),
                  items: [
                    for (final recipe in widget.recipes) DropdownMenuItem(value: recipe.id, child: Text(recipe.title)),
                  ],
                  onChanged: (id) => setState(() {
                    _recipeId = id;
                    if (widget.entry == null) _servings.text = formatAmount(_defaultServings(), maxDecimals: 1);
                  }),
                ),
              TextField(
                controller: _servings,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Portionen', helperText: 'Für so viele wird eingekauft.'),
              ),
            ] else
              TextField(
                controller: _note,
                autofocus: true,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Text', hintText: 'z. B. Essen gehen, Reste'),
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        if (widget.entry != null)
          TextButton(onPressed: () => Navigator.of(context).pop(const _MealResult(delete: true)), child: const Text('Entfernen')),
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen')),
        FilledButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}
