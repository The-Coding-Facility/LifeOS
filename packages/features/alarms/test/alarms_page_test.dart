import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

void main() {
  // Samstag, 28.11.2026, 21:00.
  final now = DateTime(2026, 11, 28, 21);

  Widget scope(Widget child) => ProviderScope(overrides: [
        alarmsProvider.overrideWith(
          (ref) => Stream.value(const [
            AlarmItem(id: 'a', label: 'Aufstehen', hour: 7, weekdays: {1, 2, 3, 4, 5}, lightMinutes: 10),
            AlarmItem(id: 'b', hour: 9, minute: 30, enabled: false),
          ]),
        ),
        alarmDeviceChoicesProvider.overrideWith(
          (ref) => Stream.value(const [AlarmDeviceChoice(id: 'handy', name: 'Handy', isThisDevice: true)]),
        ),
      ], child: MaterialApp(theme: buildLifeosTheme(Brightness.light), home: child));

  testWidgets('Liste zeigt Zeit, Wiederholung und wann es klingelt', (tester) async {
    await tester.pumpWidget(scope(AlarmsPage(clock: () => now)));
    await tester.pumpAndSettle();
    expect(find.text('07:00'), findsOneWidget);
    expect(find.text('Aufstehen · Mo–Fr · Licht 10 Min'), findsOneWidget);
    expect(find.text('klingelt in 1 T 10 Std'), findsOneWidget);
    expect(find.text('Wecker · Einmalig'), findsOneWidget);
    expect(find.text('aus'), findsOneWidget);
    expect(find.text('Nächster Wecker in 1 T 10 Std'), findsOneWidget);
  });

  testWidgets('Kachel zeigt den nächsten Wecker', (tester) async {
    await tester.pumpWidget(scope(Scaffold(body: NextAlarmTile(onOpen: () {}, clock: () => now))));
    await tester.pumpAndSettle();
    expect(find.text('07:00'), findsOneWidget);
    expect(find.text('Mo · Aufstehen'), findsOneWidget);
    expect(find.text('in 1 T 10 Std'), findsOneWidget);
  });

  testWidgets('Klingelansicht ruft Aus und Schlummern', (tester) async {
    var stopped = false;
    var snoozed = false;
    final alarm = PlannedAlarm(
      intId: 1,
      alarmId: 'a',
      kind: AlarmKind.ring,
      at: DateTime(2026, 11, 30, 7),
      ringAt: DateTime(2026, 11, 30, 7),
      label: 'Aufstehen',
      tone: const SystemTone(),
    );
    await tester.pumpWidget(MaterialApp(
      home: RingView(alarm: alarm, onStop: () => stopped = true, onSnooze: () => snoozed = true),
    ));
    expect(find.text('07:00'), findsOneWidget);
    await tester.tap(find.text('Schlummern (9 Min)'));
    await tester.tap(find.text('Aus'));
    expect(snoozed, isTrue);
    expect(stopped, isTrue);
  });

  test('Licht wird bis zum Klingeln heller', () {
    final alarm = PlannedAlarm(
      intId: 1,
      alarmId: 'a',
      kind: AlarmKind.light,
      at: DateTime(2026, 11, 30, 6, 50),
      ringAt: DateTime(2026, 11, 30, 7),
      label: 'Aufstehen',
      tone: const SystemTone(),
      lightMinutes: 10,
    );
    expect(LightView.progressAt(alarm, DateTime(2026, 11, 30, 6, 50)), 0);
    expect(LightView.progressAt(alarm, DateTime(2026, 11, 30, 6, 55)), 0.5);
    expect(LightView.progressAt(alarm, DateTime(2026, 11, 30, 7, 5)), 1);
  });
}
