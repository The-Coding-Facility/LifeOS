import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

void main() {
  Widget host(Widget child, {Size size = const Size(170, 100), Brightness brightness = Brightness.light}) => MaterialApp(
        theme: buildLifeosTheme(brightness),
        home: Scaffold(
          body: Align(
            alignment: Alignment.topLeft,
            child: SizedBox(width: size.width, height: size.height, child: child),
          ),
        ),
      );

  test('Kachelgrößen: Spalten und Zeilen, Namen', () {
    expect([for (final s in TileSize.values) (s.colSpan, s.rowSpan)], [(1, 1), (2, 1), (2, 2)]);
    expect(TileSize.byName('large'), TileSize.large);
    expect(TileSize.byName('riesig'), isNull);
    expect(TileSize.byName(null), isNull);
  });

  final charts = <String, Widget>{
    'Ring': const RingGauge(ratio: 0.6, center: '3/5', caption: 'heute'),
    'Ring über 100 %': const RingGauge(ratio: 1.7, center: '120 %'),
    'Ring ohne Wert': const RingGauge(ratio: double.nan),
    'Donut': const DonutChart(
      segments: [
        DonutSegment(value: 300, color: Colors.teal, label: 'Essen'),
        DonutSegment(value: 100, color: Colors.orange, label: 'Freizeit'),
        DonutSegment(value: 0, color: Colors.red, label: 'Leer'),
      ],
      center: '400 €',
    ),
    'Donut leer': const DonutChart(segments: []),
    'Sparkline': const Sparkline(values: [3, 5, 4, 8, 7]),
    'Sparkline ein Wert': const Sparkline(values: [3]),
    'Sparkline leer': const Sparkline(values: []),
    'Balken': const MiniBars(values: [0, 2, 5, 1, 0, 3, 4], labels: ['M', 'D', 'M', 'D', 'F', 'S', 'S']),
    'Balken ohne Werte': const MiniBars(values: [0, 0, 0]),
    'Kästchen': HeatmapGrid(days: [for (var i = 0; i < 180; i++) i % 5 == 0 ? null : (i % 4) / 3]),
    'Kästchen leer': const HeatmapGrid(days: []),
  };

  for (final entry in charts.entries) {
    for (final size in const [Size(170, 100), Size(60, 40), Size(4, 4)]) {
      testWidgets('${entry.key} in ${size.width.toInt()}×${size.height.toInt()} ohne Fehler', (tester) async {
        await tester.pumpWidget(host(entry.value, size: size));
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('Diagramme ohne Höhenvorgabe in einer Spalte', (tester) async {
    await tester.pumpWidget(host(
      const SingleChildScrollView(
        child: Column(children: [
          Sparkline(values: [1, 2, 3]),
          MiniBars(values: [1, 2]),
          HeatmapGrid(days: [1, 0, null]),
          SizedBox(height: 60, child: RingGauge(ratio: 0.5)),
        ]),
      ),
      size: const Size(300, 600),
    ));
    expect(tester.takeException(), isNull);
  });

  testWidgets('Kachelrahmen: Titel, Kennzahl, Antippen, Liste ohne Überlauf', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(host(
      DashboardCard(
        title: 'Aufgaben',
        icon: Icons.check_box_outlined,
        trailing: const Text('7 offen'),
        onTap: () => tapped++,
        child: TileList(children: [
          for (var i = 0; i < 20; i++) TileRow(text: 'Aufgabe Nummer $i mit langem Titel', trailing: 'Mo'),
        ]),
      ),
      size: const Size(170, 140),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('Aufgaben'), findsOneWidget);
    await tester.tap(find.text('Aufgaben'));
    expect(tapped, 1);

    await tester.pumpWidget(host(
      const DashboardCard(
        title: 'Kontostand',
        icon: Icons.account_balance_wallet_outlined,
        child: KpiValue(value: '12.345,67 €', label: 'Kontostand', detail: 'Ausgaben im Dezember: 820,00 €'),
      ),
      size: const Size(170, 140),
      brightness: Brightness.dark,
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('12.345,67 €'), findsOneWidget);
  });

  testWidgets('Kachelrahmen in einer Liste bekommt eine feste Höhe', (tester) async {
    await tester.pumpWidget(host(
      ListView(children: const [
        DashboardCard(title: 'A', icon: Icons.star, child: TileMessage('Noch keine Daten')),
      ]),
      size: const Size(300, 600),
    ));
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(Card)).height, 180);
  });

  testWidgets('Ring nennt seinen Wert für Screenreader', (tester) async {
    await tester.pumpWidget(host(const RingGauge(ratio: 0.6, center: '3/5', semanticLabel: '3 von 5 erledigt')));
    expect(find.bySemanticsLabel('3 von 5 erledigt'), findsOneWidget);
  });
}
