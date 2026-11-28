import 'dart:io';

import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

/// Eigene Wecktöne: Der Datensatz kommt per Änderungsprotokoll, die Datei
/// holt der Abgleich danach über `/file`.
void main() {
  late Directory temp;
  late TestDevice pcDevice;
  late TestDevice phoneDevice;
  late BlobStore pcFiles;
  late BlobStore phoneFiles;
  late SyncService pc;
  late SyncService phone;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lifeos_files');
    pcDevice = await TestDevice.create();
    phoneDevice = await TestDevice.create();
    pcFiles = BlobStore(Directory('${temp.path}/pc'));
    phoneFiles = BlobStore(Directory('${temp.path}/phone'));
    pc = await SyncService.create(
      db: pcDevice.db,
      recorder: pcDevice.recorder,
      platform: 'windows',
      defaultName: 'PC',
      blobs: pcFiles,
    );
    phone = await SyncService.create(
      db: phoneDevice.db,
      recorder: phoneDevice.recorder,
      platform: 'android',
      defaultName: 'Handy',
      blobs: phoneFiles,
    );
    await pc.start(port: 0);
    await phone.start(port: 0);
  });

  tearDown(() async {
    await pc.dispose();
    await phone.dispose();
    await pcDevice.close();
    await phoneDevice.close();
    await temp.delete(recursive: true);
  });

  test('Ton vom PC liegt nach dem Abgleich auch auf dem Handy', () async {
    final bytes = List<int>.generate(70000, (i) => i % 251);
    final hash = await pcFiles.save(bytes, 'mp3');
    await pcDevice.db.transaction(
      () => RecordWriter(pcDevice.db, pcDevice.recorder).insert('blobs', pcDevice.db.blobs, hash, {
        'meta': {'name': 'Hahn.mp3', 'kind': 'tone', 'extension': 'mp3', 'size': bytes.length},
      }),
    );

    final offer = await pc.startPairing();
    await phone.joinWith(address: '127.0.0.1:${pc.port}', code: offer.code);
    await phone.syncNow();

    expect(phoneFiles.has(hash, 'mp3'), isTrue);
    expect(await phoneFiles.read(hash, 'mp3'), bytes);
    expect(phone.state.phase, SyncPhase.synced);
  });

  test('fehlt die Datei auch beim anderen Gerät, bleibt der Abgleich gültig', () async {
    final hash = BlobStore.hashOf([1, 2, 3]);
    await pcDevice.db.transaction(
      () => RecordWriter(pcDevice.db, pcDevice.recorder).insert('blobs', pcDevice.db.blobs, hash, {
        'meta': {'name': 'Fehlt.wav', 'kind': 'tone', 'extension': 'wav', 'size': 3},
      }),
    );
    final offer = await pc.startPairing();
    await phone.joinWith(address: '127.0.0.1:${pc.port}', code: offer.code);
    await phone.syncNow();
    expect(phoneFiles.has(hash, 'wav'), isFalse);
    expect(phone.state.phase, SyncPhase.synced);
  });
}
