import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_security/lifeos_security.dart';

const password = 'Kirschbaum-2026';

class Device {
  Device(this.root)
      : db = LifeosDatabase(NativeDatabase.memory()),
        files = BlobStore(Directory('${root.path}${Platform.pathSeparator}files'));

  final Directory root;
  final LifeosDatabase db;
  final BlobStore files;
  var now = DateTime.utc(2026, 12, 3, 9);

  BackupService service() => BackupService(
        db,
        files,
        appVersion: '0.11.0',
        params: BackupKdfParams.fastForTests,
        clock: () => now,
      );

  Future<void> addTask(String id, String title) => db.into(db.tasks).insert(
        TasksCompanion.insert(id: id, title: title, createdAt: 1, createdBy: 'a', updatedHlc: 'h', updatedBy: 'a'),
      );

  Future<List<String>> taskTitles() async => [for (final row in await db.select(db.tasks).get()) row.title];
}

void main() {
  late Directory temp;
  late Device pc;
  late Device phone;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('lifeos_backup_');
    pc = Device(Directory('${temp.path}${Platform.pathSeparator}pc'));
    phone = Device(Directory('${temp.path}${Platform.pathSeparator}phone'));
    await pc.addTask('t1', 'Steuererklärung');
    final meta = LocalMetaStore(pc.db);
    await meta.set('device_id', 'alt');
    await meta.set('sync.vault_key', 'geheim');
    await meta.set('sync.device_name', 'Mein PC');
    await meta.set('google.sync.ich', 'token');
    await meta.set('security.pin_hash', 'bleibt');
    await pc.db.into(pc.db.pairedDevices).insert(
          PairedDevicesCompanion.insert(deviceId: 'handy', name: 'Handy', platform: 'android', addedAt: 1),
        );
    await pc.files.save(utf8.encode('Ton'), 'wav');
    await phone.addTask('x', 'Nur auf dem Handy');
  });

  tearDown(() async {
    await pc.db.close();
    await phone.db.close();
    await temp.delete(recursive: true);
  });

  test('Rundreise: Daten und Dateien kommen an, Gerätezustand wird vergessen', () async {
    final bytes = await pc.service().create(password);
    final header = pc.service().inspect(bytes);
    expect(header.app, '0.11.0');
    expect(header.schema, pc.db.schemaVersion);
    expect(utf8.decode(bytes, allowMalformed: true), isNot(contains('Steuererklärung')));

    await phone.service().restore(bytes, password);
    expect(await phone.taskTitles(), ['Steuererklärung']);
    final meta = LocalMetaStore(phone.db);
    expect(await meta.get('device_id'), isNull);
    expect(await meta.get('sync.vault_key'), isNull);
    expect(await meta.get('sync.device_name'), isNull);
    expect(await meta.get('google.sync.ich'), isNull);
    expect(await meta.get('security.pin_hash'), 'bleibt');
    expect(await phone.db.select(phone.db.pairedDevices).get(), isEmpty);
    expect(await phone.files.list(), [(BlobStore.hashOf(utf8.encode('Ton')), 'wav')]);
  });

  test('falsches Passwort, veränderte Kopfzeile oder abgeschnittene Datei ändern nichts', () async {
    final bytes = await pc.service().create(password);
    await expectLater(
      phone.service().restore(bytes, 'falsches-passwort'),
      throwsA(isA<BackupException>().having((e) => e.problem, 'problem', BackupProblem.wrongPassword)),
    );
    final text = latin1.decode(bytes);
    final changed = Uint8List.fromList(latin1.encode(text.replaceFirst('"app":"0.11.0"', '"app":"0.11.9"')));
    await expectLater(phone.service().restore(changed, password), throwsA(isA<BackupException>()));
    final cut = Uint8List.sublistView(bytes, 0, bytes.length - 40);
    await expectLater(phone.service().restore(cut, password), throwsA(isA<BackupException>()));
    await expectLater(
      phone.service().restore(Uint8List.fromList(utf8.encode('Hallo')), password),
      throwsA(isA<BackupException>().having((e) => e.problem, 'problem', BackupProblem.notBackup)),
    );
    expect(await phone.taskTitles(), ['Nur auf dem Handy']);
  });

  test('zu kurzes Passwort und neuere Sicherung werden abgelehnt', () async {
    await expectLater(
      pc.service().create('kurz'),
      throwsA(isA<BackupException>().having((e) => e.problem, 'problem', BackupProblem.weakPassword)),
    );
    final newer = await BackupFormat.encrypt(
      [1, 2, 3],
      password,
      params: BackupKdfParams.fastForTests,
      meta: {'created': 0, 'app': '9.0.0', 'schema': 999},
    );
    expect(
      () => phone.service().inspect(newer),
      throwsA(isA<BackupException>().having((e) => e.problem, 'problem', BackupProblem.newerVersion)),
    );
  });

  test('ältere Sicherung: fehlende Spalten bekommen Standardwerte, Unbekanntes wird übersprungen', () async {
    await DatabaseSnapshot.restore(phone.db, {
      'recipes': [
        {
          'id': 'r1',
          'title': 'Pfannkuchen',
          'created_at': 1,
          'created_by': 'a',
          'updated_hlc': 'h',
          'updated_by': 'a',
          'gibt_es_nicht': 'egal',
        },
      ],
      'alte_tabelle': [
        {'id': 'x'},
      ],
    });
    final recipe = (await phone.db.select(phone.db.recipes).get()).single;
    expect(recipe.title, 'Pfannkuchen');
    expect(recipe.imageHash, isNull);
    expect(recipe.servings, 1);
    expect(await phone.taskTitles(), isEmpty, reason: 'alle Tabellen werden ersetzt');
  });

  test('automatische Sicherung: wöchentlich, behält vier eigene, fremde Dateien bleiben', () async {
    final folder = await Directory('${temp.path}${Platform.pathSeparator}OneDrive').create();
    final foreign = File('${folder.path}${Platform.pathSeparator}Steuer.pdf')..writeAsStringSync('privat');
    final manual = File('${folder.path}${Platform.pathSeparator}LifeOS-Sicherung-2026-01-01.lifeos')
      ..writeAsStringSync('von Hand');
    for (final day in ['2026-11-01', '2026-11-08', '2026-11-15', '2026-11-22']) {
      File('${folder.path}${Platform.pathSeparator}LifeOS-Sicherung-auto-$day.lifeos').writeAsStringSync('alt');
    }
    final secret = MemorySecretValueStore();
    final auto = AutoBackup(pc.service(), secret, clock: () => pc.now);
    expect(await auto.runIfDue(), isFalse, reason: 'noch aus');

    await expectLater(auto.enable(folder.path, 'kurz'), throwsA(isA<BackupException>()));
    expect(secret.value, isNull);
    await auto.enable(folder.path, password);
    expect(secret.value, password);

    final names = [for (final entity in folder.listSync()) entity.uri.pathSegments.last]..sort();
    expect(names, [
      'LifeOS-Sicherung-2026-01-01.lifeos',
      'LifeOS-Sicherung-auto-2026-11-08.lifeos',
      'LifeOS-Sicherung-auto-2026-11-15.lifeos',
      'LifeOS-Sicherung-auto-2026-11-22.lifeos',
      'LifeOS-Sicherung-auto-2026-12-03.lifeos',
      'Steuer.pdf',
    ]);
    expect(foreign.readAsStringSync(), 'privat');
    expect(manual.readAsStringSync(), 'von Hand');

    pc.now = pc.now.add(const Duration(days: 3));
    expect(await auto.runIfDue(), isFalse);
    // Vor einem Update: sofort, auch wenn die Woche nicht um ist.
    expect(await auto.runNow(), isTrue);
    expect(File('${folder.path}${Platform.pathSeparator}LifeOS-Sicherung-auto-2026-12-06.lifeos').existsSync(), isTrue);
    pc.now = pc.now.add(const Duration(days: 7));
    expect(await auto.runIfDue(), isTrue);
    final status = await auto.status();
    expect(status.enabled, isTrue);
    expect(status.last, pc.now);
    expect(status.error, isNull);
    final created = File('${folder.path}${Platform.pathSeparator}LifeOS-Sicherung-auto-2026-12-13.lifeos');
    await phone.service().restore(await created.readAsBytes(), password);
    expect(await phone.taskTitles(), ['Steuererklärung']);

    await auto.disable();
    expect(secret.value, isNull);
    expect((await auto.status()).enabled, isFalse);
  });
}
