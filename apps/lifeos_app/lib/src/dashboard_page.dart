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

import 'appearance.dart';
import 'router.dart';
import 'screen_off.dart';
import 'sync_status_indicator.dart';

/// Geräteklasse dieses Geräts für die Anordnung der Übersicht.
DeviceClass get currentDeviceClass =>
    Platform.isAndroid || Platform.isIOS ? DeviceClass.phone : DeviceClass.desktop;

const _small = TileSize.small;
const _wide = TileSize.wide;
const _large = TileSize.large;

/// Alle Kacheln, die die Übersicht anbieten kann, in Standard-Reihenfolge
/// und -Größe. Einige sind anfangs nur am PC sichtbar.
const dashboardCatalog = <TileInfo>[
  TileInfo(id: 'next_alarm', title: 'Nächster Wecker', icon: Icons.alarm, sizes: [_small, _wide], defaultSize: _small),
  TileInfo(id: 'daily_report', title: 'Daily Report', icon: Icons.edit_note, sizes: [_small, _wide], defaultSize: _small),
  TileInfo(id: 'calendar', title: 'Termine heute', icon: Icons.calendar_month_outlined),
  TileInfo(id: 'tasks', title: 'Aufgaben', icon: Icons.check_box_outlined),
  TileInfo(id: 'habits', title: 'Habits heute', icon: Icons.repeat),
  TileInfo(id: 'sport', title: 'Sport heute', icon: Icons.fitness_center, sizes: [_small, _wide], defaultSize: _small),
  TileInfo(id: 'finance', title: 'Finanzen', icon: Icons.account_balance_wallet_outlined, defaultSize: _small),
  TileInfo(id: 'tasks_week', title: 'Erledigte Aufgaben', icon: Icons.task_alt, sizes: [_wide, _large]),
  TileInfo(id: 'sleep', title: 'Schlaf', icon: Icons.bedtime_outlined, defaultSize: _small),
  TileInfo(id: 'shopping', title: 'Einkaufsliste', icon: Icons.shopping_cart_outlined, defaultSize: _small),
  TileInfo(id: 'habit_heatmap', title: 'Habit-Kalender', icon: Icons.grid_view, sizes: [_wide, _large]),
  TileInfo(id: 'expenses_by_tag', title: 'Ausgaben nach Kategorie', icon: Icons.donut_large, sizes: [_wide, _large]),
  TileInfo(id: 'projects', title: 'Projekte', icon: Icons.work_outline, sizes: [_wide, _large]),
  TileInfo(id: 'pinned_notes', title: 'Angeheftete Notizen', icon: Icons.push_pin_outlined, sizes: [_wide, _large]),
  TileInfo(id: 'notes', title: 'Notizen', icon: Icons.sticky_note_2_outlined, sizes: [_wide, _large]),
  TileInfo(id: 'meal_today', title: 'Essen heute', icon: Icons.restaurant_outlined, sizes: [_wide, _large], onPhone: false),
  TileInfo(id: 'expenses_trend', title: 'Ausgaben je Monat', icon: Icons.bar_chart, sizes: [_wide, _large], onPhone: false),
  TileInfo(id: 'habit_streaks', title: 'Habit-Serien', icon: Icons.local_fire_department_outlined, onPhone: false),
  TileInfo(id: 'learning_stats', title: 'Lernen', icon: Icons.school_outlined, onPhone: false),
  TileInfo(id: 'sport_progress', title: 'Gewicht & Training', icon: Icons.trending_up, onPhone: false),
];

/// Baut die Kachel [id] in der Größe [size]; unbekannte Kacheln bleiben leer.
Widget buildDashboardTile(BuildContext context, String id, TileSize size) {
  void go(String route) => context.go(route);
  return switch (id) {
    'next_alarm' => NextAlarmTile(size: size, onOpen: () => go(Routes.alarms)),
    'daily_report' => DailyReportTile(size: size, onOpen: () => go(Routes.dailyReport)),
    'calendar' => CalendarDashboardTile(size: size, onOpen: () => go(Routes.calendar)),
    'tasks' => TasksDashboardTile(size: size, onOpenAll: () => go(Routes.tasks)),
    'habits' => HabitsTile(size: size, onOpen: () => go(Routes.habits)),
    'sport' => SportTile(size: size, onOpen: () => go(Routes.sport)),
    'finance' => FinanceDashboardTile(size: size, onOpen: () => go(Routes.finance)),
    'tasks_week' => TasksWeekTile(size: size, onOpen: () => go(Routes.tasks)),
    'sleep' => SleepTile(size: size, onOpen: () => go(Routes.dailyReport)),
    'shopping' => ShoppingListTile(size: size, onOpen: () => go(Routes.shoppingList)),
    'habit_heatmap' => HabitHeatmapTile(size: size, onOpen: () => go(Routes.habits)),
    'expenses_by_tag' => ExpensesByTagTile(size: size, onOpen: () => go(Routes.finance)),
    'projects' => ProjectsTile(
        size: size,
        onOpenAll: () => go(Routes.projects),
        onOpenProject: (projectId) => go(Routes.project(projectId)),
      ),
    'pinned_notes' => PinnedNotesTile(
        size: size,
        onOpenAll: () => go(Routes.notes),
        onOpenNote: (noteId) => go(Routes.note(noteId)),
      ),
    'notes' => NotesDashboardTile(
        size: size,
        onOpenAll: () => go(Routes.notes),
        onOpenNote: (noteId) => go(Routes.note(noteId)),
      ),
    'meal_today' => MealPlanTodayTile(size: size, onOpen: () => go(Routes.mealPlan)),
    'expenses_trend' => ExpensesTrendTile(size: size, onOpen: () => go(Routes.finance)),
    'habit_streaks' => HabitStreaksTile(size: size, onOpen: () => go(Routes.habits)),
    'learning_stats' => LearningStatsTile(size: size, onOpen: () => go(Routes.learning)),
    'sport_progress' => SportProgressTile(size: size, onOpen: () => go(Routes.sport)),
    _ => const SizedBox.shrink(),
  };
}

/// Startseite: Kacheln im Raster, je Geräteklasse angeordnet. Der Stift
/// schaltet in den Bearbeiten-Modus.
class DashboardPage extends ConsumerStatefulWidget {
  const DashboardPage({super.key, this.deviceClass});

  /// Nur für Tests; sonst die Klasse dieses Geräts.
  final DeviceClass? deviceClass;

  @override
  ConsumerState<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends ConsumerState<DashboardPage> {
  var _editing = false;

  Future<void> _confirmReset(DeviceClass deviceClass) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Übersicht zurücksetzen?'),
        content: Text(
          'Alle Kacheln kommen in die Standard-Reihenfolge und -Größe '
          '(für alle Geräte der Art „${deviceClass.label}“).',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Zurücksetzen')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await ref.read(dashboardRepositoryProvider).reset(deviceClass);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final deviceClass = widget.deviceClass ?? currentDeviceClass;
    final layout = resolveLayout(ref.watch(storedLayoutProvider(deviceClass)).value, dashboardCatalog, deviceClass);
    void save(List<TileSetting> next) => ref.read(dashboardRepositoryProvider).save(deviceClass, next);
    void addTile() => showAddTileSheet(context, layout: layout, catalog: dashboardCatalog, onChanged: save);
    final anyVisible = layout.any((tile) => tile.on);
    final touch = theme.platform == TargetPlatform.android || theme.platform == TargetPlatform.iOS;

    return Scaffold(
      appBar: AppBar(
        title: Text(_editing ? 'Anpassen' : 'Übersicht'),
        actions: _editing
            ? [
                IconButton(tooltip: 'Kachel hinzufügen', icon: const Icon(Icons.add), onPressed: addTile),
                IconButton(
                  tooltip: 'Zurücksetzen',
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () => _confirmReset(deviceClass),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12, left: 4),
                  child: FilledButton(onPressed: () => setState(() => _editing = false), child: const Text('Fertig')),
                ),
              ]
            : [
                const ThemeToggleButton(),
                const ScreenOffButton(),
                IconButton(
                  tooltip: 'Übersicht anpassen',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => setState(() => _editing = true),
                ),
                const SyncStatusIndicator(),
                const SizedBox(width: 12),
              ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: _editing
                ? Text(
                    '${touch ? 'Lange drücken und ziehen' : 'Am Griff ziehen'} zum Verschieben, '
                    'antippen für Größe und mehr. Gilt für alle Geräte der Art „${deviceClass.label}“.',
                    style: theme.textTheme.bodySmall,
                  )
                : Text(formatDateLong(DateTime.now()), style: theme.textTheme.titleMedium),
          ),
          if (!anyVisible) ...[
            const EmptyState(icon: Icons.dashboard_outlined, message: 'Alle Kacheln sind ausgeblendet.'),
            Center(child: FilledButton.tonal(onPressed: addTile, child: const Text('Kachel hinzufügen'))),
          ] else
            DashboardGrid(
              layout: layout,
              catalog: dashboardCatalog,
              editing: _editing,
              tileBuilder: buildDashboardTile,
              onChanged: save,
            ),
        ],
      ),
    );
  }
}
