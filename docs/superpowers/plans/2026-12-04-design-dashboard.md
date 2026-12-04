# Dashboard, Hell/Dunkel, Display aus – Implementierungsplan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Übersicht als Kachel-Raster mit Diagrammen und Bearbeiten an Ort und Stelle, Hell/Dunkel-Schalter, „Display aus“.

**Architecture:** Bausteine im Design-System, Raster und Bearbeiten im Paket `lifeos_dashboard`, Kacheln in den Fachpaketen mit `TileSize`, Verdrahtung in der App.

**Tech Stack:** Flutter 3.50, Riverpod 3, Drift, screen_brightness, wakelock_plus.

**Spec:** `docs/superpowers/specs/2026-12-04-design-dashboard-design.md`

## Global Constraints

- Keine neuen Pakete; Diagramme als CustomPainter.
- Texte deutsch, Kachel-Texte mit `maxLines`/Ellipse.
- Version 0.12.0+12; kein neues DB-Schema.
- CI ist der Compiler: `tool/test.ps1` (Analyse, dann Pakete).

## Review Focus

1. Kachel in kleinster Zelle (170×140) mit Ahem-Schrift → kein RenderFlex-Überlauf (Test je Kachel/Größe).
2. Display aus aktiv, Licht-Wecker startet → Overlay weg, keine Helligkeits-Rücksetzung (Controller-Test).
3. Altes Layout-JSON ohne `size` bzw. unerlaubte Größe → Standardgröße (Layout-Test).
4. Ziehen einer Kachel auf sich selbst / auf eine ausgeblendete → keine Änderung (Grid-Test).
5. Theme-Wahl überlebt Neustart; unbekannter gespeicherter Wert → System (Test).

---

### Task 1: Design-System-Bausteine

**Files:** Create `packages/design_system/lib/src/dashboard_card.dart`, `mini_charts.dart`; Modify `charts.dart` (Höhe `double?`), `theme.dart`, `lifeos_design_system.dart`; Test `packages/design_system/test/dashboard_card_test.dart`.

**Produces:** `enum TileSize {small, wide, large}` mit `label`, `colSpan`, `rowSpan`; `DashboardCard({title, icon, child, onTap, trailing})`; `KpiValue({value, label, detail, color})`; `TileMessage(text)`; `TileList({children})`; `RingGauge({ratio, center, caption, color})`; `DonutChart({segments: List<DonutSegment(value,color,label)>, center})`; `Sparkline({values: List<double>, color})`; `MiniBars({values: List<double>, labels, color, highlightLast})`; `HeatmapGrid({days: List<double?> (alt→neu, Montag-ausgerichtet), color})`.

- [ ] Tests: jedes Diagramm in 170×100 und 60×40 ohne Ausnahme; leere Werte; `RingGauge` Semantik „3 von 5“; `TileSize.colSpan/rowSpan`.
- [ ] Implementieren, Commit.

### Task 2: Layout mit Größen und Packen

**Files:** Modify `packages/features/dashboard/lib/src/layout.dart`; Create `grid_layout.dart`, `dashboard_grid.dart`; Delete `dashboard_editor_page.dart`; Test `dashboard_test.dart`.

**Produces:** `TileInfo({…, sizes = TileSize.values, defaultSize = TileSize.wide})`; `TileSetting({id, on, size})` (JSON `size`); `resolveLayout` füllt/klemmt Größe; `GridItem/GridSlot`, `packGrid(items, columns) → GridPlacement(slots, rows)`; `gridColumnsFor(width)`, `cellHeightFor(cellWidth)`; `DashboardGrid({layout, catalog, editing, tileBuilder(context,id,size), onChanged})`; `showAddTileSheet`; `moveTile(list, fromId, toId)`.

- [ ] Tests: Packen (dicht, Spannen geklemmt), JSON-Rundlauf mit/ohne Größe, unerlaubte Größe → Standard, `moveTile` (vor/zurück/sich selbst), Grid im Bearbeiten-Modus: × blendet aus, Größen-Knopf wechselt, Menü „Nach hinten“, Sync-Test bleibt.
- [ ] Implementieren, Commit.

### Task 3: Kacheln

**Files:** alle `*/lib/src/ui/*tile*.dart`, neue `tasks_week_tile.dart`, `expenses_by_tag_tile.dart`, `habit_heatmap_tile.dart`, `sleep_tile.dart`; Rechenfunktionen `tasksDonePerDay`, `expensesByTag`, `habitDayRatios`, `sleepHours`.

**Consumes:** Task 1. Jede Kachel: `size` (Standard `TileSize.wide`), Rahmen `DashboardCard`.

- [ ] Tests der Rechenfunktionen; bestehende Kachel-Tests angepasst.
- [ ] Implementieren, Commit.

### Task 4: App

**Files:** `dashboard_page.dart` (Katalog 20 Kacheln, Bearbeiten), `appearance.dart` (`ThemeChoice`, `AppearanceStore`, `themeChoiceProvider`), `screen_off.dart` (`ScreenControl`, `DeviceScreenControl`, `ScreenOffController`, `screenOffProvider`, `ScreenOffOverlay`, `ScreenOffButton`), `app.dart`, `bootstrap.dart`, `main.dart`, `router.dart`, Einstellungen, `version.dart`, pubspec; AlarmsPage `actions`; Tests `dashboard_tiles_test.dart` (alle Kacheln × Größen, leer und mit Daten), `appearance_and_screen_off_test.dart`, `screenshot_test.dart`; CI lädt `apps/lifeos_app/build/screenshots` hoch (5 Tage).

- [ ] Implementieren, Tests, Commit, Push, CI.
