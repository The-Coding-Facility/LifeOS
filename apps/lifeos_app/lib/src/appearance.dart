import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

/// Hell, Dunkel oder wie das System; gilt je Gerät.
enum ThemeChoice {
  system('System', ThemeMode.system),
  light('Hell', ThemeMode.light),
  dark('Dunkel', ThemeMode.dark);

  const ThemeChoice(this.label, this.mode);

  final String label;
  final ThemeMode mode;

  /// Unbekannte oder fehlende Werte gelten als [system].
  static ThemeChoice parse(String? value) {
    for (final choice in values) {
      if (choice.name == value) return choice;
    }
    return system;
  }
}

/// Speichert die Wahl in `local_meta` (nicht synchronisiert).
class AppearanceStore {
  AppearanceStore(this._meta, this.initial);

  /// Ohne Datenbank, z. B. in Tests.
  AppearanceStore.memory([this.initial = ThemeChoice.system]) : _meta = null;

  static const key = 'ui.theme';

  final LocalMetaStore? _meta;

  /// Beim Start gelesen, damit schon das erste Bild stimmt.
  final ThemeChoice initial;

  static Future<AppearanceStore> load(LocalMetaStore meta) async {
    try {
      return AppearanceStore(meta, ThemeChoice.parse(await meta.get(key)));
    } on Object catch (error) {
      debugPrint('Erscheinungsbild nicht lesbar: $error');
      return AppearanceStore(meta, ThemeChoice.system);
    }
  }

  Future<void> save(ThemeChoice choice) async {
    await _meta?.set(key, choice.name);
  }
}

/// Wird in `main()` mit dem geladenen Speicher überschrieben.
final appearanceStoreProvider = Provider<AppearanceStore>((ref) => AppearanceStore.memory());

/// Aktuelle Wahl; [ThemeChoiceNotifier.choose] speichert sie.
final themeChoiceProvider = NotifierProvider<ThemeChoiceNotifier, ThemeChoice>(ThemeChoiceNotifier.new);

class ThemeChoiceNotifier extends Notifier<ThemeChoice> {
  @override
  ThemeChoice build() => ref.watch(appearanceStoreProvider).initial;

  Future<void> choose(ThemeChoice choice) async {
    state = choice;
    await ref.read(appearanceStoreProvider).save(choice);
  }

  /// Vom gerade sichtbaren Aussehen ins andere wechseln.
  Future<void> toggle(Brightness current) =>
      choose(current == Brightness.dark ? ThemeChoice.light : ThemeChoice.dark);
}

/// Sonne/Mond-Knopf für die Übersicht.
class ThemeToggleButton extends ConsumerWidget {
  const ThemeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IconButton(
      tooltip: dark ? 'Helles Design' : 'Dunkles Design',
      icon: Icon(dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
      onPressed: () => ref.read(themeChoiceProvider.notifier).toggle(dark ? Brightness.dark : Brightness.light),
    );
  }
}

/// Auswahl in den Einstellungen.
class ThemeChoiceTile extends ConsumerWidget {
  const ThemeChoiceTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final choice = ref.watch(themeChoiceProvider);
    return ListTile(
      leading: const Icon(Icons.contrast),
      title: const Text('Erscheinungsbild'),
      subtitle: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: SegmentedButton<ThemeChoice>(
          segments: [
            for (final option in ThemeChoice.values) ButtonSegment(value: option, label: Text(option.label)),
          ],
          selected: {choice},
          onSelectionChanged: (selection) => ref.read(themeChoiceProvider.notifier).choose(selection.single),
        ),
      ),
    );
  }
}
