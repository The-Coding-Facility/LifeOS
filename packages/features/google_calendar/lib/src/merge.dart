import 'mapping.dart';

/// Ein Konflikt in einer Feldgruppe: beide Seiten haben sie verschieden
/// geändert. [losing] sind die lokalen Spalten der unterlegenen Fassung.
class GroupConflict {
  const GroupConflict({required this.losing, required this.googleLost});

  final Map<String, Object?> losing;

  /// `true`: Google hat verloren, LifeOS wird hochgeladen.
  final bool googleLost;
}

/// Ergebnis des Drei-Wege-Abgleichs eines Termins.
class MergeResult {
  const MergeResult({required this.applyLocally, required this.pushGroups, required this.conflicts});

  /// Gruppen, die lokal mit Googles Werten überschrieben werden.
  final LocalGroups applyLocally;

  /// Gruppen, die zu Google hochgeladen werden.
  final Set<String> pushGroups;
  final Map<String, GroupConflict> conflicts;

  bool get isEmpty => applyLocally.isEmpty && pushGroups.isEmpty && conflicts.isEmpty;
}

/// Drei-Wege-Abgleich je Feldgruppe.
///
/// [local] sind die aktuellen lokalen Spalten, [base] der zuletzt
/// abgeglichene Stand in lokaler Form (`null` = noch nie abgeglichen),
/// [google] Googles aktuelle Fassung in lokaler Form, [googleChanged] die
/// Gruppen, die Google seit [base] geändert hat (in Google-Form verglichen).
///
/// Ändert nur eine Seite, gewinnt sie. Ändern beide Seiten eine Gruppe
/// verschieden, gewinnt die spätere Änderung ([localTimes] je Gruppe gegen
/// [googleUpdated]); die andere Fassung wird ein Konflikt.
MergeResult mergeEvent({
  required LocalGroups local,
  required LocalGroups? base,
  required LocalGroups google,
  required Set<String> googleChanged,
  required Map<String, DateTime> localTimes,
  required DateTime googleUpdated,
}) {
  final apply = <String, Map<String, Object?>>{};
  final push = <String>{};
  final conflicts = <String, GroupConflict>{};
  for (final group in googleGroups) {
    final localChanged = base == null || !sameLocalGroup(group, local[group], base[group]);
    final remoteChanged = base == null || googleChanged.contains(group);
    if (!localChanged && !remoteChanged) continue;
    if (sameLocalGroup(group, local[group], google[group])) continue;
    if (remoteChanged && !localChanged) {
      apply[group] = google[group] ?? const {};
    } else if (localChanged && !remoteChanged) {
      push.add(group);
    } else {
      final localTime = localTimes[group];
      final localWins = localTime != null && localTime.isAfter(googleUpdated);
      if (localWins) {
        push.add(group);
        conflicts[group] = GroupConflict(losing: google[group] ?? const {}, googleLost: true);
      } else {
        apply[group] = google[group] ?? const {};
        conflicts[group] = GroupConflict(losing: local[group] ?? const {}, googleLost: false);
      }
    }
  }
  return MergeResult(applyLocally: apply, pushGroups: push, conflicts: conflicts);
}
