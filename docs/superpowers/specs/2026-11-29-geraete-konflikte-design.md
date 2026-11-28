# Welle F: Geräte finden und Konflikte – Design

Status: freigegeben am 29.11.2026 („Passt, leg los“) · Version 0.8.0

## Absicht

Zwei Geräte sollen sich im Alltag ohne Eintippen von IP-Adressen finden und koppeln lassen, und gleichzeitige Änderungen sollen sichtbar und auflösbar sein.

## Ziele

- **Finden (mDNS, `_lifeos._tcp`, Paket `bonsoir`):** Jedes Gerät meldet sich im WLAN an. TXT-Eintrag: `v` (Protokoll), `h` (16 Hex-Zeichen aus SHA-256 von Bestands-ID und Geräte-ID, nur nach dem ersten Koppeln), während einer offenen Kopplung zusätzlich `p=1` und `n` (Gerätename). Dienstname zufällig je App-Start, nie der Gerätename.
- Gekoppelte Geräte erkennen sich am Hash und übernehmen eine neue Adresse automatisch.
- **Koppeln per QR-Code:** Das anbietende Gerät zeigt `lifeos://koppeln?c=<Code>&p=<Port>&a=<IP1,IP2>&n=<Name>`. Android scannt mit `mobile_scanner` und probiert die Adressen der Reihe nach.
- **Ohne Kamera:** Liste „Geräte in der Nähe“ (nur Geräte mit offener Kopplung), Gerät wählen, Code abtippen.
- Manuelle Adresse bleibt als Rückfallweg.
- **Konfliktübersicht:** offene Konflikte mit Art und Titel des Eintrags, Feldgruppe, aktueller und anderer Version. „Andere Version übernehmen“ schreibt die andere Version als neue Änderung; „Aktuelle behalten“ ändert nichts. Die Entscheidung wird als synchronisierter Datensatz (`conflict_decisions`, ID = Konflikt-ID) gespeichert, damit der Konflikt auf allen Geräten verschwindet.
- Einstieg: Einstellungen/Geräte und Sync-Symbol (bei Konflikten).

## Nicht-Ziele

6-stelliger Zahlenvergleich, Gerätezertifikate, Widerruf (alle 0.12.0).

## Anti-Ziele

Fremde Geräte im WLAN sehen keine Namen außer während einer offenen Kopplung. Ein Fehler beim Finden darf den Sync nicht stören.

## Entscheidungen

| Frage | Wahl |
| --- | --- |
| mDNS-Paket | `bonsoir` ^7.1.5 (Android NSD, Windows DNS-SD) |
| QR | `qr_flutter` zum Anzeigen, `mobile_scanner` nur Android zum Scannen |
| Entscheidung synchronisieren | eigene Tabelle `conflict_decisions` statt Änderung an `sync_conflicts` (die ist lokal) |
| Konfliktanzeige | generisch über die EntitySchemas, Beschriftungen je Tabelle und Feldgruppe |

## Daten

Schema 8: `conflict_decisions` (id, choice `mine`|`theirs`).

## Tests

QR kodieren/lesen, Hash, Kandidaten aus Anmeldungen, Adresse eines gekoppelten Geräts wird übernommen, eigene Anmeldung ignoriert, `joinWithAny` nimmt die erste erreichbare Adresse, Konflikt übernehmen/behalten über zwei Geräte, Zählung ohne entschiedene Konflikte, Migration 7 → 8.
