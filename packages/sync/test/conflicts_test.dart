import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestDevice pc;
  late TestDevice phone;
  var pcClock = 1000;
  var phoneClock = 1000;

  setUp(() async {
    pcClock = 1000;
    phoneClock = 1000;
    pc = await TestDevice.create(wallClock: () => pcClock);
    phone = await TestDevice.create(wallClock: () => phoneClock);
  });

  tearDown(() async {
    await pc.close();
    await phone.close();
  });

  /// Gleichzeitige Titeländerung auf beiden Geräten; das Handy gewinnt.
  Future<String> conflictOnTitle() async {
    final id = await pc.createTask('Termin');
    await phone.pullFrom(pc);
    pcClock = 2000;
    await pc.renameTask(id, 'Termin 14 Uhr');
    phoneClock = 3000;
    await phone.renameTask(id, 'Termin 15 Uhr');
    await pc.pullFrom(phone);
    await phone.pullFrom(pc);
    return id;
  }

  test('Konflikt wird lesbar angezeigt', () async {
    await conflictOnTitle();
    final open = await ConflictRepository(pc.db, pc.recorder).watchOpen().first;
    final conflict = open.single;
    expect(conflict.entityLabel, 'Aufgabe');
    expect(conflict.groupLabel, 'Titel');
    expect(conflict.title, 'Termin 15 Uhr');
    expect(conflict.other, {'title': 'Termin 14 Uhr'});
    expect(conflict.current, {'title': 'Termin 15 Uhr'});
    expect(conflict.recordExists, isTrue);
    expect(conflict.currentLabel, 'Angezeigt');
    expect(conflict.otherLabel, 'Andere Version');
  });

  test('Konflikte mit Google tragen passende Beschriftungen', () async {
    final id = await pc.createTask('Zahnarzt');
    final repository = ConflictRepository(pc.db, pc.recorder);
    Future<void> add(String conflictId, String losing, String winning) => pc.db.customStatement(
          'INSERT INTO sync_conflicts (id, entity, record_id, field_group, losing_values, losing_hlc, '
          'winning_hlc, created_at) VALUES (?, ?, ?, ?, ?, ?, ?, ?)',
          [conflictId, 'tasks', id, 'title', '{"title":"Alt"}', losing, winning, 1],
        );
    await add('g1', '${googleConflictMarker}etag1', 'hlc');
    await add('g2', 'hlc', '${googleConflictMarker}etag2');
    final open = {for (final item in await repository.watchOpen().first) item.id: item};
    expect(open['g1']!.otherLabel, 'Google-Version');
    expect(open['g1']!.currentLabel, 'LifeOS-Version');
    expect(open['g2']!.otherLabel, 'LifeOS-Version');
    expect(open['g2']!.currentLabel, 'Google-Version');
  });

  test('andere Version übernehmen gilt auf beiden Geräten', () async {
    final id = await conflictOnTitle();
    final conflicts = ConflictRepository(pc.db, pc.recorder);
    pcClock = 4000;
    await conflicts.takeOther((await conflicts.watchOpen().first).single);
    expect((await pc.task(id))!.title, 'Termin 14 Uhr');
    expect(await pc.engine.openConflictCount(), 0);

    await phone.pullFrom(pc);
    expect((await phone.task(id))!.title, 'Termin 14 Uhr');
    expect(await phone.engine.openConflictCount(), 0);
    expect(await ConflictRepository(phone.db, phone.recorder).watchOpen().first, isEmpty);
  });

  test('aktuelle behalten ändert nichts und schließt den Konflikt überall', () async {
    final id = await conflictOnTitle();
    final conflicts = ConflictRepository(phone.db, phone.recorder);
    phoneClock = 4000;
    await conflicts.keepCurrent((await conflicts.watchOpen().first).single);
    await pc.pullFrom(phone);
    expect((await pc.task(id))!.title, 'Termin 15 Uhr');
    expect(await pc.engine.openConflictCount(), 0);
    expect(await phone.engine.openConflictCount(), 0);
  });

  test('gelöschter Eintrag: nur entscheiden, nichts schreiben', () async {
    final id = await conflictOnTitle();
    pcClock = 5000;
    await pc.deleteTask(id);
    final conflicts = ConflictRepository(pc.db, pc.recorder);
    final conflict = (await conflicts.watchOpen().first).single;
    expect(conflict.recordExists, isFalse);
    await conflicts.takeOther(conflict);
    expect((await pc.task(id))!.deletedHlc, isNotNull);
    expect(await pc.engine.openConflictCount(), 0);
  });
}
