# ADR-0015: Updates aus der App über GitHub-Releases (Welle K)

Status: angenommen · 15.12.2026 · Details: `docs/superpowers/specs/2026-12-15-updates-kueche-design.md`

## Kontext

Auf Handy und PC liegen echte Daten. Die APK hatte bisher eine Debug-Signatur, die sich bei jedem Bau ändert: Ein Update ging nur nach Deinstallieren, und damit waren die Daten am Handy weg. Artefakte der CI brauchen ein GitHub-Login und verfallen nach 90 Tagen.

## Entscheidungen

- **Fester Schlüssel** für die APK über zwei Repository-Secrets. Der Schlüssel liegt nie im (öffentlichen) Repository. Der Build kennzeichnet fest signierte APKs mit `LIFEOS_SIGNED=true`.
- **Releases statt nur Artefakte:** Jeder Lauf auf `main` veröffentlicht `v<Version>` mit Installer und, nur wenn fest signiert, APK. So kann keine APK mit Testschlüssel als Update angeboten werden.
- **Suchen nur auf Knopfdruck** (`releases/latest` bei api.github.com, ohne Konto). Kein Hintergrundabruf, keine Telemetrie.
- **Prüfen vor dem Installieren:** Größe und, wenn GitHub sie liefert, SHA-256. Halbe Dateien werden gelöscht. Am Handy prüft Android zusätzlich die Signatur.
- **Vorher sichern:** am PC still über die automatische Sicherung, sonst über den bekannten Dialog. Ohne Sicherung nur nach Rückfrage.
- **PC:** Installer still mit Admin-Abfrage; er schließt LifeOS (Restart Manager) und startet es danach neu (`Check: WizardSilent`). Daten liegen außerhalb des Programmordners und bleiben.
- **Handy:** Android-Installationsdialog über `open_filex`; `REQUEST_INSTALL_PACKAGES` ist nötig, beim ersten Mal muss man „Apps aus dieser Quelle“ erlauben.

## Folgen

- Einmaliger Umzug am Handy (Sicherung → deinstallieren → neu → wiederherstellen).
- Neue Abhängigkeiten: `open_filex`, `crypto`.
- Geht der Schlüssel verloren, braucht jedes Handy wieder einen Umzug.
