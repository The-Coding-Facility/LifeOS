import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_finance/lifeos_finance.dart';

void main() {
  testWidgets('Ausgaben-Kachel zeigt den Durchschnitt der fertigen Monate', (tester) async {
    FinanceEntry expense(String id, DateTime date, int cents) =>
        FinanceEntry(id: id, kind: EntryKind.expense, amountCents: cents, title: id, date: date);
    await tester.pumpWidget(ProviderScope(
      overrides: [
        financeEntriesProvider.overrideWith(
          (ref) => Stream.value([
            expense('a', DateTime(2026, 10, 3), 30000),
            expense('b', DateTime(2026, 11, 3), 50000),
            expense('c', DateTime(2026, 12, 1), 9999),
          ]),
        ),
      ],
      child: MaterialApp(
        theme: buildLifeosTheme(Brightness.light),
        home: Scaffold(body: ExpensesTrendTile(onOpen: () {}, clock: () => DateTime(2026, 12, 2))),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Ausgaben je Monat'), findsOneWidget);
    expect(find.textContaining('Ø der letzten 5 Monate'), findsOneWidget);
    expect(find.textContaining('160,00'), findsOneWidget);
  });
}
