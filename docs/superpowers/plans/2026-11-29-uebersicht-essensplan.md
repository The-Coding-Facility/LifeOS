# Übersicht nach Wunsch und Essensplaner (Welle G) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans.

**Goal:** LifeOS 0.9.0. **Spec:** `docs/superpowers/specs/2026-11-29-uebersicht-essensplan-design.md`

## Global Constraints
Schema 9, App 0.9.0+9; Plugins nur in der App; Texte deutsch.

## Review Focus
- Gespeicherte Anordnung mit gelöschter Kachel-ID → wird übersprungen.
- Rezept im Plan gelöscht → Platz zeigt „Gelöschtes Rezept“, keine Einkaufsmengen.
- Rezept mit 0 Portionen → wie 1 Portion.
- Woche über Monats-/Jahreswechsel.
- Doppeltes Übernehmen in den Tracker → keine Duplikate.

### Task 1: Persistenz (Tabellen, Schema 9, Sync-Schemas, Migrationstest)
### Task 2: Küche – Essensplan (Modell, Mathe, Repository, Einkaufsmengen, Reiter, Kachel, Tests)
### Task 3: lifeos_dashboard (Modell, resolveLayout, Repository, Editor, Tests)
### Task 4: Kennzahl-Kacheln (Finanzen, Habits, Lernen, Sport) und Tracker-Übernahme, Tests
### Task 5: App (Verzeichnis, Übersicht, Editor-Route, Küche-Reiterindex, Overrides), README, ADR-0011, Fahrplan, CI, main
