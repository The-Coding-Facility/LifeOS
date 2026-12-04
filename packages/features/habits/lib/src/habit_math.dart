import 'package:lifeos_core/lifeos_core.dart';

import 'model.dart';

/// Erledigte Tage (`yyyy-mm-dd`) je Habit.
Map<String, Set<String>> doneDaysByHabit(Iterable<HabitCheck> checks) {
  final result = <String, Set<String>>{};
  for (final check in checks) {
    if (!check.done) continue;
    result.putIfAbsent(check.habitId, () => <String>{}).add(isoDate(check.date));
  }
  return result;
}

/// Wie viele fällige Tage in Folge das Habit erledigt wurde. Tage, an denen
/// es nicht dran ist, unterbrechen die Serie nicht. Ist es heute dran, aber
/// noch offen, zählt die Serie bis gestern.
int habitStreak(Habit habit, Set<String> doneDays, DateTime today) {
  var day = dateOnly(today);
  if (habit.isDueOn(day) && !doneDays.contains(isoDate(day))) {
    day = DateTime(day.year, day.month, day.day - 1);
  }
  var streak = 0;
  for (var guard = 0; guard < 3660; guard++) {
    if (!habit.isDueOn(day)) {
      day = DateTime(day.year, day.month, day.day - 1);
      continue;
    }
    if (!doneDays.contains(isoDate(day))) break;
    streak++;
    day = DateTime(day.year, day.month, day.day - 1);
  }
  return streak;
}

/// Anteil erledigter fälliger Tage in den letzten [days] Tagen bis heute.
/// Heute zählt nur, wenn es schon erledigt ist.
double completionRate(Habit habit, Set<String> doneDays, DateTime today, {int days = 30}) {
  final end = dateOnly(today);
  var due = 0;
  var done = 0;
  for (var offset = 0; offset < days; offset++) {
    final day = DateTime(end.year, end.month, end.day - offset);
    if (!habit.isDueOn(day)) continue;
    final isDone = doneDays.contains(isoDate(day));
    if (offset == 0 && !isDone) continue;
    due++;
    if (isDone) done++;
  }
  return due == 0 ? 0 : done / due;
}

/// Anteil der erledigten fälligen Habits je Tag für den Kästchen-Kalender:
/// vom Montag vor [weeks] − 1 Wochen bis heute. Ein Habit zählt ab seinem
/// ersten Eintrag; archivierte zählen nicht. `null` = an dem Tag war nichts
/// fällig.
List<double?> habitDayRatios(
  Iterable<Habit> habits,
  Iterable<HabitCheck> checks,
  DateTime today, {
  int weeks = 26,
}) {
  final end = dateOnly(today);
  final start = DateTime(end.year, end.month, end.day - (end.weekday - 1) - (weeks - 1) * 7);
  final active = [for (final habit in habits) if (!habit.archived) habit];
  final firstDay = <String, DateTime>{};
  for (final check in checks) {
    final day = dateOnly(check.date);
    final known = firstDay[check.habitId];
    if (known == null || day.isBefore(known)) firstDay[check.habitId] = day;
  }
  final done = doneDaysByHabit(checks);
  final result = <double?>[];
  for (var day = start; !day.isAfter(end); day = DateTime(day.year, day.month, day.day + 1)) {
    var due = 0;
    var finished = 0;
    for (final habit in active) {
      if (!habit.isDueOn(day) || day.isBefore(firstDay[habit.id] ?? end)) continue;
      due++;
      if (done[habit.id]?.contains(isoDate(day)) ?? false) finished++;
    }
    result.add(due == 0 ? null : finished / due);
  }
  return result;
}
