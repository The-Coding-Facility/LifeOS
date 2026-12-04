import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_tasks/lifeos_tasks.dart';

void main() {
  final created = DateTime(2026, 11, 1);
  TaskItem task(String id, {DateTime? doneAt, String? due}) => TaskItem(
        id: id,
        title: id,
        done: doneAt != null,
        createdAt: created,
        doneAt: doneAt,
        dueDate: due,
      );
  // Mittwoch, 2.12.2026, mittags.
  final now = DateTime(2026, 12, 2, 12);

  test('erledigte Aufgaben je Tag, alte und offene zählen nicht', () {
    final counts = tasksDonePerDay([
      task('a', doneAt: DateTime(2026, 12, 2, 8)),
      task('b', doneAt: DateTime(2026, 12, 2, 23, 59)),
      task('c', doneAt: DateTime(2026, 11, 26, 9)),
      task('d', doneAt: DateTime(2026, 11, 25, 9)),
      task('e', due: '2026-12-02'),
    ], now);
    expect(counts, [1, 0, 0, 0, 0, 0, 2]);
    expect(tasksDonePerDay(const [], now, days: 14), hasLength(14));
  });

  test('Fortschritt heute: heute erledigt gegen heute oder früher fällig', () {
    final progress = todayProgress([
      task('heute erledigt', doneAt: DateTime(2026, 12, 2, 9)),
      task('gestern erledigt', doneAt: DateTime(2026, 12, 1, 9)),
      task('überfällig', due: '2026-11-30'),
      task('heute fällig', due: '2026-12-02'),
      task('morgen fällig', due: '2026-12-03'),
      task('ohne Datum'),
    ], now);
    expect(progress, (done: 1, total: 3));
  });

  test('offene Aufgaben: fällige zuerst nach Datum, dann ohne Datum', () {
    final sorted = openTasksByDue([
      task('ohne'),
      task('später', due: '2026-12-10'),
      task('erledigt', doneAt: now),
      task('früher', due: '2026-12-01'),
    ]);
    expect([for (final t in sorted) t.id], ['früher', 'später', 'ohne']);
  });
}
