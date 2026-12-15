# Updates und Küche – Implementierungsplan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Updates ohne Datenverlust (feste Signatur, Releases, Updater in der App) und bessere Küche (Zutaten im Rezept, Mengen in der Einkaufsliste).

**Architecture:** Reine Logik (Mengen-Parser, Versionsvergleich, Release-Auswahl, Download mit Prüfsumme) testbar ohne Plattform; UI in Küche bzw. App; CI veröffentlicht Releases.

**Tech Stack:** Flutter 3.50, Riverpod 3, dart:io HttpClient, crypto, open_filex 5 (Android), Inno Setup.

**Spec:** `docs/superpowers/specs/2026-12-15-updates-kueche-design.md`

## Global Constraints

- Version 0.13.0+13; kein neues DB-Schema.
- Netz nur nach Knopfdruck, nur zu api.github.com/github.com.
- Neue Pakete: `open_filex: ^5.0.0`, `crypto: ^3.0.6` (App).

## Review Focus

1. Release ohne „v“, mit Vorab-Version oder ohne passende Datei → kein Absturz, Hinweis (Test).
2. Download bricht ab oder Prüfsumme falsch → Datei gelöscht, Fehlermeldung (Test).
3. „2,5 kg“, „Milch“, „2 x Brot“, „500g Hack“, „Eier 10“ → richtig erkannt (Test).
4. Zutat im Editor tauschen gegen eine, die schon im Rezept ist → keine doppelte Zeile (Test).
5. Debug-signierte Android-Version → keine Installation, sondern Umzugs-Hinweis.

---

### Task 1: Küche
**Files:** `kitchen/lib/src/shopping_input.dart` (neu: `parseShoppingInput`, `formatShoppingQuantity`), `shopping_repository.dart` (`edit`), `ui/shopping_tab.dart`, `ui/shopping_item_dialog.dart` (neu), `ui/recipe_editor_page.dart`, `ui/recipe_detail_page.dart`, `ui/ingredient_picker.dart` (neu); Tests `shopping_input_test.dart`, Repository-Test `edit`, Widget-Tests.

### Task 2: Updater
**Files:** `apps/lifeos_app/lib/src/update/update_service.dart` (`compareVersions`, `ReleaseInfo`, `ReleaseAsset`, `pickRelease`, `UpdateService.check/download`), `update/update_flow.dart` (Dialoge, Installation), `settings_page.dart`, `backup/backup_page.dart` (`createBackupInteractive`), `security/.../auto_backup.dart` (`runNow`), `tool/prepare.ps1` (REQUEST_INSTALL_PACKAGES), `installer/lifeos.iss` (Neustart nach stillem Update), `.github/workflows/build.yml` (Release auf main, `signed`-Ausgabe, dart-define), `docs/releases/0.13.0.md`; Tests `update_service_test.dart` (lokaler HttpServer), AutoBackup-Test.
