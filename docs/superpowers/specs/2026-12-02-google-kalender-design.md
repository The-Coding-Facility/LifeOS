# Welle H: Google Kalender – Design

Status: freigegeben am 02.12.2026 („Passt, leg los“) · Version 0.10.0

## Absicht

Termine aus Google Kalender sollen in LifeOS erscheinen, und LifeOS-Termine sollen bei Google landen, ohne doppelte Einträge und ohne Server. Grundlage ist Abschnitt 8 der Architektur. Google wird wie ein gelegentlich erreichbares Gerät behandelt.

## Entscheidungen des Nutzers

- **Anmeldung auf allen Geräten über den Browser** (System-Browser, Weiterleitung an `http://127.0.0.1:<zufälliger Port>`, PKCE S256) mit **einem** OAuth-Client vom Typ „Desktop-App“. Auch am Handy, daher keine Abhängigkeit vom Signaturschlüssel der APK. Google erlaubt die Loopback-Weiterleitung nur für Desktop-Clients; das ist hier der Client-Typ.
- **Pro Termin wählbar, was zu Google geht:** Feld „Kalender“ im Termin: „LifeOS“ (nur eigene Geräte) oder ein beschreibbarer, ausgewählter Google-Kalender. Neue Termine bekommen den Standard-Kalender aus den Google-Einstellungen. Beim ersten Verbinden fragt die App einmal, ob bisherige LifeOS-Termine in den Standard-Kalender übernommen werden.

## Ziele

1. **Einrichten** (Einstellungen → „Google Kalender“): Client-ID und Client-Secret eintragen (synchronisiert, kein Geheimnis im eigentlichen Sinn, siehe Architektur 8). „Mit Google anmelden“ auf jedem Gerät. Tokens nur im Schlüsselspeicher des Geräts, nie synchronisiert.
2. **Kalenderauswahl:** Liste der Google-Kalender (Name, Farbe, nur lesbar ja/nein). Schalter „In LifeOS anzeigen“ je Kalender (synchronisiert). Der Hauptkalender ist anfangs an, alle anderen aus. Abwählen entfernt dessen Termine aus LifeOS (nicht bei Google). Nur-Lese-Kalender werden nur importiert.
3. **Abgleich in beide Richtungen** für Titel, Beschreibung, Ort, Zeit (inkl. ganztägig), Wiederholung, Ausnahmen, Löschen. Auslöser: App-Start, alle 15 Minuten bei offener App, Zurückkehren in die App, Knopf „Mit Google abgleichen“.
4. **Keine Duplikate:** Lokal → Google: Event-ID = base32hex der lokalen ID (Kleinbuchstaben a–v, 0–9). Google → lokal: lokale ID = `Ids.deterministic('google_event', '<kalender-id>|<event-id>')`. 409 beim Anlegen = gibt es schon → übernehmen.
5. **Gleichzeitige Änderungen:** Drei-Wege-Abgleich je Feldgruppe gegen den zuletzt abgeglichenen Stand. Ändert nur eine Seite, gewinnt sie. Ändern beide Seiten dieselbe Gruppe unterschiedlich, gewinnt die spätere Änderung (lokal: HLC der Gruppe; Google: `updated`). Die unterlegene Fassung wird als Konflikt gespeichert und erscheint unter „Konflikte“ mit den Beschriftungen „Google-Version“ bzw. „LifeOS-Version“.
6. **Löschen gewinnt:** Wird ein Termin auf einer Seite gelöscht, wird er auf der anderen gelöscht, auch wenn er dort geändert wurde.
7. **Trennen:** Token bei Google widerrufen und löschen. Abfrage: Google-Termine als lokale LifeOS-Termine behalten oder aus LifeOS entfernen (bei Google bleibt alles). Trennen gilt für alle Geräte (synchronisierter Schalter); andere Geräte löschen ihr Token, wenn sie das sehen.
8. **Status:** letzter Abgleich, letzter Fehler in Klartext (z. B. „Anmeldung abgelaufen – bitte neu anmelden“, „Keine Internetverbindung“).

## Nicht-Ziele

iPhone (1.0.0), Abgleich im Hintergrund bei geschlossener App (0.13.0), Push-Benachrichtigungen von Google, Teilnehmer/Einladungen/Anhänge/Videokonferenzen (bleiben bei Google unverändert, weil nur eigene Felder per PATCH geschrieben werden), Google-Erinnerungen, Tags/Projekt/Training in Googles Zusatzfeldern, Regeln „Tag X → Kalender Y“, eigene Farben je Termin.

## Anti-Ziele

- Kein Netzwerkzugriff zu Google und kein gespeichertes Token, solange Google nicht eingerichtet und angemeldet ist.
- Ein Fehler bei Google darf weder den LAN-Sync noch den Kalender stören.
- Nie Termine bei Google löschen, die der Nutzer nicht in LifeOS gelöscht oder verschoben hat (insbesondere nicht beim Trennen oder Abwählen).

## Fachliche Regeln

- **Ganztägig:** Google-Ende ist exklusiv (`end.date` = Tag nach dem letzten Tag), genau wie das lokale `end_at` (UTC-Mitternacht nach dem letzten Tag). Umrechnung über Datumsstrings, nie über Zeitzonen.
- **Zeit mit Uhrzeit:** lokal UTC-Millisekunden. Zu Google als RFC 3339 in UTC plus `timeZone` = Zeitzone des Google-Kalenders (aus der Kalenderliste). Serien laufen damit in der Kalenderzone weiter; bei gleicher Zone von Gerät und Kalender wie in LifeOS.
- **Wiederholung:** RRULE mit FREQ DAILY/WEEKLY/MONTHLY/YEARLY, INTERVAL, BYDAY ohne Zahlen nur bei WEEKLY, UNTIL, COUNT (wird über die eigene Expansion in UNTIL umgerechnet), BYMONTHDAY = Starttag, BYMONTH = Startmonat, WKST egal bei INTERVAL 1 → bearbeitbare LifeOS-Wiederholung. Alles andere ist eine **komplexe Wiederholung**: Regeltext bleibt unverändert gespeichert, wird mit dem Paket `rrule` korrekt angezeigt, ist in LifeOS nur lesbar („in Google bearbeiten“). EXDATE ↔ `exdates`. RDATE/EXRULE bleiben als Text erhalten.
- **Ausnahmen:** Bei Google geänderte Einzeltermine einer Serie werden in LifeOS zu eigenen Terminen, und die Serie lässt den Tag aus (wie „nur dieser Termin“ in LifeOS). Bei Google abgesagte Einzeltermine werden zu ausgelassenen Tagen. Lokal „nur dieser Termin“ wird zu EXDATE in der Serie und einem eigenen Google-Termin. Für Tage mit einer Google-Ausnahme wird kein EXDATE an Google geschickt.
- **Beschreibung:** Googles HTML wird beim Import zu Text (Zeilenumbrüche erhalten, Tags entfernt, Entities aufgelöst). Lokal geänderte Beschreibungen gehen als Text zurück.
- **Kalender wechseln:** Termin bei Google im alten Kalender löschen, im neuen anlegen. Auf „LifeOS“ wechseln = bei Google löschen.

## Daten (Schema 10)

- `calendar_events.calendar_id` (Text, leer = LifeOS). Feldgruppe `calendar`.
- `google_config` (eine Zeile, ID `google`): client_id, client_secret (Gruppe `client`), default_calendar_id (Gruppe `defaults`), enabled (Gruppe `state`), upload_asked (Gruppe `upload`).
- `google_calendars` (ID = Google-Kalender-ID): name, color, access_role, time_zone, is_primary (Gruppe `info`); selected, selected_since (Gruppe `selected`).
- `google_links` (ID = lokale Termin-ID): calendar_id, google_id, etag, base (JSON des zuletzt abgeglichenen Google-Stands je Gruppe), series_google_id, original_date, updated (Gruppe `link`).
- Gerätebezogen (`local_meta`, nie synchronisiert): Sync-Token je Kalender samt `selected_since`, letzter Abgleich, letzter Fehler. Tokens im Schlüsselspeicher.

## Ablauf eines Abgleichs (je Gerät)

1. Nur wenn eingerichtet, `enabled` und angemeldet; sonst nichts tun. Läuft schon einer, wird keiner gestartet.
2. Kalenderliste holen und `google_calendars` aktualisieren.
3. Je ausgewähltem Kalender Änderungen holen (`events.list`, `showDeleted`, mit Sync-Token; 410 → Token verwerfen, voll neu). Erst Haupttermine, dann Ausnahmen.
4. Lokale Änderungen hochladen: neue verknüpfbare Termine anlegen, geänderte per PATCH mit `If-Match` (412 → Google-Fassung holen, Drei-Wege-Abgleich, einmal neu versuchen), gelöschte und verschobene löschen.
5. Status speichern. 401 → Token erneuern und einmal wiederholen; `invalid_grant` → „Anmeldung abgelaufen“.

## Module

Neues Paket `lifeos_google_calendar` (Anmeldung, API-Client, Umrechnung, Drei-Wege-Abgleich, Speicher, Abgleich, Einstellungsseite). Der Kalender kennt Google nicht: Er bekommt Kalenderquellen (Name, Farbe, beschreibbar) und den Standard-Kalender über Provider, die die App überschreibt. Die App liefert Browser-Start (`url_launcher`), HTTP (`dart:io`) und Token-Speicher (`flutter_secure_storage`).

## Den Bauenden überlassen

Aufbau der Einstellungsseite im Detail, Seitengrößen der API-Abfragen, Formulierungen der Fehlermeldungen, interne Klassennamen.

## Tests

Umrechnung (ganztägig, Zeiten, RRULE einfach/komplex/COUNT, EXDATE, HTML), Event-IDs, Drei-Wege-Abgleich (nur lokal, nur Google, beide gleich, beide verschieden mit späterem Gewinner, Löschen gewinnt), Abgleich gegen einen Fake-Google-Server (Erstimport, inkrementell, 410, 409, 412, 401-Erneuern, Ausnahmen, abgesagte Einzeltermine, Kalenderwechsel, Abwählen, Trennen mit Behalten/Entfernen, zwei Geräte ohne Duplikate über LAN-Sync), Anmeldung (URL mit PKCE, Loopback-Empfang, Token-Tausch, Erneuern, Widerruf), Kalender (komplexe Wiederholung expandiert, Kalenderfeld, Nur-Lesen), Migration 9 → 10.
