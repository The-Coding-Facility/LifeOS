import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Füllt den verfügbaren Platz; ohne Grenzen höchstens [width] × [height].
Widget _fill(Widget child, {double width = 240, double height = 80}) =>
    LimitedBox(maxWidth: width, maxHeight: height, child: SizedBox.expand(child: child));

/// Text in der Mitte eines Rings oder Donuts, verkleinert sich bei wenig Platz.
Widget _centerText(BuildContext context, double side, String? center, String? caption) {
  if (center == null && caption == null) return const SizedBox.shrink();
  final theme = Theme.of(context);
  return Padding(
    padding: EdgeInsets.all(side * 0.2),
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (center != null)
            Text(center, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
          if (caption != null)
            Text(caption, style: theme.textTheme.labelSmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    ),
  );
}

/// Ring für einen Fortschritt von 0 bis 1, z. B. „4 von 7 Aufgaben“.
class RingGauge extends StatelessWidget {
  const RingGauge({
    super.key,
    required this.ratio,
    this.center,
    this.caption,
    this.color,
    this.semanticLabel,
  });

  /// Werte über 1 füllen den Ring ganz.
  final double ratio;
  final String? center;
  final String? caption;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, box) => CustomPaint(
            painter: _RingPainter(
              ratio: ratio.isNaN ? 0 : ratio,
              color: color ?? scheme.primary,
              track: scheme.surfaceContainerHighest,
            ),
            child: Center(child: _centerText(context, box.biggest.shortestSide, center, caption)),
          ),
        ),
      ),
    );
  }
}

double _strokeFor(Size size, double factor, double min, double max) =>
    (size.shortestSide * factor).clamp(min, max).toDouble();

class _RingPainter extends CustomPainter {
  _RingPainter({required this.ratio, required this.color, required this.track});

  final double ratio;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 8) return;
    final stroke = _strokeFor(size, 0.11, 4, 14);
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.shortestSide - stroke) / 2);
    canvas.drawArc(
      rect,
      0,
      math.pi * 2,
      false,
      Paint()
        ..color = track
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke,
    );
    final sweep = math.pi * 2 * ratio.clamp(0.0, 1.0);
    if (sweep <= 0) return;
    canvas.drawArc(
      rect,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = stroke,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.ratio != ratio || old.color != color || old.track != track;
}

/// Ein Stück eines [DonutChart].
class DonutSegment {
  const DonutSegment({required this.value, required this.color, this.label = ''});

  final double value;
  final Color color;
  final String label;
}

/// Anteile als Ring, z. B. Ausgaben nach Kategorie.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.segments, this.center, this.caption});

  final List<DonutSegment> segments;
  final String? center;
  final String? caption;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = segments.fold<double>(0, (sum, s) => sum + math.max(0, s.value));
    return Semantics(
      container: true,
      label: [
        for (final s in segments)
          if (s.value > 0 && s.label.isNotEmpty) '${s.label} ${(s.value * 100 / total).round()} %',
      ].join(', '),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (context, box) => CustomPaint(
            painter: _DonutPainter(segments: segments, track: scheme.surfaceContainerHighest),
            child: Center(child: _centerText(context, box.biggest.shortestSide, center, caption)),
          ),
        ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.segments, required this.track});

  final List<DonutSegment> segments;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.shortestSide < 8) return;
    final stroke = _strokeFor(size, 0.16, 6, 22);
    final rect = Rect.fromCircle(center: size.center(Offset.zero), radius: (size.shortestSide - stroke) / 2);
    Paint paint(Color color) => Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    final visible = [for (final s in segments) if (s.value > 0) s];
    final total = visible.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) {
      canvas.drawArc(rect, 0, math.pi * 2, false, paint(track));
      return;
    }
    final gap = visible.length > 1 ? 0.04 : 0.0;
    var start = -math.pi / 2;
    for (final segment in visible) {
      final sweep = math.pi * 2 * segment.value / total;
      if (sweep - gap > 0) canvas.drawArc(rect, start + gap / 2, sweep - gap, false, paint(segment.color));
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) => old.segments != segments || old.track != track;
}

/// Verlauf ohne Achsen, z. B. Kontostand der letzten 30 Tage.
class Sparkline extends StatelessWidget {
  const Sparkline({super.key, required this.values, this.color});

  final List<double> values;
  final Color? color;

  @override
  Widget build(BuildContext context) => _fill(
        CustomPaint(painter: _SparkPainter(values: values, color: color ?? Theme.of(context).colorScheme.primary)),
        height: 48,
      );
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width < 4 || size.height < 4) return;
    const inset = 3.0;
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final span = high - low == 0 ? 1.0 : high - low;
    double x(int i) => values.length == 1 ? size.width / 2 : inset + (size.width - 2 * inset) * i / (values.length - 1);
    double y(double v) => size.height - inset - (v - low) / span * (size.height - 2 * inset);
    final dot = Paint()..color = color;
    if (values.length == 1) {
      canvas.drawCircle(Offset(x(0), size.height / 2), 3, dot);
      return;
    }
    final line = Path()..moveTo(x(0), y(values.first));
    for (var i = 1; i < values.length; i++) {
      line.lineTo(x(i), y(values[i]));
    }
    final area = Path.from(line)
      ..lineTo(x(values.length - 1), size.height)
      ..lineTo(x(0), size.height)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.28), color.withValues(alpha: 0.02)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeJoin = StrokeJoin.round
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(Offset(x(values.length - 1), y(values.last)), 3, dot);
  }

  @override
  bool shouldRepaint(_SparkPainter old) => old.values != values || old.color != color;
}

/// Schlichte Balken ohne Achse, z. B. erledigte Aufgaben je Tag.
/// [labels] (gleich lang wie [values]) stehen darunter, wenn sie passen.
class MiniBars extends StatelessWidget {
  const MiniBars({
    super.key,
    required this.values,
    this.labels,
    this.color,
    this.highlightLast = true,
  });

  final List<double> values;
  final List<String>? labels;
  final Color? color;

  /// Letzten Balken (meist „heute“) kräftiger zeichnen.
  final bool highlightLast;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = (theme.textTheme.labelSmall ?? const TextStyle(fontSize: 11))
        .copyWith(color: theme.colorScheme.onSurfaceVariant);
    return _fill(
      CustomPaint(
        painter: _MiniBarPainter(
          values: values,
          labels: labels,
          color: color ?? theme.colorScheme.primary,
          track: theme.colorScheme.surfaceContainerHighest,
          labelStyle: style,
          highlightLast: highlightLast,
        ),
      ),
    );
  }
}

class _MiniBarPainter extends CustomPainter {
  _MiniBarPainter({
    required this.values,
    required this.labels,
    required this.color,
    required this.track,
    required this.labelStyle,
    required this.highlightLast,
  });

  final List<double> values;
  final List<String>? labels;
  final Color color;
  final Color track;
  final TextStyle labelStyle;
  final bool highlightLast;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width < 4 || size.height < 8) return;
    final slot = size.width / values.length;
    final painters = [
      if (labels case final labels? when labels.length == values.length)
        for (final label in labels)
          TextPainter(text: TextSpan(text: label, style: labelStyle), textDirection: TextDirection.ltr)..layout(),
    ];
    final showLabels = painters.isNotEmpty &&
        painters.every((p) => p.width <= slot + 2) &&
        size.height > (painters.first.height + 12);
    final labelHeight = showLabels ? painters.first.height + 2 : 0.0;
    final plotHeight = size.height - labelHeight;
    final high = values.fold<double>(0, math.max);
    final barWidth = math.max(2.0, math.min(slot * 0.62, 28.0));
    for (var i = 0; i < values.length; i++) {
      final left = slot * i + (slot - barWidth) / 2;
      final full = Rect.fromLTWH(left, 0, barWidth, plotHeight);
      canvas.drawRRect(RRect.fromRectAndRadius(full, Radius.circular(barWidth / 3)), Paint()..color = track.withValues(alpha: 0.6));
      final value = math.max(0.0, values[i]);
      if (high > 0 && value > 0) {
        final height = math.max(3.0, plotHeight * value / high);
        final bar = Rect.fromLTWH(left, plotHeight - height, barWidth, height);
        final strong = !highlightLast || i == values.length - 1;
        canvas.drawRRect(
          RRect.fromRectAndRadius(bar, Radius.circular(barWidth / 3)),
          Paint()..color = strong ? color : color.withValues(alpha: 0.55),
        );
      }
      if (showLabels) {
        final label = painters[i];
        label.paint(canvas, Offset(slot * i + (slot - label.width) / 2, plotHeight + 2));
      }
    }
  }

  @override
  bool shouldRepaint(_MiniBarPainter old) =>
      old.values != values || old.labels != labels || old.color != color || old.labelStyle != labelStyle;
}

/// Kästchen-Kalender: eine Spalte je Woche, Zeilen Montag bis Sonntag.
///
/// [days] beginnt an einem Montag und geht bis heute; ein Wert von 0 bis 1
/// färbt das Kästchen, `null` bleibt leer (z. B. nichts fällig). Passen
/// nicht alle Wochen, zeigt es die neuesten.
class HeatmapGrid extends StatelessWidget {
  const HeatmapGrid({super.key, required this.days, this.color});

  final List<double?> days;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return _fill(
      CustomPaint(painter: _HeatmapPainter(days: days, color: color ?? scheme.primary, track: scheme.surfaceContainerHighest)),
      height: 96,
    );
  }
}

class _HeatmapPainter extends CustomPainter {
  _HeatmapPainter({required this.days, required this.color, required this.track});

  final List<double?> days;
  final Color color;
  final Color track;

  @override
  void paint(Canvas canvas, Size size) {
    if (days.isEmpty || size.height < 14 || size.width < 4) return;
    const gap = 3.0;
    final cell = math.min((size.height - gap * 6) / 7, 22.0);
    if (cell < 2) return;
    final weeks = (days.length + 6) ~/ 7;
    final fitting = math.max(1, ((size.width + gap) / (cell + gap)).floor());
    final shown = math.min(weeks, fitting);
    final firstWeek = weeks - shown;
    final left = size.width - shown * (cell + gap) + gap;
    final radius = Radius.circular(cell / 4);
    for (var week = firstWeek; week < weeks; week++) {
      for (var weekday = 0; weekday < 7; weekday++) {
        final index = week * 7 + weekday;
        if (index >= days.length) break;
        final value = days[index];
        final rect = Rect.fromLTWH(
          left + (week - firstWeek) * (cell + gap),
          weekday * (cell + gap),
          cell,
          cell,
        );
        final paint = Paint()
          ..color = value == null || value <= 0
              ? track.withValues(alpha: value == null ? 0.35 : 1)
              : color.withValues(alpha: 0.25 + 0.75 * value.clamp(0.0, 1.0));
        canvas.drawRRect(RRect.fromRectAndRadius(rect, radius), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_HeatmapPainter old) => old.days != days || old.color != color || old.track != track;
}
