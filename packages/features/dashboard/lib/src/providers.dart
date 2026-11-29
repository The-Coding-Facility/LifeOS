import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dashboard_repository.dart';
import 'layout.dart';

/// Wird in `main()` mit der echten Instanz überschrieben.
final dashboardRepositoryProvider = Provider<DashboardRepository>(
  (ref) => throw UnimplementedError('dashboardRepositoryProvider muss in main() überschrieben werden.'),
);

/// Gespeicherte Anordnung je Geräteklasse, `null` = Standard.
final storedLayoutProvider = StreamProvider.family<List<TileSetting>?, DeviceClass>(
  (ref, deviceClass) => ref.watch(dashboardRepositoryProvider).watch(deviceClass),
);
