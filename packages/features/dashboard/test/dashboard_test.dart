import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

const catalog = [
  TileInfo(id: 'kalender', title: 'Kalender', icon: Icons.calendar_month),
  TileInfo(id: 'aufgaben', title: 'Aufgaben', icon: Icons.check_box, defaultSize: TileSize.small),
  TileInfo(
    id: 'ausgaben',
    title: 'Ausgaben',
    icon: Icons.bar_chart,
    onPhone: false,
    sizes: [TileSize.wide, TileSize.large],
  ),
];

const small = TileSize.small;
const wide = TileSize.wide;
const large = TileSize.large;

void main() {
  group('Anordnung', () {
    test('ohne gespeicherte Anordnung: Katalog mit Standard je Geräteklasse', () {
      expect(resolveLayout(null, catalog, DeviceClass.phone), const [
        TileSetting(id: 'kalender', on: true, size: wide),
        TileSetting(id: 'aufgaben', on: true, size: small),
        TileSetting(id: 'ausgaben', on: false, size: wide),
      ]);
      expect(resolveLayout(null, catalog, DeviceClass.desktop).last, const TileSetting(id: 'ausgaben', on: true, size: wide));
    });

    test('gespeicherte Reihenfolge bleibt, Unbekanntes fällt weg, Neues kommt ans Ende', () {
      final layout = resolveLayout(
        const [
          TileSetting(id: 'aufgaben', on: false),
          TileSetting(id: 'gibtsnichtmehr', on: true),
          TileSetting(id: 'aufgaben', on: true),
          TileSetting(id: 'kalender', on: true, size: large),
        ],
        catalog,
        DeviceClass.phone,
      );
      expect(layout, const [
        TileSetting(id: 'aufgaben', on: false, size: small),
        TileSetting(id: 'kalender', on: true, size: large),
        TileSetting(id: 'ausgaben', on: false, size: wide),
      ]);
    });

    test('fehlende oder unerlaubte Größe wird zur Standardgröße', () {
      final layout = resolveLayout(
        const [TileSetting(id: 'ausgaben', on: true, size: small), TileSetting(id: 'kalender', on: true)],
        catalog,
        DeviceClass.phone,
      );
      expect(layout.take(2), const [
        TileSetting(id: 'ausgaben', on: true, size: wide),
        TileSetting(id: 'kalender', on: true, size: wide),
      ]);
    });

    test('JSON: kaputt ergibt leer, Größe hin und zurück, alte Einträge ohne Größe', () {
      expect(decodeTiles('nicht json'), isEmpty);
      expect(decodeTiles('[{"id": "kalender"}, {"x": 1}]'), const [TileSetting(id: 'kalender', on: true)]);
      expect(decodeTiles('[{"id": "a", "on": true, "size": "riesig"}]'), const [TileSetting(id: 'a', on: true)]);
      const tiles = [TileSetting(id: 'a', on: false, size: large), TileSetting(id: 'b', on: true)];
      expect(decodeTiles(encodeTiles(tiles)), tiles);
      expect(encodeTiles(const [TileSetting(id: 'b', on: true)]), '[{"id":"b","on":true}]');
    });
  });

  group('Raster', () {
    List<GridSlot> pack(List<(String, TileSize)> tiles, int columns) =>
        packGrid([for (final (id, size) in tiles) GridItem(id, size.colSpan, size.rowSpan)], columns).slots;

    test('Spalten und Zellhöhe je Breite', () {
      expect([gridColumnsFor(380), gridColumnsFor(800), gridColumnsFor(1300)], [2, 3, 4]);
      expect(cellHeightFor(100), 140);
      expect(cellHeightFor(250), 155);
      expect(cellHeightFor(400), 180);
    });

    test('dicht gepackt: kleine Kachel füllt die Lücke neben einer breiten', () {
      expect(pack([('a', small), ('b', wide), ('c', small)], 2), const [
        GridSlot(id: 'a', col: 0, row: 0, colSpan: 1, rowSpan: 1),
        GridSlot(id: 'b', col: 0, row: 1, colSpan: 2, rowSpan: 1),
        GridSlot(id: 'c', col: 1, row: 0, colSpan: 1, rowSpan: 1),
      ]);
    });

    test('große Kachel belegt 2×2, daneben stapeln sich kleine', () {
      final placement = packGrid(
        [for (final (id, size) in [('g', large), ('a', small), ('b', small), ('c', small)]) GridItem(id, size.colSpan, size.rowSpan)],
        3,
      );
      expect(placement.slots, const [
        GridSlot(id: 'g', col: 0, row: 0, colSpan: 2, rowSpan: 2),
        GridSlot(id: 'a', col: 2, row: 0, colSpan: 1, rowSpan: 1),
        GridSlot(id: 'b', col: 2, row: 1, colSpan: 1, rowSpan: 1),
        GridSlot(id: 'c', col: 0, row: 2, colSpan: 3, rowSpan: 1),
      ]);
      expect(placement.rows, 3);
    });

    test('freier Platz rechts geht an die Kachel davor, Lücken in der Mitte nicht', () {
      // 3 Spalten: breite Kacheln bekommen die dritte Spalte dazu.
      expect(pack([('a', wide), ('b', wide)], 3), const [
        GridSlot(id: 'a', col: 0, row: 0, colSpan: 3, rowSpan: 1),
        GridSlot(id: 'b', col: 0, row: 1, colSpan: 3, rowSpan: 1),
      ]);
      // 4 Spalten: klein, breit, Rest der Zeile geht an „b“.
      expect(pack([('a', small), ('b', wide), ('c', large)], 4), const [
        GridSlot(id: 'a', col: 0, row: 0, colSpan: 1, rowSpan: 1),
        GridSlot(id: 'b', col: 1, row: 0, colSpan: 3, rowSpan: 1),
        GridSlot(id: 'c', col: 0, row: 1, colSpan: 4, rowSpan: 2),
      ]);
      // Große Kachel links, rechts nur oben eine kleine: die bleibt klein,
      // weil darunter nichts frei wird, was rechts von ihr läge.
      expect(pack([('g', large), ('a', small)], 3), const [
        GridSlot(id: 'g', col: 0, row: 0, colSpan: 2, rowSpan: 2),
        GridSlot(id: 'a', col: 2, row: 0, colSpan: 1, rowSpan: 1),
      ]);
    });

    test('zu breite Kachel wird auf die Spaltenzahl gekürzt', () {
      expect(pack([('a', wide)], 1).single, const GridSlot(id: 'a', col: 0, row: 0, colSpan: 1, rowSpan: 1));
      expect(packGrid(const [], 4).rows, 0);
    });

    test('Verschieben: nimmt den Platz der Zielkachel ein', () {
      const tiles = [
        TileSetting(id: 'a', on: true),
        TileSetting(id: 'b', on: true),
        TileSetting(id: 'x', on: false),
        TileSetting(id: 'c', on: true),
      ];
      List<String> ids(List<TileSetting> list) => [for (final t in list) t.id];
      expect(ids(moveTile(tiles, 'a', 'c')), ['b', 'x', 'c', 'a']);
      expect(ids(moveTile(tiles, 'c', 'a')), ['c', 'a', 'b', 'x']);
      expect(identical(moveTile(tiles, 'a', 'a'), tiles), isTrue);
      expect(identical(moveTile(tiles, 'a', 'fehlt'), tiles), isTrue);
      expect(neighbourOf(tiles, 'b', forward: true), 'c');
      expect(neighbourOf(tiles, 'a', forward: false), isNull);
      expect(neighbourOf(tiles, 'x', forward: true), isNull);
    });
  });

  group('Bearbeiten', () {
    late List<List<TileSetting>> changes;
    const layout = [
      TileSetting(id: 'kalender', on: true, size: wide),
      TileSetting(id: 'aufgaben', on: true, size: small),
      TileSetting(id: 'ausgaben', on: false, size: wide),
    ];

    Future<void> pumpGrid(WidgetTester tester, {bool editing = true}) async {
      changes = [];
      tester.view.physicalSize = const Size(400, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        theme: buildLifeosTheme(Brightness.light),
        home: Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              DashboardGrid(
                layout: layout,
                catalog: catalog,
                editing: editing,
                onChanged: changes.add,
                tileBuilder: (context, id, size) => DashboardCard(
                  title: id,
                  icon: Icons.star,
                  onTap: () {},
                  child: Text(size.name),
                ),
              ),
            ],
          ),
        ),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('zeigt nur sichtbare Kacheln in ihrer Größe', (tester) async {
      await pumpGrid(tester, editing: false);
      expect(find.text('kalender'), findsOneWidget);
      expect(find.text('ausgaben'), findsNothing);
      // „aufgaben“ ist klein, steht aber allein in der Zeile und wird
      // bis zum Rand verbreitert.
      expect(tester.getSize(find.byType(Card).first).width, closeTo(376, 0.5));
      expect(tester.getSize(find.byType(Card).last).width, closeTo(376, 0.5));
      expect(find.text('small'), findsOneWidget);
      expect(find.byTooltip('Ausblenden'), findsNothing);
    });

    testWidgets('× blendet aus, Größen-Knopf wechselt zur nächsten Größe', (tester) async {
      await pumpGrid(tester);
      await tester.tap(find.byTooltip('Ausblenden').first);
      expect(changes.single.first, const TileSetting(id: 'kalender', on: false, size: wide));
      await tester.tap(find.byTooltip('Größe: Breit'));
      expect(changes.last.first, const TileSetting(id: 'kalender', on: true, size: large));
    });

    testWidgets('Menü: Größe wählen und nach hinten schieben', (tester) async {
      await pumpGrid(tester);
      await tester.tap(find.text('kalender'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Klein'));
      await tester.pumpAndSettle();
      expect(changes.single.first.size, small);

      await tester.tap(find.text('kalender'));
      await tester.pumpAndSettle();
      expect(tester.widget<ListTile>(find.widgetWithText(ListTile, 'Nach vorne')).enabled, isFalse);
      await tester.tap(find.text('Nach hinten'));
      await tester.pumpAndSettle();
      expect([for (final t in changes.last) t.id], ['aufgaben', 'kalender', 'ausgaben']);
    });

    testWidgets('lang drücken und auf eine andere Kachel ziehen', (tester) async {
      await pumpGrid(tester);
      final gesture = await tester.startGesture(tester.getCenter(find.text('aufgaben')));
      await tester.pump(const Duration(milliseconds: 400));
      await gesture.moveTo(tester.getCenter(find.text('kalender')) + const Offset(0, 5));
      await tester.pump();
      await gesture.moveTo(tester.getCenter(find.text('kalender').first));
      await tester.pump();
      await gesture.up();
      await tester.pumpAndSettle();
      expect([for (final t in changes.single) t.id], ['aufgaben', 'kalender', 'ausgaben']);
    });

    testWidgets('Kachel hinzufügen holt eine ausgeblendete ans Ende', (tester) async {
      await pumpGrid(tester, editing: false);
      final context = tester.element(find.byType(DashboardGrid));
      showAddTileSheet(context, layout: layout, catalog: catalog, onChanged: changes.add);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ausgaben'));
      await tester.pumpAndSettle();
      expect(changes.single.last, const TileSetting(id: 'ausgaben', on: true, size: wide));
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
}
