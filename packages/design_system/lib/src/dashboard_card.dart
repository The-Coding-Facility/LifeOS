import 'package:flutter/material.dart';

/// Größe einer Kachel im Raster der Übersicht: Spalten × Zeilen.
enum TileSize {
  small('Klein', 1, 1),
  wide('Breit', 2, 1),
  large('Groß', 2, 2);

  const TileSize(this.label, this.colSpan, this.rowSpan);

  final String label;
  final int colSpan;
  final int rowSpan;

  /// `null` bei unbekanntem Namen, z. B. aus einer neueren App-Version.
  static TileSize? byName(Object? name) {
    for (final size in values) {
      if (size.name == name) return size;
    }
    return null;
  }
}

/// Rahmen einer Kachel der Übersicht: Kopfzeile mit Symbol und Titel,
/// darunter der Inhalt, der den restlichen Platz füllt. Antippen öffnet
/// den zugehörigen Bereich.
///
/// Der Inhalt bekommt eine feste Höhe. Listen sollen [TileList] nehmen,
/// Kennzahlen [KpiValue], damit nichts über den Rand läuft.
class DashboardCard extends StatelessWidget {
  const DashboardCard({
    super.key,
    required this.title,
    required this.icon,
    required this.child,
    this.onTap,
    this.trailing,
    this.accent,
  });

  final String title;
  final IconData icon;
  final Widget child;
  final VoidCallback? onTap;

  /// Kurzer Text oder Knopf rechts in der Kopfzeile.
  final Widget? trailing;

  /// Farbe des Symbols; sonst die Hauptfarbe.
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final card = Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(icon, size: 18, color: accent ?? theme.colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          flex: 3,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                          ),
                        ),
                        if (trailing case final trailing?) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            flex: 2,
                            child: DefaultTextStyle.merge(
                              style: theme.textTheme.labelMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              child: trailing,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
    // Außerhalb des Rasters (z. B. in einer Liste) eine feste Höhe geben.
    return LayoutBuilder(
      builder: (context, box) => box.hasBoundedHeight ? card : SizedBox(height: 180, child: card),
    );
  }
}

/// Große Kennzahl mit Beschriftung, verkleinert sich bei wenig Platz.
class KpiValue extends StatelessWidget {
  const KpiValue({
    super.key,
    required this.value,
    this.label,
    this.detail,
    this.color,
    this.alignment = Alignment.centerLeft,
  });

  final String value;
  final String? label;
  final String? detail;
  final Color? color;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final start = alignment.x <= 0;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: start ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Text(
            value,
            style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600, color: color),
          ),
          if (label case final label?) Text(label, style: theme.textTheme.bodyMedium),
          if (detail case final detail?) Text(detail, style: muted),
        ],
      ),
    );
  }
}

/// Hinweis in einer Kachel, z. B. „Noch keine Daten“.
class TileMessage extends StatelessWidget {
  const TileMessage(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// Liste in einer Kachel: zeigt, was in die Höhe passt, scrollt nicht.
class TileList extends StatelessWidget {
  const TileList({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: EdgeInsets.zero,
        children: children,
      );
}

/// Eine Zeile in einer [TileList]: Text mit optionalem Anfang und Ende.
class TileRow extends StatelessWidget {
  const TileRow({super.key, required this.text, this.leading, this.trailing, this.onTap});

  final String text;
  final Widget? leading;
  final String? trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (leading case final leading?) ...[leading, const SizedBox(width: 8)],
          Expanded(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis)),
          if (trailing case final trailing?) ...[
            const SizedBox(width: 8),
            Text(
              trailing,
              maxLines: 1,
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
    return onTap == null ? row : InkWell(onTap: onTap, child: row);
  }
}

/// Zeile zum Abhaken in einer Kachel, z. B. ein Habit oder eine Aufgabe.
class CheckRow extends StatelessWidget {
  const CheckRow({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.color,
    this.trailing,
  });

  final String label;
  final bool value;
  final ValueChanged<bool> onChanged;

  /// Farbpunkt vor dem Text, z. B. die Farbe des Habits.
  final Color? color;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 28,
              height: 28,
              child: Checkbox(
                value: value,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (next) => onChanged(next ?? false),
              ),
            ),
            if (color case final color?) ...[
              const SizedBox(width: 4),
              CircleAvatar(radius: 4, backgroundColor: color),
            ],
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: value ? TextStyle(color: muted, decoration: TextDecoration.lineThrough) : null,
              ),
            ),
            if (trailing case final trailing?) ...[
              const SizedBox(width: 8),
              Text(trailing, maxLines: 1, style: theme.textTheme.bodySmall?.copyWith(color: muted)),
            ],
          ],
        ),
      ),
    );
  }
}
