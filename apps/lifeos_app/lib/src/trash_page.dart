import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

import 'app_providers.dart';

/// Einstellungen → Papierkorb: Gelöschtes der letzten 30 Tage.
class TrashPage extends ConsumerWidget {
  const TrashPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final groups = ref.watch(trashProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Papierkorb')),
      body: groups == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  'Alles, was in den letzten 30 Tagen gelöscht wurde. Wiederherstellen gilt auf allen Geräten. '
                  'Was zusammen gelöscht wurde, kommt zusammen zurück.',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 12),
                if (groups.isEmpty)
                  const EmptyState(icon: Icons.delete_outline, message: 'Der Papierkorb ist leer.'),
                for (final group in groups)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.delete_outline),
                      title: Text('${group.main.label}: ${group.main.title}'),
                      subtitle: Text(describeTrashGroup(group)),
                      trailing: TextButton(
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          await ref.read(trashRepositoryProvider).restore(group);
                          messenger.showSnackBar(SnackBar(content: Text('„${group.main.title}“ ist wieder da.')));
                        },
                        child: const Text('Zurückholen'),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

/// „mit „A“ und 2 weiteren · gelöscht am 03.12.2026, 10:15“.
String describeTrashGroup(TrashGroup group) {
  final rest = group.entries.skip(1).toList();
  final parts = <String>[];
  if (rest.isNotEmpty) {
    final named = [for (final entry in rest.take(2)) '„${entry.title}“'];
    final more = rest.length - named.length;
    parts.add('mit ${named.join(', ')}${more > 0 ? ' und $more weiteren' : ''}');
  }
  final local = group.deletedAt.toLocal();
  parts.add('gelöscht am ${formatDate(local)}, ${formatTime(local)}');
  return parts.join(' · ');
}
