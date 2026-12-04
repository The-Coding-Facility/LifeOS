import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../model.dart';
import '../nutrition.dart';
import '../providers.dart';

/// Dashboard-Kachel: offene Einträge der Einkaufsliste. Klein: nur die Zahl.
class ShoppingListTile extends ConsumerWidget {
  const ShoppingListTile({super.key, required this.onOpen, this.size = TileSize.small});

  final VoidCallback onOpen;
  final TileSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final open = [for (final item in ref.watch(shoppingItemsProvider).value ?? const <ShoppingItem>[]) if (!item.checked) item];
    final count = open.length == 1 ? '1 Artikel' : '${open.length} Artikel';
    return DashboardCard(
      title: 'Einkaufsliste',
      icon: Icons.shopping_cart_outlined,
      onTap: onOpen,
      trailing: size == TileSize.small || open.isEmpty ? null : Text(count),
      child: open.isEmpty
          ? const TileMessage('Nichts zu kaufen.')
          : size == TileSize.small
              ? KpiValue(value: '${open.length}', label: open.length == 1 ? 'Artikel offen' : 'Artikel offen', detail: open.first.name)
              : TileList(children: [
                  for (final item in open)
                    TileRow(
                      leading: const Icon(Icons.circle_outlined, size: 14),
                      text: item.name,
                      trailing: item.amount == null ? null : formatQuantity(item.amount, item.unit),
                    ),
                ]),
    );
  }
}
