import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../model.dart';
import '../providers.dart';

/// Foto eines Rezepts oder ein Platzhalter.
class RecipeImage extends ConsumerWidget {
  const RecipeImage({super.key, required this.hash, this.size, this.height});

  final String hash;

  /// Quadratisch für Vorschaubilder.
  final double? size;

  /// Höhe für das große Bild (volle Breite).
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bytes = ref.watch(recipeImageProvider(hash)).value;
    final scheme = Theme.of(context).colorScheme;
    final width = size;
    final boxHeight = size ?? height;
    return ClipRRect(
      borderRadius: BorderRadius.circular(size == null ? 12 : 8),
      child: SizedBox(
        width: width ?? double.infinity,
        height: boxHeight,
        child: bytes == null
            ? ColoredBox(
                color: scheme.surfaceContainerHighest,
                child: Icon(Icons.image_outlined, color: scheme.onSurfaceVariant),
              )
            : Image.memory(bytes, fit: BoxFit.cover, gaplessPlayback: true),
      ),
    );
  }
}

/// Foto ändern oder entfernen, mit Kamera nur wenn verfügbar.
Future<void> editRecipeImage(BuildContext context, WidgetRef ref, Recipe recipe) async {
  final picker = ref.read(recipeImagePickerProvider);
  if (picker == null) return;
  final camera = ref.read(recipeCameraAvailableProvider);
  final messenger = ScaffoldMessenger.of(context);
  final repository = ref.read(recipeRepositoryProvider);
  final choice = await showModalBottomSheet<String>(
    context: context,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (camera)
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('Foto aufnehmen'),
              onTap: () => Navigator.of(context).pop('camera'),
            ),
          ListTile(
            leading: const Icon(Icons.photo_library_outlined),
            title: Text(camera ? 'Aus der Galerie' : 'Bild auswählen'),
            onTap: () => Navigator.of(context).pop('gallery'),
          ),
          if (recipe.imageHash != null)
            ListTile(
              leading: const Icon(Icons.delete_outline),
              title: const Text('Foto entfernen'),
              onTap: () => Navigator.of(context).pop('remove'),
            ),
        ],
      ),
    ),
  );
  if (choice == null) return;
  try {
    if (choice == 'remove') {
      await repository.removeImage(recipe.id);
      return;
    }
    final bytes = await picker(camera: choice == 'camera');
    if (bytes == null) return;
    await repository.setImage(recipe.id, bytes);
  } on Object catch (error) {
    messenger.showSnackBar(SnackBar(content: Text('Das Foto ließ sich nicht speichern: $error')));
  }
}
