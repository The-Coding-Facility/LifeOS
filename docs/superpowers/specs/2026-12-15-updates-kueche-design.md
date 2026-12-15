# Welle K: Updates ohne Datenverlust, Küche – Design

Status: freigegeben am 15.12.2026 („Alles direkt im Rezept“, „Sehen, eintippen, ändern“, „Knopf in den Einstellungen“, „Erzeug ihn mir“) · Version 0.13.0

## Absicht

Auf Handy und PC stecken inzwischen wichtige Daten. Neue Versionen müssen sich installieren lassen, ohne dass etwas verloren geht, und am besten direkt aus der App. In der Küche sollen Zutaten im Rezept bearbeitbar sein und die Einkaufsliste soll Mengen zeigen.

## Ziele

1. **Feste Android-Signatur:** Mit den Secrets `LIFEOS_KEYSTORE_BASE64`/`LIFEOS_KEYSTORE_PASSWORD` signiert die CI die APK fest (Schlüssel erzeugt und dem Nutzer übergeben, nicht im Repository). Der Build merkt sich das (`--dart-define=LIFEOS_SIGNED=true`).
2. **Releases:** Jeder Lauf auf `main` (und jeder Tag `v*`) veröffentlicht die Version als GitHub-Release `v<Version>` mit Installer und – nur wenn fest signiert – APK, Text aus `docs/releases/<Version>.md`. Gleiche Version erneut = Dateien werden ersetzt.
3. **Updater:** Einstellungen → „Nach Updates suchen“. Fragt nur auf Knopfdruck `api.github.com/repos/The-Coding-Facility/LifeOS/releases/latest` (ohne Konto). Ist eine neuere Version da: Hinweistext, dann
   - vorher Sicherung (Standard an): am PC mit eingeschalteter automatischer Sicherung still in deren Ordner, sonst über den bekannten Dialog (Passwort, Speicherort); Abbruch → Rückfrage „ohne Sicherung weiter?“,
   - Download mit Fortschritt, Prüfung von Größe und SHA-256 (wenn GitHub ihn liefert),
   - PC: Installer still starten (`/SILENT /SP- /SUPPRESSMSGBOXES /NOCANCEL /CLOSEAPPLICATIONS`); Windows fragt nach Admin-Rechten, der Installer schließt LifeOS und startet es danach neu. Daten bleiben (liegen außerhalb des Programmordners).
   - Handy: Android-Installationsdialog öffnen (beim ersten Mal „Apps aus dieser Quelle zulassen“).
   - Handy mit Debug-Signatur: statt Installation der Hinweis auf den einmaligen Umzug (Sicherung → deinstallieren → neu installieren → „Aus Sicherung wiederherstellen“) mit Knopf zur Sicherung und zur Release-Seite.
4. **Rezepte:** Im Rezept-Editor eine Zutat antippen → „Zutat bearbeiten“ (Name, Einheit, Nährwerte; gilt für alle Rezepte) oder „Gegen andere Zutat tauschen“ (Menge bleibt). In der Rezeptansicht eine Zutat antippen → Menge ändern, Zutat bearbeiten oder entfernen.
5. **Einkaufsliste:** Menge rechts gut lesbar; ab 1000 g/ml als kg/l. Eingabe erkennt „2 l Milch“, „Milch 500 g“, „3 Äpfel“, „1,5 kg Mehl“ (g, kg, ml, l, Stück/Stk/x; Zahl ohne Einheit = Stück). Lange drücken oder Stift → Name, Menge, Einheit ändern. Antippen hakt weiter ab.

## Nicht-Ziele

Automatisches Suchen nach Updates; Updates über das WLAN von Gerät zu Gerät; freie Einheiten wie „Dose“ (bleiben Teil des Namens, Zahl gilt als Stück); iOS.

## Anti-Ziele

- Kein Update darf ohne Rückfrage Daten löschen; nichts lädt im Hintergrund.
- Die App spricht mit GitHub nur nach Knopfdruck.
- Eine Debug-APK darf nie als Release erscheinen (sonst scheitert das Drüberinstallieren).
- Der Schlüssel liegt nie im Repository.

## Ansätze

- **Releases + Knopf (gewählt):** öffentlich, ohne Konto, Dateien bleiben dauerhaft.
- Artefakte: brauchen Login und verfallen nach 90 Tagen; abgelehnt.
- Update vom PC an das Handy über das WLAN: ohne Internet am Handy, aber viel Aufwand; später möglich.

## Dem Bauenden überlassen

Texte, Layout der Dialoge, Fortschrittsanzeige.
