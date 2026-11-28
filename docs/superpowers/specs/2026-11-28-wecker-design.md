# Welle E: Wecker – Design

Status: freigegeben am 28.11.2026 („Passt, leg los“) · Version 0.7.0

## Absicht

Der Wecker ist das letzte große Modul aus dem Auftrag. Er soll am Handy zuverlässig klingeln, auch gesperrt und bei geschlossener App, und auf mehreren Geräten unterschiedlich reagieren können (Handy klingelt, PC meldet nur). Eigene Töne werden einmal ausgewählt und kommen per Sync auf alle Geräte.

## Ziele

- Wecker mit Uhrzeit, Name, Wochentagen oder einmalig, an/aus.
- Ton: Systemton, drei mitgelieferte Töne (selbst erzeugt), eigene Dateien (MP3, WAV, OGG, M4A, höchstens 15 MB). Probehören im Editor.
- Lautstärke 0–100 %, langsam lauter werden (aus, 15 s, 30 s, 1 min, 2 min), Vibration, Schlummern (5, 9, 10, 15 min).
- Geräteauswahl: je Gerät „klingeln“, „nur Benachrichtigung“ oder „aus“. Ohne Auswahl klingeln alle Geräte.
- Lichtwecken (Android): 5, 10, 15 oder 30 Minuten vorher erscheint die Weckansicht über dem Sperrbildschirm. Die gewählte Farbe wird von Schwarz aus heller, die Bildschirmhelligkeit steigt. „Ich bin wach“ beendet Licht und Klingeln dieses Termins.
- Klingel-Ansicht mit „Aus“ und „Schlummern“, auch bei gesperrter App (PIN) bedienbar, sie zeigt nur den Weckernamen.
- Einmalige Wecker schalten sich nach dem Ausschalten ab.
- Übersicht: Kachel „Nächster Wecker“ für dieses Gerät.
- Eigene Töne werden per Sync übertragen (erste Dateiübertragung in LifeOS).

## Nicht-Ziele

- iOS (kein Build), Rezeptbilder, Wecker per Sprache, PC holt sich nicht selbst in den Vordergrund, kein Vollbildfenster am PC.
- Kein Aufräumen ungenutzter Tondateien.

## Anti-Ziele

- Ein Wecker darf nie still ausfallen, nur weil ein eigener Ton noch nicht übertragen ist: dann klingelt der Systemton.
- Die PIN-Sperre darf das Ausschalten nicht verhindern.

## Entscheidungen

| Frage | Optionen | Wahl |
| --- | --- | --- |
| Klingeln am Handy | (a) Paket `alarm` (AlarmManager + Vordergrunddienst, eigene Töne, Lauter-Werden), (b) vorhandene Benachrichtigungen mit Vollbild-Intent, (c) eigener Kotlin-Code | **(a)**. (b) kann eigene Töne und Lauter-Werden kaum, (c) ist ohne Testgerät schwer zu prüfen. |
| Klingeln am PC | (a) Zeitgeber der laufenden App, Windows-Meldung plus Ton über `audioplayers`, (b) nur Windows-Alarmmeldung | **(a)**, nur so gehen eigene Töne. |
| Wiederholung am Handy | (a) nur nächster Termin, (b) alle Termine der nächsten 8 Tage vorplanen | **(b)**. Klingelt auch, wenn LifeOS eine Woche nicht geöffnet wurde. |
| Ablage der Töne | (a) unverschlüsselt im privaten App-Ordner, (b) verschlüsselt, zum Klingeln entschlüsseln | **(a)**, vom Nutzer bestätigt. Der Android-Wecker braucht eine normale Datei, Töne sind nicht persönlich. |
| Dateiname | Inhalt-Hash (SHA-256) plus Endung | Gleiche Datei auf zwei Geräten = ein Eintrag. Endung für den Windows-Player. |
| Übertragung | neuer Endpunkt `/file` im vorhandenen verschlüsselten Sync, nach dem Abholen der Änderungen | Fehlende Dateien werden per Hash geholt und geprüft. |
| Lichtwecken am Handy | eigener stiller Vorab-Wecker mit Vollbild-Intent, Ansicht in Flutter | Kein eigener nativer Code. |
| Helligkeit | Paket `screen_brightness` (nur App-Helligkeit), Bildschirm an mit `wakelock_plus` | Keine Systemrechte nötig. |
| Dateiauswahl | `file_selector` (offizielles Flutter-Paket) | Läuft unter Windows und Android ohne Speicherrecht. |

## Daten (Schema 7)

- `alarms`: id, label, hour, minute, weekdays (`"1,2,3"` ISO-Wochentage, leer = einmalig), enabled, tone (`system`, `builtin:<key>`, `file:<hash>`), volume (0–100), fade_seconds, vibrate, snooze_minutes, light_minutes (0 = aus), light_color (Index), targets (JSON `[{"device": id, "mode": "ring"|"notify"|"off"}]`).
- Feldgruppen: label, time [hour, minute], repeat [weekdays], enabled, sound [tone, volume, fade_seconds, vibrate], snooze, light [light_minutes, light_color], targets.
- `blobs`: id = SHA-256, name, kind (`tone`), extension, size; eine Feldgruppe `meta`. Löschen als Tombstone; erneutes Hinzufügen belebt den Datensatz wieder.

## Module

`lifeos_alarms` (Modell, Planung, Repository, Oberfläche) kennt keine Plugins. Die App liefert über Provider: Geräteauswahl, Probehören, Dateiauswahl, „klingelt gerade“ und die Steuerung (Aus, Schlummern, Wach). Die App plant mit `AlarmScheduler` nach jeder Änderung neu und gibt den Plan an eine Plattform-Umsetzung (Android: `alarm`, Windows: Zeitgeber). `BlobStore` liegt in der Persistenz, der Sync nutzt ihn für `/file`.

Die Termin-Erinnerungen löschen beim Neuplanen nur noch ihre eigenen Benachrichtigungen, nicht die der Wecker.

## Tests

Planung (Wochentage, einmalig, Fenster 8 Tage, Licht vorher, Ziele ring/notify/off, Licht nicht in der Vergangenheit, stabile Zahl-IDs), Text „Mo–Fr“/„Täglich“/„Einmalig“, Repository mit Sync (Wecker und Ton), BlobStore (Hash, Prüfung, Pfad), Wiederbeleben gelöschter Töne, Dateiübertragung über HTTP zwischen zwei Diensten, Migration 6 → 7, Liste und Kachel als Widget-Test.

## Für den Bau offen

Farben der Lichtpalette, Texte, genaue Anordnung der Oberfläche.
