# Geräte finden und Konflikte (Welle F) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans. Steps use checkbox (`- [ ]`) syntax.

**Goal:** LifeOS 0.8.0: Geräte finden sich per mDNS, Kopplung per QR-Code oder Liste, Konfliktübersicht mit synchronisierter Entscheidung.

**Spec:** `docs/superpowers/specs/2026-11-29-geraete-konflikte-design.md`

## Global Constraints

- Schema 8, App 0.8.0+8. Plugins nur in der App, Logik in `lifeos_sync` (testbar ohne Plugins).
- TXT-Schlüssel ≤ 9 Zeichen; Namen nur bei offener Kopplung.

## Review Focus

- Eigene Anmeldung wird nie als fremdes Gerät gezeigt.
- IPv6- oder öffentliche Adressen aus mDNS werden ignoriert.
- Gelöschter Eintrag bei „Andere Version übernehmen“ → nur Entscheidung, keine Schreibvorgänge.
- Konflikt, den das andere Gerät entschieden hat, verschwindet hier.

### Task 1: Sync – Finden, QR, joinWithAny
Files: `packages/sync/lib/src/{discovery,pairing_qr,sync_service}.dart`, Tests `discovery_test.dart`.
Produces: `DiscoveryProtocol.serviceType`, `DiscoveredPeer`, `PairingCandidate`, `SyncService.discoveryAttributes()`, `discoveryChanged`, `peerSeen()`, `peerLost()`, `pairingCandidates`, `joinWithAny()`, `PairingQr.encode/decode`.

### Task 2: Persistenz + Sync – Konfliktentscheidungen
Files: `tables.dart`, `database.dart` (Schema 8), `entity_schema.dart`, `packages/sync/lib/src/conflicts.dart`, `sync_engine.dart` (Zählung), Tests `conflicts_test.dart`, `migration_test.dart`.
Produces: `ConflictItem`, `ConflictRepository(db, recorder)` mit `watchOpen()`, `takeOther()`, `keepCurrent()`.

### Task 3: App
Files: `pubspec.yaml`, `lib/src/devices/{lan_discovery,qr_scan_page,conflicts_page,join_dialog,pairing_offer_dialog,devices_page}.dart`, `bootstrap.dart`, `main.dart`/`app_providers.dart`, `router.dart`, `sync_status_indicator.dart`.

### Task 4: Abschluss
README 0.8.0, ADR-0010, Fahrplan-PDF anpassen, CI grün, main, Artefakte.
