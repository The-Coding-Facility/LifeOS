import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

import '../app_providers.dart';
import 'devices_page.dart' show formatDateTime;

/// Spalten, die als Ja/Nein gespeichert sind (0/1).
const _flagColumns = {
  'done',
  'pinned',
  'enabled',
  'archived',
  'checked',
  'all_day',
  'vibrate',
  'calendar_done',
  'kcal_goal_met',
  'water_goal_met',
};

/// Ein Wert lesbar: Ja/Nein, Datum und Uhrzeit, gekürzter Text.
String describeConflictValue(String column, Object? value) {
  if (value == null || (value is String && value.trim().isEmpty)) return 'leer';
  if (_flagColumns.contains(column) && (value == 0 || value == 1 || value is bool)) {
    return value == 1 || value == true ? 'ja' : 'nein';
  }
  if (value is int && value > 100000000000 && (column.endsWith('_at') || column.contains('start') || column.contains('end'))) {
    return formatDateTime(DateTime.fromMillisecondsSinceEpoch(value, isUtc: true));
  }
  if (column.endsWith('_cents') && value is int) {
    return '${(value / 100).toStringAsFixed(2).replaceAll('.', ',')} €';
  }
  final text = '$value'.trim();
  return text.length > 140 ? '${text.substring(0, 140)} …' : text;
}

String describeConflictValues(Map<String, Object?> values) =>
    values.isEmpty ? 'leer' : [for (final MapEntry(:key, :value) in values.entries) describeConflictValue(key, value)].join(' · ');

final openConflictsProvider = StreamProvider<List<ConflictItem>>(
  (ref) => ref.watch(conflictRepositoryProvider).watchOpen(),
);

/// Gleichzeitige Änderungen auf zwei Geräten: angezeigte und andere Version
/// vergleichen und entscheiden. Die Entscheidung gilt auf allen Geräten.
class ConflictsPage extends ConsumerWidget {
  const ConflictsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conflicts = ref.watch(openConflictsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Konflikte')),
      body: conflicts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Fehler: $error')),
        data: (items) => items.isEmpty
            ? const EmptyState(icon: Icons.done_all, message: 'Keine offenen Konflikte.')
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Dasselbe wurde auf zwei Geräten gleichzeitig geändert. Angezeigt wird die spätere Änderung. '
                    'Du kannst stattdessen die andere übernehmen.',
                  ),
                  const SizedBox(height: 12),
                  for (final item in items) _ConflictCard(item: item),
                ],
              ),
      ),
    );
  }
}

class _ConflictCard extends ConsumerStatefulWidget {
  const _ConflictCard({required this.item});

  final ConflictItem item;

  @override
  ConsumerState<_ConflictCard> createState() => _ConflictCardState();
}

class _ConflictCardState extends ConsumerState<_ConflictCard> {
  var _busy = false;

  Future<void> _decide(Future<void> Function(ConflictItem) action) async {
    setState(() => _busy = true);
    try {
      await action(widget.item);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final repository = ref.read(conflictRepositoryProvider);
    Widget version(String label, String text, {bool highlight = false}) => Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(label, style: theme.textTheme.labelMedium)),
              Expanded(
                child: Text(
                  text,
                  style: highlight ? theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600) : null,
                ),
              ),
            ],
          ),
        );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${item.entityLabel} „${item.title}“ – ${item.groupLabel}', style: theme.textTheme.titleSmall),
            Text('Erkannt ${formatDateTime(item.detectedAt)}', style: theme.textTheme.bodySmall),
            version(item.currentLabel, describeConflictValues(item.current), highlight: true),
            version(item.otherLabel, describeConflictValues(item.other)),
            if (!item.recordExists)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Der Eintrag wurde inzwischen gelöscht.', style: theme.textTheme.bodySmall),
              ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonal(
                  onPressed: _busy || !item.recordExists ? null : () => _decide(repository.takeOther),
                  child: Text(item.otherLabel == 'Andere Version' ? 'Andere übernehmen' : '${item.otherLabel} übernehmen'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _decide(repository.keepCurrent),
                  child: Text(
                    !item.recordExists
                        ? 'Erledigt'
                        : (item.currentLabel == 'Angezeigt' ? 'Angezeigte behalten' : '${item.currentLabel} behalten'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
