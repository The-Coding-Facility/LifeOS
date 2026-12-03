# Welle I: Sicherung, Papierkorb, Rezeptbilder, Biometrie – Design

Status: freigegeben am 03.12.2026 („Passt, leg los“, „Wöchentlich am PC“) · Version 0.11.0

## Absicht

Daten sollen einen Geräteverlust überstehen, versehentlich Gelöschtes soll zurückkommen, Rezepte bekommen ein Foto, und das Entsperren geht ohne PIN-Tippen.

## Ziele

1. **Sicherung von Hand** (Einstellungen → Sicherung): eine Datei `LifeOS-Sicherung-JJJJ-MM-TT.lifeos` mit allen Tabellen, allen Dateien (Rezeptbilder, eigene Töne) und der Schema-Version. Backup-Passwort mindestens 10 Zeichen, zweimal eingeben, nie gespeichert (Ausnahme Ziel 2). Speichern am PC über „Speichern unter“, am Handy über den Teilen-Dialog.
2. **Automatisch am PC (nur Windows):** Ordner wählen, Passwort einmal eingeben (liegt danach im Schlüsselspeicher des PCs). Ist die letzte automatische Sicherung älter als 7 Tage, wird beim Start und alle 6 Stunden eine neue geschrieben (`LifeOS-Sicherung-auto-JJJJ-MM-TT.lifeos`). Die 4 neuesten automatischen bleiben, ältere automatische werden gelöscht; andere Dateien im Ordner werden nie angefasst. Abschaltbar; Status „Letzte Sicherung …“ und Fehler in Klartext.
3. **Wiederherstellen:** auf der PIN-Einrichtung eines neuen Geräts („Aus Sicherung wiederherstellen“) und unter Einstellungen → Sicherung (Warnung: ersetzt alle Daten auf diesem Gerät). Danach bekommt das Gerät eine neue Geräte-ID, die Kopplungen und die Google-Anmeldung dieses Geräts werden verworfen, und die App beendet sich einmal. Beim nächsten Start gilt die PIN aus der Sicherung.
4. **Papierkorb** (Einstellungen → Papierkorb): alles mit Tombstone aus den letzten 30 Tagen, aus allen Fachtabellen. Einträge, die dasselbe Gerät innerhalb von 3 Sekunden gelöscht hat, bilden eine Gruppe („Projekt „Umzug“ und 4 weitere“). Wiederherstellen belebt die ganze Gruppe als normale synchronisierte Änderung.
5. **Rezeptbild:** ein Foto pro Rezept; am Handy Kamera oder Galerie, am PC Datei. Verkleinert auf höchstens 1600 px an der längsten Seite, JPEG Qualität 85, Ausrichtung aus EXIF übernommen. Gespeichert als Datei, verschlüsselt mit einem Datei-Schlüssel aus dem Schlüsselspeicher (AES-256-GCM), per LAN wie Töne übertragen. Vorschaubild in der Rezeptliste, groß im Rezept, Ändern und Entfernen im Editor.
6. **Biometrie:** Schalter je Gerät („Mit Fingerabdruck entsperren“ am Handy, „Mit Windows Hello entsperren“ am PC), anfangs aus; Einschalten verlangt eine erfolgreiche Prüfung. Die Sperrseite bietet den Knopf und fragt beim Öffnen einmal automatisch. Die PIN bleibt immer möglich.

## Nicht-Ziele

Automatische Sicherung am Handy, Sicherung in eine Cloud durch LifeOS, Papierkorb endgültig leeren, mehrere Bilder pro Rezept, Löschen nicht mehr benutzter Bilddateien, Biometrie ersetzt den Wiederherstellungscode, tägliche lokale Schnappschüsse (Architektur 4, später).

## Anti-Ziele

- Ohne Passwort darf aus einer Sicherungsdatei nichts lesbar sein, auch keine Metadaten außer Format, Erstellungszeit und Schema-Version.
- Eine falsche oder beschädigte Datei darf nie Daten auf dem Gerät verändern.
- Die automatische Sicherung löscht nur ihre eigenen Dateien.

## Format der Sicherung (Version 1)

`LIFEOS-BACKUP\n` · eine Kopfzeile JSON (`format`, `created`, `app`, `schema`, `kdf {alg: argon2id, memory KiB, iterations, parallelism, salt}`, `cipher: xchacha20-poly1305`, `nonce`) + `\n` · danach Chiffrat mit 16-Byte-MAC. Zusätzliche Daten (AAD) = die Kopfzeile, damit sie nicht verändert werden kann. Klartext = gzip eines Containers aus Einträgen `[Namenslänge u16][Name UTF-8][Länge u32][Bytes]`: `db.json` (alle Tabellen als Zeilen), `files/<hash>.<endung>` (Klartext der Dateien). Argon2id 32 MiB, 3 Durchläufe (in Tests kleiner), in einem eigenen Isolate. Wiederherstellung nur, wenn `schema` ≤ aktuelle Schema-Version; fehlende Spalten bekommen Standardwerte, unbekannte Spalten werden ignoriert.

## Daten (Schema 11)

`recipes.image_hash` (Text, leer = kein Bild), Feldgruppe `image`. Bilddateien als `blobs`-Zeile mit `kind = 'image'`, Endung `jpg`.

Gerätebezogen (`local_meta`): `backup.last` (ms), `backup.auto_folder`, `backup.auto_last`, `backup.auto_error`, `security.biometric`. Schlüsselspeicher: Datei-Schlüssel, Passwort der automatischen Sicherung.

## Module

- `lifeos_persistence`: `DatabaseSnapshot` (alle Tabellen exportieren/importieren), `BlobStore` mit optionaler Verschlüsselung für Bildendungen.
- `lifeos_security`: Backup-Format, `BackupService`, Datei-Schlüssel, Biometrie-Port, Entsperren per Biometrie im `AppLockController`.
- `lifeos_sync`: `TrashRepository`.
- `lifeos_kitchen`: Bild am Rezept, Port für die Bildauswahl.
- App: `local_auth`, `image_picker`, `image`, `share_plus`; Seiten Sicherung und Papierkorb; Planer für die automatische Sicherung; Android `FlutterFragmentActivity` und `USE_BIOMETRIC`.

## Tests

Format (Rundreise, falsches Passwort, veränderte Kopfzeile, abgeschnittene Datei, neueres Schema), Snapshot (alle Tabellen, ältere Sicherung ohne neue Spalte), Wiederherstellung (neue Geräte-ID, Kopplungen weg, Dateien da), automatische Sicherung (fällig/nicht fällig, behält 4, fremde Dateien bleiben), Papierkorb (30 Tage, Gruppierung, Wiederherstellen auf zweitem Gerät sichtbar), verschlüsselte Bilddateien (Inhalt auf der Platte nicht im Klartext, Übertragung prüft den Klartext-Hash), Rezeptbild setzen/entfernen, Biometrie (Entsperren, Schalter nur nach Prüfung), Migration 10 → 11.
