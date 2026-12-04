import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/src/dashboard_page.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import 'support/sample_world.dart';

/// Jede Kachel in jeder Größe, in der kleinsten Handy-Zelle und der größten
/// PC-Zelle, mit und ohne Daten: nichts darf über den Rand laufen.
void main() {
  const cells = [Size(170, 140), Size(330, 180)];

  for (final withData in [true, false]) {
    for (final tile in dashboardCatalog) {
      testWidgets('${tile.title} ${withData ? 'mit' : 'ohne'} Daten passt in jede Größe', (tester) async {
        for (final brightness in Brightness.values) {
          for (final size in tile.sizes) {
            for (final cell in cells) {
              final width = size.colSpan * cell.width + (size.colSpan - 1) * dashboardGap;
              final height = size.rowSpan * cell.height + (size.rowSpan - 1) * dashboardGap;
              await tester.pumpWidget(sampleScope(
                withData: withData,
                MaterialApp(
                  theme: buildLifeosTheme(brightness),
                  home: Scaffold(
                    body: Align(
                      alignment: Alignment.topLeft,
                      child: SizedBox(
                        width: width,
                        height: height,
                        child: Builder(builder: (context) => buildDashboardTile(context, tile.id, size)),
                      ),
                    ),
                  ),
                ),
              ));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull, reason: '${tile.id} ${size.name} in $cell');
              expect(find.byType(Card), findsWidgets, reason: tile.id);
            }
          }
        }
      });
    }
  }

  testWidgets('Übersicht: Raster am Handy, Bearbeiten an und aus', (tester) async {
    tester.view.physicalSize = const Size(412, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleScope(
      MaterialApp(theme: buildLifeosTheme(Brightness.light), home: const DashboardPage(deviceClass: DeviceClass.phone)),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Nächster Wecker'), findsOneWidget);
    expect(find.text('Erledigte Aufgaben'), findsOneWidget);
    // Nur am PC sichtbar.
    expect(find.text('Ausgaben je Monat'), findsNothing);

    await tester.tap(find.byTooltip('Übersicht anpassen'));
    await tester.pumpAndSettle();
    expect(find.text('Anpassen'), findsOneWidget);
    expect(find.byTooltip('Ausblenden'), findsWidgets);
    await tester.tap(find.text('Fertig'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Ausblenden'), findsNothing);
  });

  testWidgets('Übersicht am PC zeigt auch die Kennzahl-Kacheln', (tester) async {
    tester.view.physicalSize = const Size(1400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sampleScope(
      MaterialApp(theme: buildLifeosTheme(Brightness.dark), home: const DashboardPage(deviceClass: DeviceClass.desktop)),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Ausgaben je Monat'), findsOneWidget);
    expect(find.text('Gewicht & Training'), findsOneWidget);
  });
}
