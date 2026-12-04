import 'package:lifeos_core/lifeos_core.dart';

import 'task_item.dart';

/// Erledigte Aufgaben je Tag, von vor [days] − 1 Tagen bis heute.
List<int> tasksDonePerDay(Iterable<TaskItem> tasks, DateTime today, {int days = 7}) {
  final end = dateOnly(today);
  final start = DateTime(end.year, end.month, end.day - (days - 1));
  final counts = List.filled(days, 0);
  for (final task in tasks) {
    final doneAt = task.doneAt;
    if (!task.done || doneAt == null) continue;
    final day = dateOnly(doneAt.toLocal());
    if (day.isBefore(start) || day.isAfter(end)) continue;
    // Tage zählen statt Stunden teilen, damit die Zeitumstellung nicht stört.
    var index = 0;
    while (DateTime(start.year, start.month, start.day + index) != day) {
      index++;
    }
    counts[index]++;
  }
  return counts;
}

/// Fortschritt von heute: erledigt heute gegen erledigt heute plus offene,
/// die heute oder früher fällig sind.
({int done, int total}) todayProgress(Iterable<TaskItem> tasks, DateTime today) {
  final day = isoDate(dateOnly(today));
  var done = 0;
  var open = 0;
  for (final task in tasks) {
    final doneAt = task.doneAt;
    if (task.done) {
      if (doneAt != null && isoDate(doneAt.toLocal()) == day) done++;
    } else if (task.dueDate case final due? when due.compareTo(day) <= 0) {
      open++;
    }
  }
  return (done: done, total: done + open);
}

/// Offene Aufgaben: zuerst die mit Fälligkeit (früheste zuerst), dann ohne.
List<TaskItem> openTasksByDue(Iterable<TaskItem> tasks) {
  final open = [for (final task in tasks) if (!task.done) task];
  open.sort((a, b) {
    final da = a.dueDate;
    final db = b.dueDate;
    if (da == null && db == null) return b.createdAt.compareTo(a.createdAt);
    if (da == null) return 1;
    if (db == null) return -1;
    return da.compareTo(db);
  });
  return open;
}
