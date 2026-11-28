# ADR-0009: Wecker und Dateiübertragung (Welle E)

Status: angenommen · 28.11.2026 · Details: `docs/superpowers/specs/2026-11-28-wecker-design.md`

## Entscheidungen

- **Neues Modul `lifeos_alarms` ohne Plugins.** Die App setzt die Plattformteile über Provider (Geräteauswahl, Probehören, Dateiauswahl, „klingelt gerade“, Aus/Schlummern/Wach).
- **Android klingelt über das Paket `alarm`** (AlarmManager, Vordergrunddienst, Vollbild-Meldung). Die App plant alle Termine der nächsten 8 Tage vor, damit Wiederholungen auch ohne Öffnen der App klingeln.
- **Windows klingelt in der laufenden App**: Zeitgeber, Windows-Meldung, Ton über `audioplayers`. Ohne laufende App kein Wecker.
- **Lichtwecken** ist ein eigener, stiller Vorab-Termin mit Vollbild-Meldung. Die Ansicht wird in Flutter heller, `screen_brightness` hebt die App-Helligkeit, `wakelock_plus` hält den Bildschirm an.
- **Einmalige Wecker bekommen beim Speichern ihren Tag** (`once_date`). Danach klingeln sie auf keinem Gerät wieder, ohne dass jemand sie abschalten muss. Anschalten plant neu.
- **Geräteauswahl als Ausnahmeliste**: Nicht genannte Geräte klingeln, auch neu gekoppelte.
- **Dateien im `BlobStore`**, benannt nach SHA-256 plus Endung, unverschlüsselt im privaten App-Ordner (vom Nutzer bestätigt): Der Android-Wecker muss die Datei direkt abspielen, Töne sind nicht persönlich. Rezeptbilder bekommen später eine verschlüsselte Ablage.
- **Übertragung über `/file`** im vorhandenen verschlüsselten Sync, nach dem Abholen der Änderungen. Nur Dateien mit Datensatz werden herausgegeben, jede Datei wird am Hash geprüft. Fehler beim Datei-Holen lassen den Datenabgleich gelten.
- **Fehlt ein eigener Ton noch, klingelt der Systemton** (Windows: Glocke).
- **Termin-Erinnerungen löschen beim Neuplanen nur ihre eigenen Meldungen**, nicht die der Wecker.

## Folgen

- Schema 7. Beide Geräte müssen auf 0.7.0.
- Mitgelieferte Töne sind selbst erzeugt (`assets/tones/`, Python-Skript im Verlauf von Welle E).
- iOS ist weiterhin nicht gebaut; AlarmKit kommt mit dem iOS-Build.
