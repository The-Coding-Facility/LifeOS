import 'dart:async';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_alarms/lifeos_alarms.dart';
import 'package:lifeos_app/src/appearance.dart';
import 'package:lifeos_app/src/screen_off.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

class _FakeControl implements ScreenControl {
  final calls = <String>[];

  @override
  Future<void> darken() async {
    calls.add('dunkel');
  }

  @override
  Future<void> restore({required bool alarmTakesOver}) async {
    calls.add(alarmTakesOver ? 'an für Wecker' : 'an');
  }
}

PlannedAlarm _alarm(AlarmKind kind) => PlannedAlarm(
      intId: 1,
      alarmId: 'a',
      kind: kind,
      at: DateTime(2026, 12, 5, 6, 10),
      ringAt: DateTime(2026, 12, 5, 6, 30),
      label: 'Aufstehen',
      tone: const SystemTone(),
    );

void main() {
  group('Erscheinungsbild', () {
    test('unbekannte oder fehlende Werte gelten als System', () {
      expect(ThemeChoice.parse('dark'), ThemeChoice.dark);
      expect(ThemeChoice.parse('lila'), ThemeChoice.system);
      expect(ThemeChoice.parse(null), ThemeChoice.system);
      expect(ThemeChoice.light.mode, ThemeMode.light);
    });

    test('Wahl wird gespeichert und beim nächsten Start gelesen', () async {
      final db = LifeosDatabase(NativeDatabase.memory());
      addTearDown(db.close);
      final meta = LocalMetaStore(db);
      final first = await AppearanceStore.load(meta);
      expect(first.initial, ThemeChoice.system);

      final container = ProviderContainer(overrides: [appearanceStoreProvider.overrideWithValue(first)]);
      addTearDown(container.dispose);
      await container.read(themeChoiceProvider.notifier).toggle(Brightness.light);
      expect(container.read(themeChoiceProvider), ThemeChoice.dark);

      expect((await AppearanceStore.load(meta)).initial, ThemeChoice.dark);
      await meta.set(AppearanceStore.key, 'kaputt');
      expect((await AppearanceStore.load(meta)).initial, ThemeChoice.system);
    });

    testWidgets('Sonne/Mond-Knopf schaltet zwischen Hell und Dunkel', (tester) async {
      await tester.pumpWidget(ProviderScope(
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: buildLifeosTheme(Brightness.light),
            darkTheme: buildLifeosTheme(Brightness.dark),
            themeMode: ref.watch(themeChoiceProvider).mode,
            home: const Scaffold(body: Center(child: ThemeToggleButton())),
          ),
        ),
      ));
      await tester.tap(find.byTooltip('Dunkles Design'));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(ThemeToggleButton))).brightness, Brightness.dark);
      await tester.tap(find.byTooltip('Helles Design'));
      await tester.pumpAndSettle();
      expect(Theme.of(tester.element(find.byType(ThemeToggleButton))).brightness, Brightness.light);
    });
  });

  group('Display aus', () {
    test('Lichtphase beendet es, ohne Helligkeit und Wachhalten zurückzusetzen', () async {
      final control = _FakeControl();
      final ringing = StreamController<PlannedAlarm?>();
      final controller = ScreenOffController(control: control, ringing: ringing.stream);
      addTearDown(() async {
        controller.dispose();
        await ringing.close();
      });

      await controller.turnOff();
      expect(controller.active, isTrue);
      ringing.add(_alarm(AlarmKind.notify));
      await Future<void>.delayed(Duration.zero);
      expect(controller.active, isTrue, reason: 'Erinnerungen wecken das Display nicht');

      ringing.add(_alarm(AlarmKind.light));
      await Future<void>.delayed(Duration.zero);
      expect(controller.active, isFalse);
      expect(control.calls, ['dunkel', 'an für Wecker']);

      // Solange der Wecker läuft, bleibt das Display an.
      await controller.turnOff();
      expect(controller.active, isFalse);

      ringing.add(null);
      await Future<void>.delayed(Duration.zero);
      await controller.turnOff();
      expect(controller.active, isTrue);
      await controller.wake();
      await controller.wake();
      expect(control.calls, ['dunkel', 'an für Wecker', 'dunkel', 'an']);
    });

    testWidgets('Knopf macht schwarz, Antippen holt die App zurück', (tester) async {
      final control = _FakeControl();
      final controller = ScreenOffController(control: control);
      addTearDown(controller.dispose);
      await tester.pumpWidget(ProviderScope(
        overrides: [screenOffProvider.overrideWithValue(controller)],
        child: MaterialApp(
          home: const Scaffold(body: Center(child: ScreenOffButton())),
          builder: (context, child) => Stack(children: [child!, const ScreenOffOverlay()]),
        ),
      ));
      expect(find.bySemanticsLabel('Display aus. Antippen zum Einschalten.'), findsNothing);
      await tester.tap(find.byTooltip('Display aus'));
      await tester.pump();
      expect(controller.active, isTrue);
      expect(find.bySemanticsLabel('Display aus. Antippen zum Einschalten.'), findsOneWidget);

      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      expect(controller.active, isFalse);
      expect(control.calls, ['dunkel', 'an']);
      expect(find.bySemanticsLabel('Display aus. Antippen zum Einschalten.'), findsNothing);
    });
  });
}
