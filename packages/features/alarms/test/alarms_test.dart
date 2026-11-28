import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

void main() {
  // Samstag, 28.11.2026, 21:00.
  final now = DateTime(2026, 11, 28, 21);

  group('Planung', () {
    test('Mo–Fr um 7:00: nächste Termine ab Montag', () {
      const alarm = AlarmItem(id: 'a', hour: 7, weekdays: {1, 2, 3, 4, 5});
      final next = occurrences(alarm, from: now, until: now.add(const Duration(days: 8)));
      expect(next.first, DateTime(2026, 11, 30, 7));
      expect(next.length, 5);
      expect(next.every((t) => t.weekday <= 5), isTrue);
    });

    test('einmalig: heute schon vorbei, also morgen', () {
      const alarm = AlarmItem(id: 'a', hour: 6, minute: 30);
      expect(occurrences(alarm, from: now, until: now.add(const Duration(days: 8))), [DateTime(2026, 11, 29, 6, 30)]);
      const later = AlarmItem(id: 'b', hour: 23, minute: 15);
      expect(occurrences(later, from: now, until: now.add(const Duration(days: 8))), [DateTime(2026, 11, 28, 23, 15)]);
    });

    test('kurz vor Mitternacht und über die Zeitumstellung an der lokalen Uhrzeit', () {
      const alarm = AlarmItem(id: 'a', hour: 0, minute: 0, weekdays: {1, 2, 3, 4, 5, 6, 7});
      final from = DateTime(2026, 3, 27, 23, 59);
      final next = occurrences(alarm, from: from, until: from.add(const Duration(days: 3)));
      expect(next.first, DateTime(2026, 3, 28));
      expect(next.map((t) => t.hour), everyElement(0));
    });

    test('Licht vorher, Ziele und abgeschaltete Wecker', () {
      final alarms = [
        const AlarmItem(id: 'licht', hour: 7, weekdays: {1}, lightMinutes: 10),
        const AlarmItem(
          id: 'pc-meldet',
          hour: 8,
          weekdays: {1},
          targets: [AlarmTarget(deviceId: 'pc', mode: TargetMode.notify), AlarmTarget(deviceId: 'tablet', mode: TargetMode.off)],
        ),
        const AlarmItem(id: 'aus', hour: 9, weekdays: {1}, enabled: false),
      ];
      final phone = planAlarms(alarms: alarms, deviceId: 'handy', now: now);
      expect([for (final p in phone) '${p.alarmId}:${p.kind.key}'], ['licht:light', 'licht:ring', 'pc-meldet:ring']);
      expect(phone.first.at, DateTime(2026, 11, 30, 6, 50));
      expect(phone.first.ringAt, DateTime(2026, 11, 30, 7));

      final pc = planAlarms(alarms: alarms, deviceId: 'pc', now: now, supportsLight: false);
      expect([for (final p in pc) '${p.alarmId}:${p.kind.key}'], ['licht:ring', 'pc-meldet:notify']);
      expect(planAlarms(alarms: alarms, deviceId: 'tablet', now: now).where((p) => p.alarmId == 'pc-meldet'), isEmpty);
    });

    test('Licht, das schon begonnen hätte, entfällt; Klingeln bleibt', () {
      const alarm = AlarmItem(id: 'a', hour: 21, minute: 5, lightMinutes: 30);
      final plan = planAlarms(alarms: [alarm], deviceId: 'x', now: now);
      expect([for (final p in plan) p.kind], [AlarmKind.ring]);
      expect(plan.single.once, isTrue);
    });

    test('Zahl-IDs sind stabil, positiv und nie 0', () {
      final a = alarmIntId('a|ring|2026-11-30T07:00:00.000');
      expect(a, alarmIntId('a|ring|2026-11-30T07:00:00.000'));
      expect(a, isNot(alarmIntId('a|light|2026-11-30T07:00:00.000')));
      for (final text in ['', 'x', 'lifeos', 'ü' * 40]) {
        final id = alarmIntId(text);
        expect(id, greaterThan(0));
        expect(id, lessThanOrEqualTo(0x7fffffff));
      }
    });

    test('Payload hin und zurück, Schlummern', () {
      final planned = planAlarms(alarms: const [AlarmItem(id: 'a', hour: 7, tone: BuiltinToneRef(BuiltinTone.glocke))], deviceId: 'x', now: now).single;
      final back = PlannedAlarm.fromJson(planned.toJson())!;
      expect(back.fingerprint, planned.fingerprint);
      expect(back.tone, const BuiltinToneRef(BuiltinTone.glocke));
      final snooze = planned.snoozed(DateTime(2026, 11, 29, 7));
      expect(snooze.at, DateTime(2026, 11, 29, 7, 9));
      expect(snooze.intId, isNot(planned.intId));
      expect(PlannedAlarm.fromJson({'foo': 1}), isNull);
    });

    test('nächster Wecker und Texte', () {
      final next = nextRing(const [
        AlarmItem(id: 'a', hour: 7, weekdays: {1, 2, 3, 4, 5}),
        AlarmItem(id: 'b', hour: 9, weekdays: {7}),
      ], 'x', now)!;
      expect(next.alarm.id, 'b');
      expect(next.at, DateTime(2026, 11, 29, 9));
      expect(describeRepeat(const {}), 'Einmalig');
      expect(describeRepeat(const {1, 2, 3, 4, 5}), 'Mo–Fr');
      expect(describeRepeat(const {1, 2, 3, 4, 5, 6, 7}), 'Täglich');
      expect(describeRepeat(const {6, 7}), 'Wochenende');
      expect(describeRepeat(const {5, 1, 3}), 'Mo, Mi, Fr');
      expect(formatUntil(const Duration(minutes: 45)), 'in 45 Min');
      expect(formatUntil(const Duration(hours: 7, minutes: 12)), 'in 7 Std 12 Min');
      expect(formatUntil(const Duration(hours: 34)), 'in 1 T 10 Std');
      expect(ToneRef.parse('builtin:unbekannt'), const SystemTone());
      expect(ToneRef.parse('file:abc'), const FileToneRef('abc'));
    });
  });

  group('Speichern', () {
    late Directory temp;
    late LifeosDatabase dbA;
    late LifeosDatabase dbB;
    late AlarmRepository repoA;
    late AlarmRepository repoB;
    late ChangeRecorder recorderA;
    late SyncEngine engineA;
    late SyncEngine engineB;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('lifeos_alarms');
      dbA = LifeosDatabase(NativeDatabase.memory());
      dbB = LifeosDatabase(NativeDatabase.memory());
      recorderA = await ChangeRecorder.open(dbA);
      final recorderB = await ChangeRecorder.open(dbB);
      repoA = AlarmRepository(dbA, recorderA, BlobStore(Directory('${temp.path}/a')));
      repoB = AlarmRepository(dbB, recorderB, BlobStore(Directory('${temp.path}/b')));
      engineA = SyncEngine(dbA, recorderA);
      engineB = SyncEngine(dbB, recorderB);
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
      await temp.delete(recursive: true);
    });

    Future<void> exchange() async {
      await engineB.applyEntries(await engineA.entriesMissingFrom(await engineB.versionVector()));
      await engineA.applyEntries(await engineB.entriesMissingFrom(await engineA.versionVector()));
    }

    test('Wecker anlegen, auf dem Handy ändern, PC sieht alles', () async {
      final id = await repoA.create(const AlarmDraft(
        label: 'Aufstehen',
        hour: 6,
        minute: 45,
        weekdays: {1, 2, 3, 4, 5},
        lightMinutes: 15,
        targets: [AlarmTarget(deviceId: 'pc', mode: TargetMode.notify)],
      ));
      await exchange();
      final onPhone = (await repoB.watchAlarms().first).single;
      expect(onPhone.timeText, '06:45');
      expect(onPhone.modeFor('pc'), TargetMode.notify);
      expect(onPhone.modeFor('handy'), TargetMode.ring);

      await repoB.update(onPhone, const AlarmDraft(label: 'Aufstehen', hour: 7, weekdays: {1, 2, 3, 4, 5}, lightMinutes: 15, targets: [AlarmTarget(deviceId: 'pc', mode: TargetMode.notify)]));
      await repoB.setEnabled(id, false);
      await exchange();
      final onPc = (await repoA.watchAlarms().first).single;
      expect(onPc.hour, 7);
      expect(onPc.enabled, isFalse);
      expect(onPc.lightMinutes, 15);

      await repoA.delete(id);
      await exchange();
      expect(await repoB.watchAlarms().first, isEmpty);
    });

    test('einmaliger Wecker: Tag beim Speichern, danach vorbei, Anschalten plant neu', () async {
      var clock = now;
      final repo = AlarmRepository(dbA, recorderA, BlobStore(Directory('${temp.path}/c')), clock: () => clock);
      final id = await repo.create(const AlarmDraft(hour: 6, minute: 30));
      var alarm = (await repo.watchAlarms().first).single;
      expect(alarm.onceDate, DateTime(2026, 11, 29));
      expect(occurrences(alarm, from: now, until: now.add(const Duration(days: 8))), [DateTime(2026, 11, 29, 6, 30)]);

      clock = DateTime(2026, 11, 29, 8);
      expect(alarm.isPast(clock), isTrue);
      expect(occurrences(alarm, from: clock, until: clock.add(const Duration(days: 8))), isEmpty);

      await repo.setEnabled(id, false);
      await repo.setEnabled(id, true);
      alarm = (await repo.watchAlarms().first).single;
      expect(alarm.onceDate, DateTime(2026, 11, 30));
      expect(alarm.isPast(clock), isFalse);
    });

    test('eigener Ton: Datensatz synchronisiert, gleiche Datei bleibt ein Ton', () async {
      final ref = await repoA.addTone(name: 'Hahn.mp3', extension: 'MP3', bytes: [1, 2, 3, 4]);
      final again = await repoA.addTone(name: 'Hahn.mp3', extension: 'mp3', bytes: [1, 2, 3, 4]);
      expect(again, ref);
      final tones = await repoA.watchTones().first;
      expect(tones.single.extension, 'mp3');
      expect(repoA.toneFile(tones.single), isNotNull);

      await exchange();
      final onPhone = (await repoB.watchTones().first).single;
      expect(onPhone.hash, ref.hash);
      expect(repoB.toneFile(onPhone), isNull, reason: 'Die Datei holt erst der Sync');

      await repoA.deleteTone(tones.single);
      expect(await repoA.watchTones().first, isEmpty);
      expect(repoA.toneFile(tones.single), isNull);
      await repoA.addTone(name: 'Hahn wieder', extension: 'mp3', bytes: [1, 2, 3, 4]);
      expect((await repoA.watchTones().first).single.name, 'Hahn wieder');

      await expectLater(repoA.addTone(name: 'x', extension: 'exe', bytes: [1]), throwsArgumentError);
    });
  });
}
