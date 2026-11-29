import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_daily_report/lifeos_daily_report.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_finance/lifeos_finance.dart';
import 'package:lifeos_habits/lifeos_habits.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_learning/lifeos_learning.dart';
import 'package:lifeos_notes/lifeos_notes.dart';
import 'package:lifeos_projects/lifeos_projects.dart';
import 'package:lifeos_sport/lifeos_sport.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';

import 'router.dart';
import 'sync_status_indicator.dart';

/// Geräteklasse dieses Geräts für die Anordnung der Übersicht.
DeviceClass get currentDeviceClass =>
    Platform.isAndroid || Platform.isIOS ? DeviceClass.phone : DeviceClass.desktop;

/// Alle Kacheln, die die Übersicht anbieten kann, in Standard-Reihenfolge.
/// Kennzahl-Kacheln sind anfangs nur am PC sichtbar.
const dashboardCatalog = <TileInfo>[
  TileInfo(id: 'calendar', title: 'Kalender', icon: Icons.calendar_month_outlined),
  TileInfo(id: 'next_alarm', title: 'Nächster Wecker', icon: Icons.alarm),
  TileInfo(id: 'daily_report', title: 'Daily Report', icon: Icons.edit_note),
  TileInfo(id: 'habits', title: 'Habits heute', icon: Icons.repeat),
  TileInfo(id: 'sport', title: 'Sport heute', icon: Icons.fitness_center),
  TileInfo(id: 'tasks', title: 'Aufgaben', icon: Icons.check_box_outlined),
  TileInfo(id: 'projects', title: 'Projekte', icon: Icons.work_outline),
  TileInfo(id: 'finance', title: 'Finanzen', icon: Icons.account_balance_wallet_outlined),
  TileInfo(id: 'shopping', title: 'Einkaufsliste', icon: Icons.shopping_cart_outlined),
  TileInfo(id: 'pinned_notes', title: 'Angeheftete Notizen', icon: Icons.push_pin_outlined),
  TileInfo(id: 'notes', title: 'Notizen', icon: Icons.sticky_note_2_outlined),
  TileInfo(id: 'meal_today', title: 'Essen heute', icon: Icons.restaurant_outlined, onPhone: false),
  TileInfo(id: 'expenses_trend', title: 'Ausgaben je Monat', icon: Icons.bar_chart, onPhone: false),
  TileInfo(id: 'habit_streaks', title: 'Habit-Serien', icon: Icons.local_fire_department_outlined, onPhone: false),
  TileInfo(id: 'learning_stats', title: 'Lernen', icon: Icons.school_outlined, onPhone: false),
  TileInfo(id: 'sport_progress', title: 'Sport-Fortschritt', icon: Icons.trending_up, onPhone: false),
];

/// Startseite mit den Kacheln, die für diese Geräteklasse eingeschaltet
/// sind, in der gespeicherten Reihenfolge.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  static const _weekdays = [
    'Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag',
  ];
  static const _months = [
    'Januar', 'Februar', 'März', 'April', 'Mai', 'Juni',
    'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember',
  ];

  static String _today() {
    final now = DateTime.now();
    return '${_weekdays[now.weekday - 1]}, ${now.day}. ${_months[now.month - 1]} ${now.year}';
  }

  static Widget? _buildTile(BuildContext context, String id) => switch (id) {
        'calendar' => CalendarDashboardTile(onOpen: () => context.go(Routes.calendar)),
        'next_alarm' => NextAlarmTile(onOpen: () => context.go(Routes.alarms)),
        'daily_report' => DailyReportTile(onOpen: () => context.go(Routes.dailyReport)),
        'habits' => HabitsTile(onOpen: () => context.go(Routes.habits)),
        'sport' => SportTile(onOpen: () => context.go(Routes.sport)),
        'tasks' => TasksDashboardTile(onOpenAll: () => context.go(Routes.tasks)),
        'projects' => ProjectsTile(
            onOpenAll: () => context.go(Routes.projects),
            onOpenProject: (id) => context.go(Routes.project(id)),
          ),
        'finance' => FinanceDashboardTile(onOpen: () => context.go(Routes.finance)),
        'shopping' => ShoppingListTile(onOpen: () => context.go(Routes.shoppingList)),
        'pinned_notes' => PinnedNotesTile(onOpenNote: (id) => context.go(Routes.note(id))),
        'notes' => NotesDashboardTile(
            onOpenAll: () => context.go(Routes.notes),
            onOpenNote: (id) => context.go(Routes.note(id)),
          ),
        'meal_today' => MealPlanTodayTile(onOpen: () => context.go(Routes.mealPlan)),
        'expenses_trend' => ExpensesTrendTile(onOpen: () => context.go(Routes.finance)),
        'habit_streaks' => HabitStreaksTile(onOpen: () => context.go(Routes.habits)),
        'learning_stats' => LearningStatsTile(onOpen: () => context.go(Routes.learning)),
        'sport_progress' => SportProgressTile(onOpen: () => context.go(Routes.sport)),
        _ => null,
      };

  void _openEditor(BuildContext context) => Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => DashboardEditorPage(catalog: dashboardCatalog, deviceClass: currentDeviceClass),
        ),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final deviceClass = currentDeviceClass;
    final layout = resolveLayout(ref.watch(storedLayoutProvider(deviceClass)).value, dashboardCatalog, deviceClass);
    final tiles = <Widget>[
      for (final setting in layout)
        if (setting.on)
          if (_buildTile(context, setting.id) case final tile?) tile,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Übersicht'),
        actions: [
          IconButton(
            tooltip: 'Übersicht anpassen',
            icon: const Icon(Icons.dashboard_customize_outlined),
            onPressed: () => _openEditor(context),
          ),
          const SyncStatusIndicator(),
          const SizedBox(width: 12),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 900 ? 2 : 1;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(_today(), style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 16),
              if (tiles.isEmpty) ...[
                const EmptyState(icon: Icons.dashboard_outlined, message: 'Alle Kacheln sind ausgeblendet.'),
                Center(
                  child: FilledButton.tonal(onPressed: () => _openEditor(context), child: const Text('Übersicht anpassen')),
                ),
              ] else if (columns == 1)
                for (final tile in tiles) ...[tile, const SizedBox(height: 16)]
              else
                for (var row = 0; row < tiles.length; row += 2) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: tiles[row]),
                      const SizedBox(width: 16),
                      Expanded(child: row + 1 < tiles.length ? tiles[row + 1] : const SizedBox()),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
            ],
          );
        },
      ),
    );
  }
}
