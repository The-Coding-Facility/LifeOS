import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  late TestDevice pc;
  late TestDevice phone;
  var pcClock = DateTime.utc(2026, 12, 1, 9).millisecondsSinceEpoch;
  var phoneClock = DateTime.utc(2026, 12, 1, 9).millisecondsSinceEpoch;
  var now = DateTime.utc(2026, 12, 3, 9);

  setUp(() async {
    pcClock = DateTime.utc(2026, 12, 1, 9).millisecondsSinceEpoch;
    phoneClock = pcClock;
    now = DateTime.utc(2026, 12, 3, 9);
    pc = await TestDevice.create(wallClock: () => pcClock);
    phone = await TestDevice.create(wallClock: () => phoneClock);
  });

  tearDown(() async {
    await pc.close();
    await phone.close();
  });

  TrashRepository trash(TestDevice device) => TrashRepository(device.db, device.recorder, clock: () => now);

  test('zusammen Gelöschtes bildet eine Gruppe, anderes Gerät oder spätere Löschung nicht', () async {
    pcClock = DateTime.utc(2026, 10, 1).millisecondsSinceEpoch;
    final old = await pc.createTask('Uralt');
    await pc.deleteTask(old);
    pcClock = DateTime.utc(2026, 12, 1, 9).millisecondsSinceEpoch;
    final a = await pc.createTask('Umzugskartons');
    final b = await pc.createTask('Nachsendeantrag');
    final c = await pc.createTask('Zählerstand');
    final d = await phone.createTask('Vom Handy');

    pcClock = DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch;
    await pc.deleteTask(a);
    pcClock += 1500;
    await pc.deleteTask(b);
    pcClock += 60000;
    await pc.deleteTask(c);
    phoneClock = DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch + 500;
    await phone.deleteTask(d);
    await pc.pullFrom(phone);

    final groups = await trash(pc).load();
    expect(groups.map((g) => [for (final e in g.entries) e.title]), [
      ['Zählerstand'],
      ['Nachsendeantrag', 'Umzugskartons'],
      ['Vom Handy'],
    ]);
    expect(groups[1].others, 1);
    expect(groups[1].main.label, 'Aufgabe');
  });

  test('Wiederherstellen holt die ganze Gruppe zurück, auch auf dem anderen Gerät', () async {
    final a = await pc.createTask('Umzugskartons');
    final b = await pc.createTask('Nachsendeantrag');
    await phone.pullFrom(pc);
    pcClock = DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch;
    phoneClock = pcClock;
    await pc.deleteTask(a);
    await pc.deleteTask(b);
    await phone.pullFrom(pc);
    expect((await phone.task(a))!.deletedHlc, isNotNull);

    final repository = trash(pc);
    final group = (await repository.load()).single;
    pcClock += 1000;
    await repository.restore(group);
    expect((await pc.task(a))!.deletedHlc, isNull);
    expect((await pc.task(b))!.title, 'Nachsendeantrag');
    expect(await repository.load(), isEmpty);

    await phone.pullFrom(pc);
    expect((await phone.task(a))!.deletedHlc, isNull);
    expect((await phone.task(b))!.deletedHlc, isNull);
    expect((await phone.task(b))!.title, 'Nachsendeantrag');
  });

  test('der Papierkorb meldet Änderungen', () async {
    final a = await pc.createTask('Einkaufen');
    final repository = trash(pc);
    final seen = <int>[];
    final subscription = repository.watch().listen((groups) => seen.add(groups.length));
    await Future<void>.delayed(const Duration(milliseconds: 200));
    pcClock = DateTime.utc(2026, 12, 2, 10).millisecondsSinceEpoch;
    await pc.deleteTask(a);
    await Future<void>.delayed(const Duration(milliseconds: 200));
    await subscription.cancel();
    expect(seen.first, 0);
    expect(seen.last, 1);
  });
}
