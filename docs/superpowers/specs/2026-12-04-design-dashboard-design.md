# Welle J: Dashboard mit Diagrammen, Hell/Dunkel, „Display aus“ – Design

Status: freigegeben am 04.12.2026 („Raster mit Kachelgrößen“, „Ganz schwarz“, „Nur Wecker“, „Passt, leg los“) · Version 0.12.0

## Absicht

Die Übersicht soll wie ein Dashboard aussehen statt wie eine Liste: viele Diagramme, frei anordenbar. Hell und Dunkel sollen umschaltbar sein. Ein Tablet an der Schlafzimmerwand soll nachts dunkel sein und erst mit dem Licht-Wecker wieder hell werden.

## Ziele

1. **Raster mit drei Kachelgrößen:** Klein (1×1), Breit (2×1), Groß (2×2). Am Handy 2 Spalten (Breite < 600), Tablet 3 (< 1100), PC 4. Zellhöhe = 62 % der Zellbreite, mindestens 140, höchstens 180. Lücken werden mit späteren Kacheln gefüllt (dichtes Packen), die Reihenfolge bestimmt den Vorrang.
2. **Diagramme:** Ring (Fortschritt), Donut (Anteile), Sparkline (Verlauf ohne Achsen), Mini-Balken, Kästchen-Kalender (Habits), dazu die bestehenden Linien- und Balkendiagramme. Alle selbst gezeichnet, ohne Zusatzpaket, Farben aus dem Theme.
3. **Neue Kacheln:** „Erledigte Aufgaben“ (Balken je Tag, 7 bzw. 14 Tage), „Ausgaben nach Kategorie“ (Donut dieses Monats, Buchung zählt zur ersten Kategorie, ohne Kategorie = „Ohne Kategorie“), „Habit-Kalender“ (Anteil erledigter fälliger Habits je Tag, bis 26 Wochen, so viele wie passen), „Schlaf“ (Dauer aus dem Daily Report, Ø 7 Nächte; Balken 14 bzw. 30 Nächte).
4. **Bestehende Kacheln** bekommen je Größe eine passende Ansicht (Klein = Kennzahl/Ring, Breit/Groß = Liste oder Diagramm). Jede Kachel öffnet beim Antippen ihren Bereich.
5. **Anpassen direkt auf der Übersicht:** Stift → Bearbeiten. Je Kachel: Griff zum Ziehen (auf eine andere Kachel fallen lassen = deren Platz nehmen), × zum Ausblenden, Größen-Knopf (wechselt durch die erlaubten Größen), Antippen öffnet ein Menü (Größe, Nach vorne, Nach hinten, Ausblenden). Oben: „Kachel hinzufügen“ (ausgeblendete Kacheln, kommen ans Ende), „Zurücksetzen“, „Fertig“. Weiter getrennt für Handy und PC, synchronisiert wie bisher.
6. **Hell/Dunkel:** Einstellung „Erscheinungsbild: System / Hell / Dunkel“ je Gerät (`local_meta` `ui.theme`), beim Start vor dem ersten Bild gelesen. Sonne/Mond-Knopf auf der Übersicht schaltet zwischen Hell und Dunkel (ausgehend vom gerade sichtbaren).
7. **Display aus:** Knopf auf der Übersicht und auf der Wecker-Seite. Ganz schwarzer Vollbild-Schutz über allem außer dem Wecker. Am Handy/Tablet zusätzlich: Helligkeit 0, Bildschirm bleibt an (Wakelock), System-Leisten ausgeblendet. Ende durch Antippen, eine Taste, Rückkehr der App in den Vordergrund, oder wenn ein Wecker seine Lichtphase beginnt oder klingelt. Beim Ende durch den Wecker bleiben Helligkeit und Wakelock dem Wecker überlassen. Am PC nur das schwarze Bild.

## Nicht-Ziele

Erinnerungen wecken das Display nicht. Keine Uhr auf dem schwarzen Bild. Kein echtes Abschalten der Hintergrundbeleuchtung (bei LCD glimmt sie auf Minimum). Keine frei wählbaren Kachelhöhen, keine eigenen Kacheln.

## Anti-Ziele

- Kein Kachelinhalt darf über den Rand laufen (Fehlerstreifen oder abgeschnittene Knöpfe); Listen zeigen, was passt.
- „Display aus“ darf das Klingeln oder Lichtwecken nie verhindern oder dunkler machen.
- Ein altes Gerät (0.11) darf ein neues Layout lesen können; verliert es beim Speichern die Größen, ist das hinnehmbar.

## Daten

Kein neues Schema. Das Layout-JSON bekommt je Kachel `size` (`small`/`wide`/`large`); fehlt es oder ist es für die Kachel nicht erlaubt, gilt ihre Standardgröße.

## Module

- `lifeos_design_system`: `TileSize`, `DashboardCard`, `KpiValue`, `TileMessage`, `RingGauge`, `DonutChart`, `Sparkline`, `MiniBars`, `HeatmapGrid`; Linien-/Balkendiagramm dürfen die Höhe vom Eltern-Widget nehmen.
- `lifeos_dashboard`: Größen in `TileInfo`/`TileSetting`, `packGrid`, `DashboardGrid` mit Bearbeiten-Modus und Menüs. Die alte Editor-Seite entfällt.
- Fachpakete: Kacheln mit `size`, neue Kacheln und reine Rechenfunktionen.
- App: neue Übersicht, `ThemeChoice` + Einstellung, `ScreenOffController` + Overlay + Knöpfe; Wecker-Seite bekommt zusätzliche Aktionen.

## Ansätze

- **Raster mit Kachelgrößen (gewählt)** – am meisten Freiheit, braucht feste Zellhöhen und Kachelinhalte je Größe.
- Feste Bereiche (Kennzahlen/Heute/Verläufe) – einfacher, aber weniger frei; abgelehnt.
- Diagramm-Paket (fl_chart) – mehr Diagrammarten, aber zusätzliche Abhängigkeit und eigener Stil; die benötigten Formen sind klein genug zum Selbstzeichnen.

## Dem Bauenden überlassen

Genaue Farben, Abstände, Symbole, Texte der leeren Zustände. Ob Kachel-Anordnung animiert wird.

## Prüfung

Jede Kachel in jeder erlaubten Größe in der kleinsten Zellgröße mit leeren und mit Beispieldaten ohne Fehler; Packen, Layout-JSON, Rechenfunktionen, Theme-Speicherung und Display-aus-Ablauf mit Tests. Zusätzlich erzeugt ein Test Bilder der Übersicht (Handy/Tablet/PC, hell/dunkel), die CI als kurzlebiges Artefakt hochlädt, damit das Aussehen geprüft werden kann.
