import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import 'grid_layout.dart';
import 'layout.dart';

/// Baut den Inhalt einer Kachel in der gewünschten Größe.
typedef DashboardTileBuilder = Widget Function(BuildContext context, String id, TileSize size);

/// Am Handy wird eine Kachel durch langes Drücken gezogen, am PC am Griff.
bool get _touchDevice =>
    defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

/// Die sichtbaren Kacheln im Raster. Im Bearbeiten-Modus lassen sie sich
/// ziehen, ausblenden, vergrößern und über ein Menü verschieben; jede
/// Änderung geht als neue Anordnung an [onChanged].
class DashboardGrid extends StatelessWidget {
  const DashboardGrid({
    super.key,
    required this.layout,
    required this.catalog,
    required this.tileBuilder,
    required this.onChanged,
    this.editing = false,
  });

  /// Aufgelöste Anordnung (siehe [resolveLayout]).
  final List<TileSetting> layout;
  final List<TileInfo> catalog;
  final DashboardTileBuilder tileBuilder;
  final ValueChanged<List<TileSetting>> onChanged;
  final bool editing;

  @override
  Widget build(BuildContext context) {
    final info = {for (final tile in catalog) tile.id: tile};
    final visible = [
      for (final setting in layout)
        if (setting.on && info.containsKey(setting.id)) setting,
    ];
    final sizes = {for (final s in visible) s.id: info[s.id]!.allowedSize(s.size)};
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth.isFinite ? box.maxWidth : 400.0;
        final columns = gridColumnsFor(width);
        final cellWidth = (width - dashboardGap * (columns - 1)) / columns;
        final cellHeight = cellHeightFor(cellWidth);
        final placement = packGrid(
          [for (final s in visible) GridItem(s.id, sizes[s.id]!.colSpan, sizes[s.id]!.rowSpan)],
          columns,
        );
        double extent(int span, double cell) => span * cell + math.max(0, span - 1) * dashboardGap;
        return SizedBox(
          height: extent(placement.rows, cellHeight),
          child: Stack(
            children: [
              for (final slot in placement.slots)
                AnimatedPositioned(
                  key: ValueKey(slot.id),
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  left: slot.col * (cellWidth + dashboardGap),
                  top: slot.row * (cellHeight + dashboardGap),
                  width: extent(slot.colSpan, cellWidth),
                  height: extent(slot.rowSpan, cellHeight),
                  child: editing
                      ? _EditableTile(
                          info: info[slot.id]!,
                          size: sizes[slot.id]!,
                          tileSize: Size(extent(slot.colSpan, cellWidth), extent(slot.rowSpan, cellHeight)),
                          layout: layout,
                          tileBuilder: tileBuilder,
                          onChanged: onChanged,
                        )
                      : tileBuilder(context, slot.id, sizes[slot.id]!),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Eine Kachel im Bearbeiten-Modus mit Griff, × und Größen-Knopf.
class _EditableTile extends StatelessWidget {
  const _EditableTile({
    required this.info,
    required this.size,
    required this.tileSize,
    required this.layout,
    required this.tileBuilder,
    required this.onChanged,
  });

  final TileInfo info;
  final TileSize size;
  final Size tileSize;
  final List<TileSetting> layout;
  final DashboardTileBuilder tileBuilder;
  final ValueChanged<List<TileSetting>> onChanged;

  List<TileSetting> _with(TileSetting Function(TileSetting tile) change) => [
        for (final tile in layout) tile.id == info.id ? change(tile) : tile,
      ];

  void _hide() => onChanged(_with((tile) => tile.copyWith(on: false)));

  void _setSize(TileSize next) => onChanged(_with((tile) => tile.copyWith(size: next)));

  void _nextSize() => _setSize(info.sizes[(info.sizes.indexOf(size) + 1) % info.sizes.length]);

  void _move({required bool forward}) {
    final other = neighbourOf(layout, info.id, forward: forward);
    if (other != null) onChanged(moveTile(layout, info.id, other));
  }

  Future<void> _openMenu(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheet) {
          void run(VoidCallback action) {
            Navigator.of(sheet).pop();
            action();
          }

          final canBack = neighbourOf(layout, info.id, forward: false) != null;
          final canForward = neighbourOf(layout, info.id, forward: true) != null;
          return SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(leading: Icon(info.icon), title: Text(info.title)),
                if (info.sizes.length > 1)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: SegmentedButton<TileSize>(
                      segments: [
                        for (final option in info.sizes) ButtonSegment(value: option, label: Text(option.label)),
                      ],
                      selected: {size},
                      onSelectionChanged: (selection) => run(() => _setSize(selection.single)),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.arrow_back),
                  title: const Text('Nach vorne'),
                  enabled: canBack,
                  onTap: () => run(() => _move(forward: false)),
                ),
                ListTile(
                  leading: const Icon(Icons.arrow_forward),
                  title: const Text('Nach hinten'),
                  enabled: canForward,
                  onTap: () => run(() => _move(forward: true)),
                ),
                ListTile(
                  leading: const Icon(Icons.visibility_off_outlined),
                  title: const Text('Ausblenden'),
                  onTap: () => run(_hide),
                ),
              ],
            ),
          );
        },
      );

  Widget _placeholder(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: tileSize.width,
      height: tileSize.height,
      child: Card(
        elevation: 8,
        child: Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(info.icon, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Flexible(child: Text(info.title, maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Stack(
      children: [
        Positioned.fill(child: IgnorePointer(child: tileBuilder(context, info.id, size))),
        Positioned.fill(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openMenu(context),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: scheme.primary, width: 2),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 4,
          top: 4,
          child: _touchDevice
              ? _RoundButton(icon: Icons.drag_indicator, tooltip: 'Lange drücken und ziehen')
              : Draggable<String>(
                  data: info.id,
                  feedback: _placeholder(context),
                  child: _RoundButton(icon: Icons.drag_indicator, tooltip: 'Zum Verschieben ziehen'),
                ),
        ),
        Positioned(
          right: 4,
          top: 4,
          child: _RoundButton(icon: Icons.close, tooltip: 'Ausblenden', onPressed: _hide),
        ),
        if (info.sizes.length > 1)
          Positioned(
            right: 4,
            bottom: 4,
            child: _RoundButton(
              icon: Icons.open_in_full,
              tooltip: 'Größe: ${size.label}',
              onPressed: _nextSize,
            ),
          ),
      ],
    );

    final draggable = _touchDevice
        ? LongPressDraggable<String>(
            data: info.id,
            delay: const Duration(milliseconds: 250),
            feedback: _placeholder(context),
            childWhenDragging: Opacity(opacity: 0.3, child: content),
            child: content,
          )
        : content;

    return DragTarget<String>(
      onWillAcceptWithDetails: (details) => details.data != info.id,
      onAcceptWithDetails: (details) {
        final next = moveTile(layout, details.data, info.id);
        if (!identical(next, layout)) onChanged(next);
      },
      builder: (context, candidates, rejected) => AnimatedScale(
        scale: candidates.isEmpty ? 1 : 0.96,
        duration: const Duration(milliseconds: 120),
        child: draggable,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  const _RoundButton({required this.icon, required this.tooltip, this.onPressed});

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: scheme.primaryContainer,
        shape: const CircleBorder(),
        elevation: 1,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(6),
            child: Icon(icon, size: 18, color: scheme.onPrimaryContainer),
          ),
        ),
      ),
    );
  }
}

/// Liste der ausgeblendeten Kacheln; die gewählte kommt ans Ende.
Future<void> showAddTileSheet(
  BuildContext context, {
  required List<TileSetting> layout,
  required List<TileInfo> catalog,
  required ValueChanged<List<TileSetting>> onChanged,
}) {
  final info = {for (final tile in catalog) tile.id: tile};
  final hidden = [
    for (final setting in layout)
      if (!setting.on && info.containsKey(setting.id)) info[setting.id]!,
  ];
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(sheet).height * 0.7),
        child: hidden.isEmpty
            ? const Padding(
                padding: EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: Text('Alle Kacheln sind schon auf der Übersicht.'),
              )
            : ListView(
                shrinkWrap: true,
                children: [
                  const Padding(
                    padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Text('Kachel hinzufügen'),
                  ),
                  for (final tile in hidden)
                    ListTile(
                      leading: Icon(tile.icon),
                      title: Text(tile.title),
                      onTap: () {
                        Navigator.of(sheet).pop();
                        final setting = layout.firstWhere((s) => s.id == tile.id);
                        onChanged([
                          for (final s in layout)
                            if (s.id != tile.id) s,
                          setting.copyWith(on: true),
                        ]);
                      },
                    ),
                ],
              ),
      ),
    ),
  );
}
