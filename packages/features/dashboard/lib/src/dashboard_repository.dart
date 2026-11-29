import 'package:drift/drift.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'layout.dart';

/// Gespeicherte Anordnungen der Übersicht, eine je Geräteklasse,
/// synchronisiert.
class DashboardRepository {
  DashboardRepository(this._db, ChangeRecorder recorder) : _writer = RecordWriter(_db, recorder);

  final LifeosDatabase _db;
  final RecordWriter _writer;

  static const _entity = 'dashboard_layouts';

  /// `null`, solange für [deviceClass] nichts gespeichert ist.
  Stream<List<TileSetting>?> watch(DeviceClass deviceClass) {
    final query = _db.select(_db.dashboardLayouts)
      ..where((l) => l.id.equals(deviceClass.key) & l.deletedHlc.isNull());
    return query.watchSingleOrNull().map((row) => row == null ? null : decodeTiles(row.tiles));
  }

  Future<void> save(DeviceClass deviceClass, List<TileSetting> tiles) {
    return _db.transaction(() async {
      final json = encodeTiles(tiles);
      final row = await (_db.select(_db.dashboardLayouts)..where((l) => l.id.equals(deviceClass.key))).getSingleOrNull();
      final groups = {
        'tiles': {'tiles': json},
      };
      if (row == null) {
        await _writer.insert(_entity, _db.dashboardLayouts, deviceClass.key, groups);
      } else if (row.deletedHlc != null) {
        await _writer.revive(_entity, _db.dashboardLayouts, deviceClass.key, groups);
      } else if (row.tiles != json) {
        await _writer.update(_entity, _db.dashboardLayouts, deviceClass.key, groups);
      }
    });
  }

  /// Zurück zur Standard-Anordnung (auf allen Geräten dieser Klasse).
  Future<void> reset(DeviceClass deviceClass) =>
      _db.transaction(() => _writer.delete(_entity, _db.dashboardLayouts, deviceClass.key));
}
