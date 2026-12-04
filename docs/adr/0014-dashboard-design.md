# ADR-0014: Dashboard-Raster, Hell/Dunkel, „Display aus“ (Welle J)

Status: angenommen · 04.12.2026 · Details: `docs/superpowers/specs/2026-12-04-design-dashboard-design.md`

## Entscheidungen

- **Raster mit festen Zellen** statt Liste: Spalten nach Breite (2/3/4), Zellhöhe aus der Zellbreite (62 %, 140–180 px), Kachelgrößen 1×1, 2×1, 2×2. Gepackt wird dicht (erste freie Stelle), damit keine Lücken bleiben; die gespeicherte Reihenfolge ist der Vorrang. Weil die Höhe fest ist, liefert jede Kachel je Größe eine eigene Ansicht und nutzt dafür Bausteine, die nicht überlaufen können (Kennzahlen skalieren, Listen schneiden ab).
- **Diagramme selbst gezeichnet** (CustomPainter im Design-System): Ring, Donut, Sparkline, Mini-Balken, Kästchen-Kalender. Kein Diagramm-Paket; Farben kommen aus dem Theme und passen zu Hell und Dunkel.
- **Größe im Layout-JSON** (`size`), kein neues Schema. Ältere Versionen ignorieren das Feld; speichern sie, gehen die Größen der Geräteklasse verloren.
- **Bearbeiten an Ort und Stelle** statt eigener Seite. Am Handy wird durch langes Drücken gezogen (sonst kämpft das Ziehen mit dem Scrollen), am PC am Griff. Für alles gibt es zusätzlich ein Menü (Größe, nach vorne/hinten, ausblenden).
- **Hell/Dunkel je Gerät** in `local_meta` (`ui.theme`), vor dem ersten Bild gelesen. Nicht synchronisiert, weil Handy und PC verschieden eingestellt sein dürfen.
- **„Display aus“ ohne echtes Abschalten:** Ein schwarzes Bild über der App, Helligkeit 0, Wakelock und ausgeblendete System-Leisten. Echtes Abschalten würde Antippen und Lichtwecken unmöglich machen. Beginnt ein Wecker (Licht oder Klingeln), endet es, und Helligkeit/Wakelock bleiben beim Wecker (`RingEffects`). Erinnerungen wecken nicht. Am PC nur das schwarze Bild.
- **Vorschaubilder aus Tests:** Ein Widget-Test rendert die Übersicht mit Beispieldaten (Handy, Tablet, PC; hell, dunkel) und die CI lädt die Bilder 5 Tage lang hoch, damit das Aussehen ohne Gerät geprüft werden kann.

## Folgen

- Bei LCD-Tablets bleibt die Hintergrundbeleuchtung auf Minimum leicht sichtbar.
- Das Tablet sollte bei „Display aus“ am Strom hängen, weil der Bildschirm die ganze Nacht an ist.
- Die alte Seite „Übersicht anpassen“ entfällt.
