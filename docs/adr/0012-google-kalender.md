# ADR-0012: Google Kalender (Welle H)

Status: angenommen · 02.12.2026 · Details: `docs/superpowers/specs/2026-12-02-google-kalender-design.md`

## Entscheidungen

- **Anmeldung überall per System-Browser** mit Weiterleitung an `127.0.0.1` und PKCE, ein OAuth-Client vom Typ „Desktop-App“ für PC und Handy. Abweichung von Architektur Abschnitt 8 (dort: google_sign_in am Handy) auf Wunsch des Nutzers: Die Android-Kontoauswahl bräuchte einen festen Signaturschlüssel und drei Clients. Google erlaubt Loopback nur für Desktop-Clients; deshalb ist dieser Client-Typ Pflicht.
- **Zugangsdaten synchronisiert, Tokens nie:** Client-ID und -Secret liegen in `google_config` (laut Google kein Geheimnis bei installierten Apps). Das Refresh-Token liegt nur im Schlüsselspeicher des Geräts.
- **Pro Termin wählbar** über `calendar_events.calendar_id`. Neue Termine bekommen den Standard-Kalender. Der Kalender kennt Google nur über Provider (Kalenderquellen, Standard, Abgleich-Knopf).
- **Keine Duplikate über abgeleitete IDs:** Lokal → Google base32hex der lokalen ID (umkehrbar, damit ein Gerät, das die Verknüpfung noch nicht per LAN hat, den Termin erkennt); Google → lokal UUIDv5 aus Kalender- und Event-ID. 409 beim Anlegen wird übernommen.
- **Drei-Wege-Abgleich je Feldgruppe** gegen den zuletzt abgeglichenen Google-Stand (`google_links.base`, synchronisiert). Lokale Änderungen werden gegen die lokale Form dieses Stands verglichen, damit verlustbehaftete Umrechnungen (HTML-Beschreibungen, COUNT → UNTIL) keine Endlosschleife auslösen. Beide Seiten geändert: spätere Änderung gewinnt, die andere wird Konflikt mit der Kennung `google:` (Beschriftung „Google-Version“).
- **Löschen gewinnt**, in beide Richtungen.
- **Ausnahmen von Serien** bleiben im LifeOS-Modell „ausgelassener Tag + eigener Termin“. Für Tage mit Google-Ausnahme geht kein EXDATE an Google.
- **Komplexe Regeln** bleiben als RRULE-Text erhalten und werden mit dem Paket `rrule` angezeigt; in LifeOS nur lesbar.
- **Abruf mit Sync-Token je Gerät** (`local_meta`), gebunden an den Einschaltzeitpunkt des Kalenders, damit erneutes Einschalten alles neu holt. Hochladen nur per PATCH der eigenen Felder mit `If-Match`.
- **Abwählen und Trennen löschen nie bei Google.** Trennen gilt für alle Geräte.

## Folgen

- Schema 10. Beide Geräte müssen auf 0.10.0.
- Abgleich nur bei geöffneter App (Start, alle 15 Minuten, Zurückkehren, Knopf). Hintergrund folgt mit 0.13.0.
- Ohne Google-Prüfung ist die App „nicht überprüft“ und auf 100 Nutzer begrenzt; für den Eigengebrauch ausreichend. Im Status „Testing“ laufen Anmeldungen nach 7 Tagen ab.
