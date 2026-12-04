import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_app/src/app_providers.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_core/lifeos_core.dart';
import 'package:lifeos_daily_report/lifeos_daily_report.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_finance/lifeos_finance.dart';
import 'package:lifeos_habits/lifeos_habits.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_learning/lifeos_learning.dart';
import 'package:lifeos_notes/lifeos_notes.dart';
import 'package:lifeos_projects/lifeos_projects.dart';
import 'package:lifeos_sport/lifeos_sport.dart';
import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:lifeos_tags/lifeos_tags.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';

/// Alle Daten-Provider der Übersicht mit Beispieldaten rund um heute (oder
/// leer). Ohne Datenbank, damit Widget-Tests keine Timer offen lassen.
Widget sampleScope(Widget child, {bool withData = true}) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  DateTime day(int offset, [int hour = 0, int minute = 0]) =>
      DateTime(today.year, today.month, today.day + offset, hour, minute);
  Stream<List<T>> data<T>(List<T> items) => Stream.value(withData ? items : <T>[]);

  final tasks = [
    TaskItem(id: 't1', title: 'Steuerunterlagen sortieren', done: false, createdAt: day(-10), dueDate: isoDate(day(-1))),
    TaskItem(id: 't2', title: 'Geschenk für Oma besorgen', done: false, createdAt: day(-3), dueDate: isoDate(day(0))),
    TaskItem(id: 't3', title: 'Fahrrad zur Inspektion bringen', done: false, createdAt: day(-2), dueDate: isoDate(day(2))),
    TaskItem(id: 't4', title: 'Bücher zurückgeben', done: false, createdAt: day(-1)),
    for (var i = 0; i < 14; i++)
      for (var n = 0; n < (i * 7 + 3) % 5; n++)
        TaskItem(id: 'd$i-$n', title: 'Erledigt $i/$n', done: true, createdAt: day(-20), doneAt: day(-i, 9 + n)),
  ];

  const habits = [
    Habit(id: 'h1', name: 'Lesen', colorIndex: 1),
    Habit(id: 'h2', name: 'Laufen', colorIndex: 3, weekdays: {1, 3, 5}),
    Habit(id: 'h3', name: 'Zwei Liter Wasser', colorIndex: 5),
    Habit(id: 'h4', name: 'Meditieren', colorIndex: 7),
  ];
  final checks = [
    for (var i = 0; i < 150; i++)
      for (var h = 0; h < habits.length; h++)
        if (i == 0 ? h < 2 : (i * 7 + h * 3) % 5 != 0) HabitCheck(habitId: habits[h].id, date: day(-i), done: true),
  ];

  const tags = [
    TagItem(id: 'f1', scope: TagScope.finance, name: 'Lebensmittel', colorIndex: 2, monthlyLimitCents: 40000),
    TagItem(id: 'f2', scope: TagScope.finance, name: 'Freizeit', colorIndex: 6, monthlyLimitCents: 15000),
    TagItem(id: 'f3', scope: TagScope.finance, name: 'Wohnen', colorIndex: 0),
    TagItem(id: 'f4', scope: TagScope.finance, name: 'Mobilität', colorIndex: 4),
  ];
  final entries = [
    for (var m = 0; m < 12; m++) ...[
      FinanceEntry(
        id: 'in$m',
        kind: EntryKind.income,
        amountCents: 285000,
        title: 'Gehalt',
        date: DateTime(today.year, today.month - m, 1),
      ),
      FinanceEntry(
        id: 'rent$m',
        kind: EntryKind.expense,
        amountCents: 95000,
        title: 'Miete',
        tagIds: const ['f3'],
        date: DateTime(today.year, today.month - m, 1),
      ),
    ],
    for (var i = 0; i < 90; i++)
      FinanceEntry(
        id: 'x$i',
        kind: EntryKind.expense,
        amountCents: 900 + (i * 937) % 6000,
        title: 'Einkauf',
        tagIds: [const ['f1', 'f2', 'f4', 'f1', 'zzz'][i % 5]],
        date: day(-i * 4),
      ),
  ];

  final reports = [
    for (var i = 0; i < 30; i++)
      if (i % 6 != 4)
        DailyReport(
          date: day(-i),
          successes: 'Viel geschafft',
          sleptAt: 22 * 60 + 40 + (i * 13) % 70,
          wokeAt: 6 * 60 + 10 + (i * 17) % 60,
        ),
  ];

  final body = [
    for (var i = 91; i >= 0; i -= 7)
      BodyEntry(date: day(-i), values: {Measure.weight: 83.2 - (91 - i) * 0.025 + (i % 3) * 0.3}),
  ];

  final sessions = [
    for (var i = 0; i < 50; i += 2)
      StudySession(
        id: 's$i',
        areaId: 'a',
        mode: StudyMode.learn,
        startedAt: day(-i, 20),
        duration: Duration(minutes: 12 + (i * 7) % 25),
        total: 20,
        correct: 11 + i % 9,
      ),
  ];

  return ProviderScope(
    overrides: [
      syncStateProvider.overrideWith((ref) => Stream.value(const SyncState(phase: SyncPhase.synced))),
      storedLayoutProvider.overrideWith((ref, deviceClass) => Stream.value(null)),
      alarmDeviceChoicesProvider.overrideWith(
        (ref) => Stream.value(const [AlarmDeviceChoice(id: 'tablet', name: 'Tablet', isThisDevice: true)]),
      ),
      alarmsProvider.overrideWith(
        (ref) => data(const [
          AlarmItem(id: 'a1', label: 'Aufstehen', hour: 6, minute: 30, weekdays: {1, 2, 3, 4, 5, 6, 7}, lightMinutes: 20),
        ]),
      ),
      eventsProvider.overrideWith(
        (ref) => data([
          CalendarEvent(id: 'e1', title: 'Zahnarzt', start: day(0, 9).toUtc(), end: day(0, 10).toUtc()),
          CalendarEvent(
            id: 'e2',
            title: 'Team-Besprechung Quartalsplanung',
            start: day(0, 14).toUtc(),
            end: day(0, 15, 30).toUtc(),
          ),
          CalendarEvent(id: 'e3', title: 'Joggen mit Anna', start: day(0, 18).toUtc(), end: day(0, 19).toUtc()),
        ]),
      ),
      tasksProvider.overrideWith((ref) => data(tasks)),
      projectsProvider.overrideWith(
        (ref) => data([
          Project(id: 'p1', name: 'Umzug nach Leipzig', deadline: day(24), colorIndex: 2),
          const Project(id: 'p2', name: 'Steuererklärung', colorIndex: 4),
        ]),
      ),
      projectTasksProvider.overrideWith(
        (ref, projectId) => Stream.value([
          for (var i = 0; i < (projectId == 'p1' ? 5 : 4); i++)
            TaskItem(id: '$projectId-$i', title: 'Schritt $i', done: i < (projectId == 'p1' ? 3 : 1), createdAt: day(-5)),
        ]),
      ),
      habitsProvider.overrideWith((ref) => data(habits)),
      habitChecksProvider.overrideWith((ref) => data(checks)),
      financeEntriesProvider.overrideWith((ref) => data(entries)),
      tagsProvider.overrideWith((ref, scope) => data(scope == TagScope.finance ? tags : const <TagItem>[])),
      dailyReportsProvider.overrideWith((ref) => data(reports)),
      bodyEntriesProvider.overrideWith((ref) => data(body)),
      nutritionLogsProvider.overrideWith(
        (ref) => data([
          NutritionLog(id: 'n1', date: day(0), label: 'Frühstück', kcal: 620, waterMl: 500),
          NutritionLog(id: 'n2', date: day(0), label: 'Mittag', kcal: 840, waterMl: 750),
        ]),
      ),
      sportGoalsProvider.overrideWith(
        (ref) => Stream.value(withData ? const IntakeGoals(kcal: 2200, waterMl: 2500) : const IntakeGoals()),
      ),
      workoutSessionsProvider.overrideWith(
        (ref) => data([
          WorkoutSession(id: 'w1', planId: 'p', startedAt: day(-1, 18), duration: const Duration(minutes: 45)),
          WorkoutSession(id: 'w2', planId: 'p', startedAt: day(-3, 18), duration: const Duration(minutes: 40)),
        ]),
      ),
      trainingPlansProvider.overrideWith((ref) => data(const [TrainingPlan(id: 'p', name: 'Ganzkörper')])),
      studySessionsProvider.overrideWith((ref) => data(sessions)),
      shoppingItemsProvider.overrideWith(
        (ref) => data(const [
          ShoppingItem(id: 'i1', name: 'Hafermilch'),
          ShoppingItem(id: 'i2', name: 'Vollkornbrot'),
          ShoppingItem(id: 'i3', name: 'Äpfel'),
          ShoppingItem(id: 'i4', name: 'Kaffeebohnen'),
          ShoppingItem(id: 'i5', name: 'Spülmittel', checked: true),
        ]),
      ),
      mealPlanWeekProvider.overrideWith(
        (ref, week) => data([
          MealPlanEntry(id: 'm1', date: today, slot: MealSlot.breakfast, note: 'Porridge mit Beeren'),
          MealPlanEntry(id: 'm2', date: today, slot: MealSlot.lunch, note: 'Linsensuppe'),
          MealPlanEntry(id: 'm3', date: today, slot: MealSlot.dinner, note: 'Ofengemüse mit Feta'),
        ]),
      ),
      recipesProvider.overrideWith((ref) => Stream.value(const <Recipe>[])),
      ingredientsProvider.overrideWith((ref) => Stream.value(const <Ingredient>[])),
      notesProvider.overrideWith(
        (ref) => data([
          NoteItem(
            id: 'n1',
            title: 'Urlaubsideen',
            body: 'Lissabon, Porto und die Algarve im Herbst',
            createdAt: day(-10),
            updatedAt: day(-1),
            pinned: true,
          ),
          NoteItem(id: 'n2', title: 'Rezept Linsensuppe', body: 'Linsen, Karotten, Kreuzkümmel', createdAt: day(-8), updatedAt: day(-2)),
          NoteItem(id: 'n3', title: 'Geschenkideen', body: 'Buch, Kochkurs', createdAt: day(-6), updatedAt: day(-4)),
        ]),
      ),
      pinnedNotesProvider.overrideWith(
        (ref) => data([
          NoteItem(
            id: 'n1',
            title: 'Urlaubsideen',
            body: 'Lissabon, Porto und die Algarve im Herbst',
            createdAt: day(-10),
            updatedAt: day(-1),
            pinned: true,
          ),
        ]),
      ),
    ],
    child: child,
  );
}
