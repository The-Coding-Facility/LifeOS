# ADR-0011: Übersicht nach Wunsch und Essensplaner (Welle G)

Status: angenommen · 29.11.2026 · Details: `docs/superpowers/specs/2026-11-29-uebersicht-essensplan-design.md`

## Entscheidungen

- **Anordnung je Geräteklasse** (`phone`, `desktop`) als synchronisierter Datensatz (`dashboard_layouts`). Ein zweites Handy übernimmt die Handy-Anordnung. „Zurücksetzen“ löscht den Datensatz; neues Speichern belebt ihn wieder.
- **Kachel-Verzeichnis in der App**, Anordnungslogik und Editor im Paket `lifeos_dashboard`. Gespeicherte, aber unbekannte Kacheln werden übersprungen; neue Kacheln erscheinen am Ende mit ihrer Standard-Sichtbarkeit.
- **Kennzahl-Kacheln liefern die Module selbst** (Finanzen, Habits, Lernen, Sport, Küche), wie im Architekturkonzept („Kennzahlen-Schnittstelle“). Standard: am PC sichtbar, am Handy ausgeblendet.
- **Essensplan in der Küche** (`meal_plan_entries`): Rezept mit Portionen oder freier Text je Mahlzeit. Nährwerte pro Tag für eine Person (eine Portion je Rezept). Einkaufsmengen = Rezeptmenge × geplante Portionen / Rezeptportionen, zusammengelegt mit offenen Einträgen gleicher Zutat und Einheit.
- **Sport übernimmt aus dem Plan** je eine Portion. Doppel werden am Namen erkannt.
- Die Küche hat jetzt vier Reiter; ihre Indizes sind als Konstanten benannt.

## Folgen

- Schema 9. Beide Geräte müssen auf 0.9.0.
