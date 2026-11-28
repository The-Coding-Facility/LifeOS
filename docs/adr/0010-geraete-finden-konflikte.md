# ADR-0010: Geräte finden, QR-Kopplung, Konfliktübersicht (Welle F)

Status: angenommen · 29.11.2026 · Details: `docs/superpowers/specs/2026-11-29-geraete-konflikte-design.md`

## Entscheidungen

- **mDNS mit `bonsoir`** (Android NSD, Windows DNS-SD), Dienst `_lifeos._tcp`. Der Dienstname ist je App-Start zufällig. Im TXT-Eintrag stehen Protokollversion und eine 16-stellige Kennung aus SHA-256 von Bestands-ID und Geräte-ID. Nur Geräte desselben Bestands können sie zuordnen. Den Gerätenamen gibt es nur, solange eine Kopplung offen ist.
- **Gekoppelte Geräte übernehmen neue Adressen** aus der Anmeldung automatisch. Nur private IPv4-Adressen werden genutzt.
- **QR-Code** (`qr_flutter`) enthält `lifeos://koppeln?c=…&p=…&a=…&n=…`. Android scannt mit `mobile_scanner` und probiert die Adressen der Reihe nach (`joinWithAny`). Der Kopplungsschutz bleibt der 16-stellige Code (80 Bit).
- **Ohne Kamera** wählt man ein Gerät aus „Geräte in der Nähe“ und tippt den Code. Der 6-stellige Zahlenvergleich braucht einen Schlüsselaustausch und kommt mit den Gerätezertifikaten (0.12.0).
- **Konfliktentscheidungen als synchronisierter Datensatz** (`conflict_decisions`, ID = Konflikt-ID). „Andere übernehmen“ schreibt die andere Version als normale Änderung. Der Zähler und die Übersicht blenden entschiedene Konflikte aus, so verschwindet ein Konflikt auf allen Geräten.
- **Konfliktanzeige generisch** über die Entity-Schemas mit deutschen Namen je Tabelle und Feldgruppe.
- Die Release-Lint-Prüfung unter Android bleibt aus (ADR-0009).

## Folgen

- Schema 8. Beide Geräte müssen auf 0.8.0.
- Android fragt beim ersten Scannen nach der Kamera.
- Gäste-WLANs, Firmennetze und VPNs blockieren mDNS; dann bleibt die eingetippte Adresse.
