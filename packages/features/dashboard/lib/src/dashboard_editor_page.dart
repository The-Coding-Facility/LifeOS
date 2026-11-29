import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'layout.dart';
import 'providers.dart';

/// „Übersicht anpassen“: Kacheln an- und ausschalten und per Ziehen
/// sortieren. Jede Änderung wird sofort gespeichert und synchronisiert.
class DashboardEditorPage extends ConsumerWidget {
  const DashboardEditorPage({super.key, required this.catalog, required this.deviceClass});

  final List<TileInfo> catalog;
  final DeviceClass deviceClass;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(storedLayoutProvider(deviceClass));
    final tiles = resolveLayout(stored.value, catalog, deviceClass);
    final info = {for (final tile in catalog) tile.id: tile};
    final repository = ref.read(dashboardRepositoryProvider);

    Future<void> reset() async {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Übersicht zurücksetzen?'),
          content: Text('Alle Kacheln kommen in die Standard-Reihenfolge (für alle Geräte der Art „${deviceClass.label}“).'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Zurücksetzen')),
          ],
        ),
      );
      if (confirmed == true) await repository.reset(deviceClass);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Übersicht anpassen'),
        actions: [TextButton(onPressed: reset, child: const Text('Zurücksetzen'))],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: Text(
              'Gilt für alle Geräte der Art „${deviceClass.label}“. Zum Sortieren am Griff rechts ziehen.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: ReorderableListView(
              buildDefaultDragHandles: false,
              padding: const EdgeInsets.only(bottom: 24),
              onReorder: (oldIndex, newIndex) {
                final next = [...tiles];
                final moved = next.removeAt(oldIndex);
                next.insert(newIndex > oldIndex ? newIndex - 1 : newIndex, moved);
                repository.save(deviceClass, next);
              },
              children: [
                for (var i = 0; i < tiles.length; i++)
                  ListTile(
                    key: ValueKey(tiles[i].id),
                    leading: Icon(info[tiles[i].id]?.icon ?? Icons.widgets_outlined),
                    title: Text(info[tiles[i].id]?.title ?? tiles[i].id),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Switch(
                          value: tiles[i].on,
                          onChanged: (on) => repository.save(deviceClass, [
                            for (final tile in tiles) tile.id == tiles[i].id ? tile.copyWith(on: on) : tile,
                          ]),
                        ),
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
