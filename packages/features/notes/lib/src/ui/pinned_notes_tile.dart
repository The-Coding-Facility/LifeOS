import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../providers.dart';

/// Dashboard-Kachel mit angehefteten Notizen und ihrem Anfang.
class PinnedNotesTile extends ConsumerWidget {
  const PinnedNotesTile({super.key, required this.onOpenNote, this.onOpenAll, this.size = TileSize.wide});

  final ValueChanged<String> onOpenNote;
  final VoidCallback? onOpenAll;
  final TileSize size;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(pinnedNotesProvider).value ?? const [];
    final theme = Theme.of(context);
    return DashboardCard(
      title: 'Angeheftet',
      icon: Icons.push_pin_outlined,
      onTap: onOpenAll,
      child: notes.isEmpty
          ? const TileMessage('Keine Notiz angeheftet.')
          : TileList(children: [
              for (final note in notes)
                InkWell(
                  onTap: () => onOpenNote(note.id),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(note.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis, style: theme.textTheme.titleSmall),
                        if (note.preview.isNotEmpty)
                          Text(
                            note.preview,
                            maxLines: size == TileSize.large ? 3 : 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                ),
            ]),
    );
  }
}
