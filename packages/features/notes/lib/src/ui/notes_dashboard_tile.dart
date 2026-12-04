import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../providers.dart';
import 'format.dart';

/// Dashboard-Kachel: zuletzt bearbeitete Notizen.
class NotesDashboardTile extends ConsumerWidget {
  const NotesDashboardTile({
    super.key,
    required this.onOpenAll,
    required this.onOpenNote,
    this.size = TileSize.wide,
  });

  final VoidCallback onOpenAll;
  final ValueChanged<String> onOpenNote;
  final TileSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(notesProvider).value ?? const [];
    final recent = items.where((note) => !note.isEmpty).take(12).toList();
    return DashboardCard(
      title: 'Notizen',
      icon: Icons.sticky_note_2_outlined,
      onTap: onOpenAll,
      child: recent.isEmpty
          ? const TileMessage('Noch keine Notizen.')
          : TileList(children: [
              for (final note in recent)
                TileRow(
                  text: note.displayTitle,
                  trailing: formatShortDate(note.updatedAt),
                  onTap: () => onOpenNote(note.id),
                ),
            ]),
    );
  }
}
