import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_google_calendar/lifeos_google_calendar.dart';

void main() {
  LocalGroups groups({String title = 'Zahnarzt', String? location, int start = 1000}) => {
        'title': {'title': title},
        'details': {'description': null, 'location': location},
        'time': {'all_day': false, 'start_at': start, 'end_at': start + 3600000},
        'recurrence': {'recurrence': null, 'exdates': '[]'},
      };

  final early = DateTime.utc(2026, 12, 1, 8);
  final late = DateTime.utc(2026, 12, 1, 9);

  test('nur Google geändert: lokal übernehmen', () {
    final result = mergeEvent(
      local: groups(),
      base: groups(),
      google: groups(title: 'Zahnarzt Dr. Weiß'),
      googleChanged: {'title'},
      localTimes: const {},
      googleUpdated: late,
    );
    expect(result.applyLocally, {'title': {'title': 'Zahnarzt Dr. Weiß'}});
    expect(result.pushGroups, isEmpty);
    expect(result.conflicts, isEmpty);
  });

  test('nur lokal geändert: hochladen', () {
    final result = mergeEvent(
      local: groups(location: 'Praxis'),
      base: groups(),
      google: groups(),
      googleChanged: const {},
      localTimes: {'details': late},
      googleUpdated: early,
    );
    expect(result.pushGroups, {'details'});
    expect(result.applyLocally, isEmpty);
  });

  test('beide gleich geändert: nichts zu tun', () {
    final result = mergeEvent(
      local: groups(title: 'Neu'),
      base: groups(),
      google: groups(title: 'Neu'),
      googleChanged: {'title'},
      localTimes: {'title': late},
      googleUpdated: early,
    );
    expect(result.isEmpty, isTrue);
  });

  test('beide verschieden: spätere Änderung gewinnt, andere wird Konflikt', () {
    final localWins = mergeEvent(
      local: groups(title: 'Lokal'),
      base: groups(),
      google: groups(title: 'Google'),
      googleChanged: {'title'},
      localTimes: {'title': late},
      googleUpdated: early,
    );
    expect(localWins.pushGroups, {'title'});
    expect(localWins.conflicts['title']!.googleLost, isTrue);
    expect(localWins.conflicts['title']!.losing, {'title': 'Google'});

    final googleWins = mergeEvent(
      local: groups(title: 'Lokal'),
      base: groups(),
      google: groups(title: 'Google'),
      googleChanged: {'title'},
      localTimes: {'title': early},
      googleUpdated: late,
    );
    expect(googleWins.applyLocally, {'title': {'title': 'Google'}});
    expect(googleWins.conflicts['title']!.googleLost, isFalse);
    expect(googleWins.conflicts['title']!.losing, {'title': 'Lokal'});
  });

  test('verschiedene Gruppen auf beiden Seiten: beides ohne Konflikt', () {
    final result = mergeEvent(
      local: groups(location: 'Praxis'),
      base: groups(),
      google: groups(start: 5000),
      googleChanged: {'time'},
      localTimes: {'details': late},
      googleUpdated: late,
    );
    expect(result.pushGroups, {'details'});
    expect(result.applyLocally.keys, ['time']);
    expect(result.conflicts, isEmpty);
  });

  test('ohne bisherigen Stand: Unterschiede nach Zeit, Gleiches bleibt', () {
    final result = mergeEvent(
      local: groups(title: 'Lokal'),
      base: null,
      google: groups(title: 'Google'),
      googleChanged: const {},
      localTimes: {'title': early},
      googleUpdated: late,
    );
    expect(result.applyLocally.keys, ['title']);
    expect(result.pushGroups, isEmpty);
  });
}
