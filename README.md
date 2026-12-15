# LifeOS

Lokaler Lebensplaner für Windows, Android und iOS. Alle Daten bleiben auf deinen Geräten. Synchronisiert wird direkt über dein WLAN, ohne Server und ohne Cloud.

Die vollständige Architektur steht in [docs/architektur.md](docs/architektur.md).

## Stand: Version 0.13.0 – Updates aus der App, Küche mit Mengen

**Drin**

- Verschlüsselte Datenbank, Änderungsprotokoll mit Hybrid Logical Clock
- App-Sperre: PIN, Sperre nach 10 Minuten, Wiederherstellungscode
- Module **Aufgaben** und **Notizen**, Übersicht mit Sync-Symbol
- **Kalender:** Monat, Woche, Tag; Termine per langem Drücken verschieben; Tags mit Farbe und Filter; Wiederholungen; Erinnerung je Termin mit Auswahl der Geräte
- **Finanzen:** Einnahmen und Ausgaben, Kontostand mit Verlauf (30/365 Tage), Monatsbalken, Daueraufträge, Budgets je Tag mit Vergleich zum Vormonat, Sparziele, Jahresliste
- **Daily Report:** ein Bericht pro Tag (Erfolge, Gelerntes, Haken für Kalender/kcal/Wasser, Schlafzeiten, besondere Aktivitäten), Verlauf und Serie
- **Habits:** täglich oder an Wochentagen, Ansicht „Heute“ und Woche, Serie und Erfüllung der letzten 30 Tage
- **Projekte:** Unterpunkte mit Fortschritt in Prozent, Deadline, eigene Notizen und Termine
- **Notizen anheften:** an die Übersicht oder an ein Projekt
- **Küche:** Zutaten mit Nährwerten (einmal erfassen, danach Vorschläge), Rezepte mit berechneten kcal/Protein/Fett pro Portion, Tags und Suche; Einkaufsliste mit Einkaufswagen-Knopf, „Gekauft“ bucht die Ausgabe in den Finanzen
- **Lernen:** Lernbereiche mit Glossar, Karteikarten (Text oder Auswahl mit mehreren richtigen Antworten), eigenen Notizen und Ressourcen; Lernmodus (falsch beantwortete Karten zuerst), Prüfungen mit Zeitlimit und Bestehensgrenze, Statistik mit Trend und den am häufigsten falsch beantworteten Fragen. Bereiche lassen sich mit Projekten verknüpfen.
- **Sport:** Körperdaten pro Tag (Gewicht, Umfänge, Ruhepuls, Schlaf; Schlaf sonst aus dem Daily Report), Tracker für kcal/Protein/Fett/Wasser mit Tageszielen und Rezeptportionen aus der Küche, Übungskatalog, Trainingspläne mit Countdown, Ruhezeit und Ton beim Wechsel, Werte je Übung, Verläufe. Ein Kalendertermin kann einen Trainingsplan enthalten und ihn starten.
- **Wecker:** Wochentage oder einmalig, Systemton, drei mitgelieferte Töne oder eigene Dateien (MP3, WAV, OGG, M4A bis 15 MB, kommen per Sync auf alle Geräte), Lautstärke, langsam lauter, Vibration, Schlummern. Je Gerät „klingeln“, „nur Meldung“ oder „aus“. Lichtwecken: Die Weckansicht geht vorher an und wird langsam heller. Kachel „Nächster Wecker“.
- **Übersicht als Dashboard:** Kacheln im Raster (Handy 2, Tablet 3, PC 4 Spalten) in drei Größen: Klein, Breit, Groß. Ringe, Donut, Verläufe, Balken und ein Habit-Kalender, z. B. „Erledigte Aufgaben“, „Ausgaben nach Kategorie“, „Schlaf“, „Habit-Kalender“. Anpassen direkt auf der Übersicht (Stift): ziehen, Größe wechseln, ausblenden, hinzufügen; getrennt für Handy und PC und synchronisiert.
- **Updates aus der App:** Einstellungen → „Nach Updates suchen“. LifeOS fragt nur dann bei GitHub nach, sichert vorher, lädt die neue Version und startet die Installation. Die Daten bleiben erhalten (am Handy nur mit festem Schlüssel, siehe unten).
- **Küche:** Zutaten im Rezept antippen, um Menge, Name, Einheit oder Nährwerte zu ändern oder sie zu tauschen. Die Einkaufsliste zeigt Mengen gut sichtbar (ab 1000 g/ml in kg/l), erkennt „2 l Milch“ oder „Milch 500 g“ beim Eintippen, und Artikel lassen sich bearbeiten (Stift oder lange drücken).
- **Hell und Dunkel:** Einstellungen → Darstellung (System, Hell, Dunkel), dazu ein Sonne/Mond-Knopf auf der Übersicht. Gilt je Gerät.
- **Display aus** (Knopf mit durchgestrichenem Bildschirm auf der Übersicht und der Wecker-Seite): Der Bildschirm wird schwarz und so dunkel wie möglich, bleibt aber an, bis man ihn antippt oder ein Wecker mit Lichtwecken beginnt oder klingelt. Gedacht für ein Tablet im Schlafzimmer. Bei LCD-Bildschirmen glimmt die Hintergrundbeleuchtung leicht; das Tablet sollte am Ladekabel hängen.
- **Wochen-Essensplaner** (Küche → Wochenplan): Rezepte oder freie Texte auf Frühstück, Mittag, Abend und Snack, Nährwerte pro Tag, Zutaten der Woche mit einem Tipp auf die Einkaufsliste. Der Sport-Tracker übernimmt die geplanten Mahlzeiten eines Tages.
- **Sicherung:** Einstellungen → Sicherung. Eine verschlüsselte Datei (`.lifeos`) mit allen Daten, Rezeptfotos und eigenen Tönen, geschützt mit einem eigenen Backup-Passwort (mindestens 10 Zeichen, Argon2id + XChaCha20-Poly1305). Am PC über „Speichern unter“, am Handy über den Teilen-Dialog. Am PC auf Wunsch automatisch jede Woche in einen Ordner (die letzten 4 bleiben). Wiederherstellen auf einem neuen Gerät gleich bei der Einrichtung.
- **Papierkorb:** Gelöschtes der letzten 30 Tage zurückholen, auf allen Geräten. Was zusammen gelöscht wurde, kommt zusammen zurück.
- **Rezeptfotos:** ein Foto pro Rezept (Kamera, Galerie oder Datei), verkleinert, verschlüsselt gespeichert und per WLAN übertragen.
- **Entsperren per Fingerabdruck oder Windows Hello** (Schalter je Gerät, PIN bleibt möglich).
- **Google Kalender (abschaltbar):** Termine in beide Richtungen abgleichen, beim Öffnen, alle 15 Minuten und per Knopf. Kalender auswählen (Nur-Lese-Kalender wie Feiertage werden nur angezeigt), pro Termin wählen, ob er nur in LifeOS bleibt oder in welchen Google-Kalender er geht. Keine Duplikate, auch nicht von zwei Geräten. Gleichzeitige Änderungen landen als „Google-Version“ unter Konflikte. Tags, Projekte, Erinnerungen und Trainingspläne bleiben in LifeOS. Einrichtung siehe unten.
- **Geräte finden sich im WLAN von selbst** (mDNS). Kopplung per QR-Code (Handy scannt den Code am PC) oder über „Geräte in der Nähe“ plus Code. Ändert sich die IP-Adresse, findet LifeOS das Gerät wieder.
- **Konfliktübersicht:** Gleichzeitige Änderungen auf zwei Geräten vergleichen und „Andere übernehmen“ oder „Angezeigte behalten“. Die Entscheidung gilt auf allen Geräten.
- **Gerätekopplung per Code und Synchronisation im WLAN:** automatisch alle 30 Sekunden, 2 Sekunden nach jeder Änderung, beim Öffnen der App und auf Knopfdruck. Gleichzeitige Änderungen werden erkannt, die unterlegene Version wird aufbewahrt.
- Windows-Installer (.exe) mit Firewall-Freigabe, Android-App (.apk)

**Noch nicht drin**

- Zahlenvergleich beim Koppeln, Gerätezertifikate, echter Widerruf (siehe [ADR-0004](docs/adr/0004-sync-testversion.md))
- iOS-Build (braucht einen Mac oder Mac-Build-Dienst)

## Installationsdateien bekommen – ohne eigene Entwicklungsumgebung

Am einfachsten baut GitHub die Dateien für dich. Du brauchst nur ein kostenloses GitHub-Konto.

1. Auf github.com ein neues, **privates** Repository anlegen, z. B. `lifeos`.
2. Den Inhalt dieses Ordners hochladen. Entweder per „uploading an existing file“ im Browser (alle Dateien und Ordner hineinziehen, auch den versteckten Ordner `.github`) oder mit Git:
   ```powershell
   git init
   git add -A
   git commit -m "LifeOS 0.2.0"
   git branch -M main
   git remote add origin https://github.com/<dein-name>/lifeos.git
   git push -u origin main
   ```
3. Im Repository auf **Actions** klicken. Der Lauf „Build“ startet automatisch und dauert etwa 15 Minuten.
4. Lauf anklicken, unten unter **Artifacts** liegen:
   - `LifeOS-Windows-Installer` → enthält `LifeOS-Setup-0.13.0.exe`
   - `LifeOS-Android-APK` → enthält `LifeOS-0.13.0.apk`
5. Läuft der Build auf `main`, liegen beide Dateien zusätzlich unter **Releases** (rechts auf der Startseite des Repositorys), ohne Anmeldung und dauerhaft. Von dort holt sich auch der Updater in der App die neue Version. Die APK kommt nur ins Release, wenn sie mit dem festen Schlüssel signiert ist.

Schlägt ein Schritt fehl, kopiere die rote Fehlermeldung aus dem Lauf und schick sie an Claude.

## Installieren

**Windows**

1. `LifeOS-Setup-0.12.0.exe` starten. Windows SmartScreen warnt, weil die Datei nicht signiert ist: „Weitere Informationen“ → „Trotzdem ausführen“.
2. Der Installer fragt nach Admin-Rechten. Die braucht er nur für die Firewall-Freigabe der Synchronisation (nur aus dem eigenen Netz).

**Android**

1. `LifeOS-0.12.0.apk` aufs Handy kopieren (z. B. per USB, Mail an dich selbst oder Cloud-Ordner) und antippen.
2. Android fragt, ob die Quelle Apps installieren darf: erlauben.
3. Hinweis: Ohne hinterlegten Signaturschlüssel (siehe unten) ist jede neue Version mit einem anderen Testschlüssel signiert. Dann vor einem Update die alte Version deinstallieren. Deine Daten kommen danach per Sync vom PC zurück.

**Wecker**

- Handy: Der Wecker klingelt auch bei gesperrtem Bildschirm und geschlossener App. LifeOS plant immer die nächsten 8 Tage vor. Öffne die App also mindestens einmal pro Woche.
- Geht der Bildschirm beim Klingeln nicht an, erlaube in den Android-Einstellungen bei LifeOS „Vollbild-Benachrichtigungen“. Manche Hersteller (Samsung, Xiaomi, Huawei) wollen zusätzlich „Autostart“ oder „Ohne Akku-Einschränkung“.
- PC: Der Wecker klingelt, solange LifeOS läuft (minimiert reicht). Er holt das Fenster nicht selbst nach vorn.
- Eigene Töne liegen unverschlüsselt im privaten App-Ordner, damit der Android-Wecker sie abspielen kann.

**Erinnerungen**

- Handy: Beim ersten Termin mit Erinnerung fragt Android, ob LifeOS Benachrichtigungen zeigen darf. Erinnerungen kommen auch bei geschlossener App.
- PC: Erinnerungen erscheinen, solange LifeOS läuft (minimiert reicht).
- Ein Gerät erinnert nur an Termine, die es schon per Sync bekommen hat.
- Beide Geräte brauchen dieselbe App-Version, sonst synchronisieren sie nicht.

**Fester Android-Signaturschlüssel (einmalig)**

Damit sich neue Versionen einfach über die alte installieren lassen, braucht GitHub einen festen Schlüssel. Im Repository unter *Settings → Secrets and variables → Actions* zwei Secrets anlegen: `LIFEOS_KEYSTORE_BASE64` (der Schlüssel als Base64-Text) und `LIFEOS_KEYSTORE_PASSWORD`. Ohne sie baut GitHub die App wie bisher mit Testschlüssel. Schlüsseldatei und Passwort gut aufheben und nie ins Repository legen: Wer sie hat, kann Updates für deine App bauen.

**Einmaliger Umzug am Handy auf den festen Schlüssel**

Eine Version mit Testschlüssel lässt sich nicht durch eine fest signierte ersetzen. Einmal muss das Handy deshalb umziehen:

1. In der alten App: Einstellungen → Sicherung → „Sicherung erstellen“, Passwort merken, Datei auf den PC legen (z. B. über „Teilen“ per Mail oder Google Drive).
2. Sind Handy und PC gekoppelt, vorher einmal synchronisieren.
3. LifeOS am Handy deinstallieren.
4. Die neue APK aus dem Release installieren und beim Einrichten „Aus Sicherung wiederherstellen“ wählen.
5. Danach das Handy in „Geräte“ neu mit dem PC koppeln.

Ab dann installiert der Updater neue Versionen einfach drüber. Am PC ist kein Umzug nötig: Der Installer installiert über die alte Version, die Daten liegen getrennt im Benutzerordner.

## Google Kalender einrichten

Einmal je Google-Konto, etwa 15 Minuten. Die ausführliche Anleitung mit allen Klicks liegt als PDF bei der Version (`LifeOS-Google-Einrichtung.pdf`). Kurz:

1. In der [Google Cloud Console](https://console.cloud.google.com/) ein Projekt anlegen und die **Google Calendar API** aktivieren.
2. Unter *Google Auth Platform* App-Name und E-Mail eintragen, Zielgruppe „Extern“, die Berechtigungen `calendar.events` und `calendar.calendarlist.readonly` hinzufügen und die App auf **„In Produktion“** stellen (sonst läuft die Anmeldung nach 7 Tagen ab).
3. Unter *Clients* einen Client vom Typ **„Desktop-App“** anlegen. Client-ID und Client-Secret kopieren.
4. In LifeOS: *Einstellungen → Google Kalender* → beides einfügen → *Speichern* (gilt per Sync für alle Geräte) → *Mit Google anmelden*. Auf jedem Gerät einmal anmelden.

Google zeigt beim Anmelden „Diese App wurde nicht von Google überprüft“. Das ist bei einer privaten App normal: *Erweitert → Weiter zu LifeOS*.

## Zwei Geräte koppeln

Beide Geräte müssen im **selben WLAN** sein (kein Gäste-WLAN). Auf beiden Geräten zuerst die PIN einrichten.

1. **PC:** Einstellungen → Geräte & Synchronisation → **Gerät hinzufügen**. Es erscheinen ein QR-Code, die Adresse und ein Code.
2. **Handy:** Einstellungen → Geräte & Synchronisation → **Mit anderem Gerät verbinden** → **QR-Code scannen**. Beim ersten Mal fragt Android nach der Kamera.
   Ohne Kamera: den PC in der Liste „Geräte in der Nähe“ antippen und den Code eintippen. Taucht er nicht auf (Gäste-WLAN, VPN), „Adresse selbst eingeben“.
3. Fertig. Auf der Übersicht zeigt das Symbol oben rechts „Synced“. Eine Aufgabe auf dem Handy erscheint nach wenigen Sekunden auf dem PC und umgekehrt.

Gleichzeitig muss die App auf beiden Geräten **geöffnet** sein. Android und iOS lassen eine App im Hintergrund nicht dauerhaft lauschen. Änderungen gehen dabei nicht verloren, sie werden beim nächsten Öffnen übertragen.

Ändert sich die Adresse eines Geräts (neuer Router, andere IP), finden sich die Geräte im WLAN von selbst wieder. Sonst unter „Gekoppelte Geräte“ → ⋮ → „Adresse ändern“.

**Konflikte:** Wurde dasselbe auf beiden Geräten gleichzeitig geändert, zeigt das Sync-Symbol einen Hinweis. Antippen öffnet die Konfliktübersicht.

## Selbst entwickeln unter Windows

Nur nötig, wenn du selbst am Code arbeiten willst.

1. **Git** installieren: https://git-scm.com/download/win
2. **Entwicklermodus** einschalten: Einstellungen → System → Für Entwickler.
3. **Visual Studio 2022 Community** mit Workload „Desktopentwicklung mit C++“ und der Einzelkomponente „C++ ATL für neueste Buildtools“.
4. **Flutter**: https://docs.flutter.dev/get-started/install/windows/desktop
5. **Android Studio** (für Android): https://developer.android.com/studio, danach `flutter doctor --android-licenses`.
6. **Inno Setup 6** (für die .exe): https://jrsoftware.org/isdl.php
7. Im Projektordner:
   ```powershell
   powershell -ExecutionPolicy Bypass -File tool\setup.ps1          # vorbereiten und testen
   cd apps\lifeos_app; flutter run -d windows                      # starten
   powershell -ExecutionPolicy Bypass -File tool\build-windows.ps1  # dist\LifeOS-Setup-0.12.0.exe
   ```

## Projektstruktur

```text
apps/lifeos_app/            App: Start, Router, Übersicht, Einstellungen, Geräte
packages/core/              IDs und Hybrid Logical Clock (reines Dart)
packages/persistence/       Drift-Datenbank, Verschlüsselung, Änderungsprotokoll
packages/sync/              Zusammenführen, Verschlüsselung, Server, Client, Kopplung
packages/security/          PIN, Wiederherstellungscode, App-Sperre, Schlüsselspeicher
packages/design_system/     Theme, adaptive Navigation, gemeinsame Bausteine
packages/features/…/        Module (Aufgaben, Notizen, Kalender, Finanzen, Küche, Lernen, Sport, Wecker, …)
packages/features/google_calendar/  Google Kalender: Anmeldung, Abgleich, Einstellungen
installer/lifeos.iss        Windows-Installer (Inno Setup)
tool/                       Vorbereiten, Testen, Bauen
.github/workflows/          Automatischer Build von .exe und .apk
docs/                       Architektur und Architekturentscheidungen (ADR)
```

## Wenn etwas nicht klappt

- **„Gerät nicht erreichbar“:** Beide im selben WLAN? App auf dem anderen Gerät geöffnet? Auf dem PC die Firewall-Freigabe zugelassen? Ohne Installer fragt Windows beim ersten Start danach.
- **„Code falsch oder abgelaufen“:** Der Code gilt 10 Minuten und nach 5 Fehlversuchen nicht mehr. Auf dem PC einen neuen Code erzeugen.
- **Fehler beim Bauen:** Die komplette Fehlermeldung an Claude schicken. Der Code wurde ohne Flutter-SDK geschrieben. Kleine Fehler beim ersten Build sind möglich und meist schnell behoben.
- **Daten zurücksetzen (nur zum Testen):** App deinstallieren. Unter Windows zusätzlich den Ordner `%APPDATA%\LifeOS` löschen. Achtung: Alle Daten auf diesem Gerät sind dann weg.
