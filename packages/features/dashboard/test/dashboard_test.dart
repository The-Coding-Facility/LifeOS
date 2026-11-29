import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

const catalog = [
  TileInfo(id: 'kalender', title: 'Kalender', icon: Icons.calendar_month),
  TileInfo(id: 'aufgaben', title: 'Aufgaben', icon: Icons.check_box),
  TileInfo(id: 'ausgaben', title: 'Ausgaben', icon: Icons.bar_chart, onPhone: false),
];

void main() {
  group('Anordnung', () {
    test('ohne gespeicherte Anordnung: Katalog mit Standard je Geräteklasse', () {
      expect(resolveLayout(null, catalog, DeviceClass.phone), const [
        TileSetting(id: 'kalender', on: true),
        TileSetting(id: 'aufgaben', on: true),
        TileSetting(id: 'ausgaben', on: false),
      ]);
      expect(resolveLayout(null, catalog, DeviceClass.desktop).last, const TileSetting(id: 'ausgaben', on: true));
    });

    test('gespeicherte Reihenfolge bleibt, Unbekanntes fällt weg, Neues kommt ans Ende', () {
      final layout = resolveLayout(
        const [
          TileSetting(id: 'aufgaben', on: false),
          TileSetting(id: 'gibtsnichtmehr', on: true),
          TileSetting(id: 'aufgaben', on: true),
          TileSetting(id: 'kalender', on: true),
        ],
        catalog,
        DeviceClass.phone,
      );
      expect(layout, const [
        TileSetting(id: 'aufgaben', on: false),
        TileSetting(id: 'kalender', on: true),
        TileSetting(id: 'ausgaben', on: false),
      ]);
    });

    test('kaputtes JSON ergibt eine leere Liste', () {
      expect(decodeTiles('nicht json'), isEmpty);
      expect(decodeTiles('[{"id": "kalender"}, {"x": 1}]'), const [TileSetting(id: 'kalender', on: true)]);
      expect(decodeTiles(encodeTiles(const [TileSetting(id: 'a', on: false)])), const [TileSetting(id: 'a', on: false)]);
    });
  });

  group('Speichern', () {
    late LifeosDatabase dbA;
    late LifeosDatabase dbB;
    late DashboardRepository repoA;
    late DashboardRepository repoB;
    late SyncEngine engineA;
    late SyncEngine engineB;

    setUp(() async {
      dbA = LifeosDatabase(NativeDatabase.memory());
      dbB = LifeosDatabase(NativeDatabase.memory());
      final recorderA = await ChangeRecorder.open(dbA);
      final recorderB = await ChangeRecorder.open(dbB);
      repoA = DashboardRepository(dbA, recorderA);
      repoB = DashboardRepository(dbB, recorderB);
      engineA = SyncEngine(dbA, recorderA);
      engineB = SyncEngine(dbB, recorderB);
    });

    tearDown(() async {
      await dbA.close();
      await dbB.close();
    });

    Future<void> exchange() async {
      await engineB.applyEntries(await engineA.entriesMissingFrom(await engineB.versionVector()));
      await engineA.applyEntries(await engineB.entriesMissingFrom(await engineA.versionVector()));
    }

    test('Anordnung je Geräteklasse, synchronisiert, zurücksetzen und neu speichern', () async {
      expect(await repoA.watch(DeviceClass.phone).first, isNull);
      await repoA.save(DeviceClass.phone, const [TileSetting(id: 'aufgaben', on: true), TileSetting(id: 'kalender', on: false)]);
      await exchange();
      expect(await repoB.watch(DeviceClass.phone).first, const [
        TileSetting(id: 'aufgaben', on: true),
        TileSetting(id: 'kalender', on: false),
      ]);
      expect(await repoB.watch(DeviceClass.desktop).first, isNull);

      await repoB.reset(DeviceClass.phone);
      await exchange();
      expect(await repoA.watch(DeviceClass.phone).first, isNull);

      await repoA.save(DeviceClass.phone, const [TileSetting(id: 'kalender', on: true)]);
      await exchange();
      expect(await repoB.watch(DeviceClass.phone).first, const [TileSetting(id: 'kalender', on: true)]);
    });
  });

  testWidgets('Editor schaltet eine Kachel aus', (tester) async {
    final repository = _FakeRepository();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        dashboardRepositoryProvider.overrideWithValue(repository),
        storedLayoutProvider.overrideWith((ref, deviceClass) => Stream.value(null)),
      ],
      child: const MaterialApp(home: DashboardEditorPage(catalog: catalog, deviceClass: DeviceClass.phone)),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Kalender'), findsOneWidget);
    expect(find.text('Ausgaben'), findsOneWidget);
    await tester.tap(find.byType(Switch).first);
    await tester.pump();
    expect(repository.saved.single.first, const TileSetting(id: 'kalender', on: false));
    expect(repository.saved.single.last, const TileSetting(id: 'ausgaben', on: false));
  });
}

class _FakeRepository implements DashboardRepository {
  final saved = <List<TileSetting>>[];

  @override
  Future<void> save(DeviceClass deviceClass, List<TileSetting> tiles) async => saved.add(tiles);

  @override
  Future<void> reset(DeviceClass deviceClass) async {}

  @override
  Stream<List<TileSetting>?> watch(DeviceClass deviceClass) => Stream.value(null);
}
