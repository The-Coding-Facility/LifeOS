import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart';
import '../nutrition.dart';
import '../providers.dart';
import '../shopping_input.dart';

/// Name und Menge eines Eintrags der Einkaufsliste ändern.
Future<void> editShoppingItem(BuildContext context, WidgetRef ref, ShoppingItem item) async {
  final result = await showDialog<ShoppingInput>(
    context: context,
    builder: (context) => _ShoppingItemDialog(item: item),
  );
  if (result == null) return;
  await ref.read(shoppingRepositoryProvider).edit(item.id, name: result.name, amount: result.amount, unit: result.unit);
}

class _ShoppingItemDialog extends StatefulWidget {
  const _ShoppingItemDialog({required this.item});

  final ShoppingItem item;

  @override
  State<_ShoppingItemDialog> createState() => _ShoppingItemDialogState();
}

class _ShoppingItemDialogState extends State<_ShoppingItemDialog> {
  late final TextEditingController _name = TextEditingController(text: widget.item.name);
  late final TextEditingController _amount;
  late ShoppingUnit _unit;
  String? _error;

  @override
  void initState() {
    super.initState();
    final (value, unit) = ShoppingUnit.display(widget.item.amount, widget.item.unit);
    _amount = TextEditingController(text: value == null ? '' : formatAmount(value));
    _unit = value == null ? ShoppingUnit.piece : unit;
  }

  @override
  void dispose() {
    _name.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Bitte einen Namen eingeben.');
      return;
    }
    final text = _amount.text.trim();
    final value = text.isEmpty ? null : parseAmount(text);
    if (text.isNotEmpty && (value == null || value <= 0)) {
      setState(() => _error = 'Menge als Zahl eingeben, z. B. 500 oder 1,5.');
      return;
    }
    Navigator.of(context).pop(
      ShoppingInput(
        name,
        amount: value == null ? null : value * _unit.factor,
        unit: value == null ? null : _unit.base,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Artikel bearbeiten'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(labelText: 'Menge', hintText: 'leer = ohne Menge'),
              onSubmitted: (_) => _save(),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final unit in ShoppingUnit.values.where((u) => u != ShoppingUnit.none))
                  ChoiceChip(
                    label: Text(unit.label),
                    selected: _unit == unit,
                    onSelected: (_) => setState(() => _unit = unit),
                  ),
                ChoiceChip(
                  label: const Text('ohne Einheit'),
                  selected: _unit == ShoppingUnit.none,
                  onSelected: (_) => setState(() => _unit = ShoppingUnit.none),
                ),
              ],
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 8),
              Text(error, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen')),
        FilledButton(onPressed: _save, child: const Text('Speichern')),
      ],
    );
  }
}
