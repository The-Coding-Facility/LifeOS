# Sicherung, Papierkorb, Rezeptbilder, Biometrie Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** LifeOS 0.11.0 mit verschlüsselter Sicherung (von Hand und wöchentlich am PC), Papierkorb, Rezeptfoto und Entsperren per Biometrie.

**Architecture:** Logische Sicherung (alle Tabellen als JSON plus Dateien, gzip, Argon2id + XChaCha20-Poly1305 aus `cryptography`) statt Kopie der DB-Datei, damit kein DB-Schlüssel wandert und ältere Sicherungen in neuere Schemas passen. Papierkorb generisch über die Entity-Schemas des Syncs. Bilder als verschlüsselte Blobs.

**Tech Stack:** Flutter 3.50, Drift 2.35, Riverpod 3, `cryptography` ^2.9.0, `local_auth` ^3.0.2, `image_picker` ^1.2.4, `image` ^4.3.0, `share_plus` ^13.3.1, `file_selector` ^1.0.3.

**Spec:** `docs/superpowers/specs/2026-12-03-sicherung-papierkorb-design.md`

## Global Constraints

- Backup-Passwort mindestens 10 Zeichen. Argon2id 32 MiB, 3 Durchläufe, Parallelität 1, Salt 16 Byte; XChaCha20-Poly1305 mit 24-Byte-Nonce; Kopfzeile ist AAD.
- Automatische Sicherung nur unter Windows, alle 7 Tage, behält 4, Dateiname `LifeOS-Sicherung-auto-JJJJ-MM-TT.lifeos`.
- Papierkorb: 30 Tage, Gruppe = gleiches löschendes Gerät und höchstens 3 Sekunden Abstand.
- Bild: längste Seite ≤ 1600 px, JPEG 85, AES-256-GCM, Endungen `jpg`, `jpeg`, `png`, `webp` verschlüsselt.
- Texte deutsch, Fehler in Klartext. CI ist der Compiler; Top-Level-Namen paketübergreifend eindeutig.

## Review Focus

1. Falsches Passwort oder kaputte Datei verändert nichts – Test in Task 2.
2. Wiederherstellen einer Sicherung mit älterem Schema (fehlende Spalte) – Test in Task 2.
3. Papierkorb-Gruppen trennen Löschungen verschiedener Geräte – Test in Task 3.
4. Verschlüsseltes Bild wird vom anderen Gerät per Klartext-Hash geprüft – Test in Task 4.
5. Automatische Sicherung löscht keine fremden Dateien – Test in Task 2.

---

### Task 1: Schema 11
**Files:** persistence `tables.dart` (`Recipes.imageHash`), `database.dart` (11, `if (from < 11)` addColumn wenn `from >= 4`… Rezepte seit Schema 4), migration_test; sync `entity_schema.dart` (`recipes` Gruppe `image: [image_hash]`), conflicts-Beschriftung `image: 'Bild'`.
- [ ] Test Migration 10 → 11, Commit.

### Task 2: Sicherung
**Files:** persistence `database_snapshot.dart`; security `backup/backup_format.dart`, `backup/backup_service.dart`, `backup/auto_backup.dart`; Tests `backup_test.dart`.
**Produces:** `DatabaseSnapshot.export(db) → Map<String, List<Map<String,Object?>>>`, `DatabaseSnapshot.restore(db, tables)`; `BackupFormat.encrypt(payload, password, {params}) → Uint8List`, `BackupFormat.decrypt(bytes, password) → Uint8List` (wirft `BackupException`); `BackupService(db, files)`: `create(password) → Uint8List`, `inspect(bytes) → BackupInfo`, `restore(bytes, password)`; `AutoBackup(service, settings, clock)`: `runIfDue()`.
- [ ] Tests aus Review Focus 1, 2, 5 und Rundreise; Commit.

### Task 3: Papierkorb
**Files:** sync `trash.dart`, Test `trash_test.dart`.
**Produces:** `TrashEntry`, `TrashGroup`, `TrashRepository(db, recorder, {clock})`: `load()`, `watch()`, `restore(TrashGroup)`.
- [ ] Tests 30 Tage, Gruppierung (Review Focus 3), Wiederherstellen über zwei Geräte; Commit.

### Task 4: Verschlüsselte Bilder und Rezeptfoto
**Files:** persistence `blob_store.dart` (`BlobCipher`), security `file_key_store.dart` (`AesGcmBlobCipher`), kitchen Modell/Repository/Provider/UI; Tests.
**Produces:** `Recipe.imageHash`, `RecipeRepository.setImage(id, jpegBytes)`, `removeImage(id)`, `recipeImagePickerProvider`, `recipeImageBytesProvider`.
- [ ] Tests Verschlüsselung auf der Platte, Klartext-Hash (Review Focus 4), Bild setzen/entfernen; Commit.

### Task 5: Biometrie
**Files:** security `biometric.dart`, `app_lock_controller.dart`, `security_store.dart`, `ui/lock_page.dart`; Tests.
**Produces:** `BiometricAuth` (Port), `biometricAuthProvider`, `AppLockController.unlockWithBiometrics(BiometricAuth)`, `setBiometricEnabled`.
- [ ] Tests; Commit.

### Task 6: App
App-Seiten Sicherung, Papierkorb, Einstellungen, Wiederherstellen auf der Einrichtung, Planer, Plugins, `prepare.ps1`, Version 0.11.0, README, ADR-0013. CI grün, Merge, Artifacts prüfen.
