# Welle G: Übersicht nach Wunsch und Essensplaner – Design

Status: freigegeben am 29.11.2026 („Passt, leg los“) · Version 0.9.0

## Ziele

- **Übersicht anpassen:** Kacheln an/aus und sortieren, „Zurücksetzen“. Je Geräteklasse (`phone` = Android/iOS, `desktop` = Windows) eine Anordnung, synchronisiert (`dashboard_layouts`, ID = Geräteklasse). Unbekannte Kacheln in gespeicherten Anordnungen werden ignoriert, neue erscheinen am Ende mit ihrer Standard-Sichtbarkeit.
- **Kennzahl-Kacheln** aus den Modulen: Ausgaben 6 Monate (Finanzen), Habit-Serien, Lernstatistik 30 Tage, Sport-Fortschritt (Gewicht 90 Tage, Trainings diese Woche), Essen heute (Küche). Standard: am PC sichtbar, am Handy ausgeblendet.
- **Wochen-Essensplaner** (Reiter „Wochenplan“ in der Küche, zwischen Rezepte und Einkaufsliste): Mo–So × Frühstück/Mittag/Abend/Snack; Eintrag = Rezept mit Portionen oder freier Text. Nährwerte pro Tag für eine Person (Summe der Portion je Rezept). „Zutaten der Woche auf die Einkaufsliste“: Menge × Portionen / Rezeptportionen, gleiche Zutat und Einheit werden addiert, auch mit offenen Einträgen.
- **Sport-Tracker „Aus dem Essensplan“:** geplante Rezepte des Tages je eine Portion als Einträge; Rezepte, die an dem Tag schon mit gleichem Namen eingetragen sind, werden übersprungen.

## Nicht-Ziele

Kachelgrößen, automatische Wochenvorschläge, Essensplan-Erinnerungen.

## Daten (Schema 9)

- `meal_plan_entries`: id, date, slot (`breakfast`|`lunch`|`dinner`|`snack`), recipe_id (nullable), note, servings (real). Gruppen: `plan` [date, slot], `meal` [recipe_id, note, servings].
- `dashboard_layouts`: id (`phone`|`desktop`), tiles (JSON `[{"id": …, "on": true}]`). Gruppe `tiles`.

## Module

Neues Paket `lifeos_dashboard` (Modell, Auflösung, Repository, Editor). Die App hält das Kachel-Verzeichnis (ID, Titel, Symbol, Standard je Geräteklasse, Builder). Kennzahl-Kacheln liegen in ihren Modulen.

## Tests

Auflösung der Anordnung (Reihenfolge, neue/unbekannte Kacheln, Standards je Klasse), Layout-Repository mit Sync, Wochenbeginn, Tagesnährwerte, Einkaufsmengen mit Portionen und Zusammenlegen, Essensplan-Repository mit Sync, Übernahme in den Tracker ohne Doppel, Widget-Tests der Kacheln, Migration 8 → 9.
