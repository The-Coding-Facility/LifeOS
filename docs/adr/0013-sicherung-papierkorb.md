# ADR-0013: Sicherung, Papierkorb, Rezeptfotos, Biometrie (Welle I)

Status: angenommen · 03.12.2026 · Details: `docs/superpowers/specs/2026-12-03-sicherung-papierkorb-design.md`

## Entscheidungen

- **Logische Sicherung statt Datei-Kopie:** Alle Tabellen als JSON plus alle Dateien, gzip, dann Argon2id (32 MiB, 3 Durchläufe) und XChaCha20-Poly1305 aus dem Paket `cryptography`; die Kopfzeile ist zusätzliche authentifizierte Information. So wandert kein Datenbankschlüssel mit, und eine ältere Sicherung passt in ein neueres Schema (fehlende Spalten bekommen Standardwerte). Neuere Sicherungen werden abgelehnt. Abweichung von Architektur Abschnitt 4 (libsodium): `cryptography` ist schon im Projekt und bietet dieselben Verfahren.
- **Nach dem Wiederherstellen** werden Geräte-ID, Verbund, Kopplungen, Google-Status, Biometrie- und Auto-Sicherungs-Einstellungen dieses Geräts verworfen, und die App beendet sich. Grund wie in Architektur Abschnitt 4: Die alte laufende Nummer liegt hinter dem, was andere Geräte kennen.
- **Automatische Sicherung nur am PC**, wöchentlich in einen gewählten Ordner, 4 Generationen, nur eigene Dateien werden gelöscht. Das Passwort liegt im Schlüsselspeicher des PCs, in dem auch der DB-Schlüssel liegt; das schafft kein neues Risiko.
- **Papierkorb generisch** über die Entity-Schemas des Syncs: Tombstones der letzten 30 Tage, Gruppen je löschendem Gerät mit höchstens 3 Sekunden Abstand. Wiederherstellen ist ein `revive` mit allen Feldgruppen und damit eine normale synchronisierte Änderung. Endgültiges Leeren gibt es nicht; Tombstones bleiben für den Sync.
- **Bilder verschlüsselt** mit einem Datei-Schlüssel je Gerät (AES-256-GCM, Schlüsselspeicher). Der Hash gilt für den Klartext; übertragen wird der Klartext über die verschlüsselte Verbindung, das Empfängergerät verschlüsselt mit eigenem Schlüssel. Töne bleiben unverschlüsselt (ADR-0009). Fotos werden in der App auf 1600 px und JPEG 85 verkleinert.
- **Foto im Rezept** wird auf der Rezeptseite gesetzt, nicht im Editor, damit es nur für gespeicherte Rezepte entsteht.
- **Biometrie** nur als Komfort für die App-Sperre (`local_auth`), je Gerät, Einschalten nach erfolgreicher Prüfung. Android braucht dafür `FlutterFragmentActivity` und `USE_BIOMETRIC` (in `tool/prepare.ps1`). Das AppCompat-Theme für Android 8 wird nicht gesetzt; Mindestversion ist Android 8.0, auf diesen Geräten kann der Biometrie-Dialog abstürzen.

## Folgen

- Schema 11. Beide Geräte müssen auf 0.11.0.
- Große Sicherungen liegen beim Erstellen und Einspielen einmal komplett im Speicher.
- Nicht mehr benutzte Bilddateien werden nicht gelöscht.
