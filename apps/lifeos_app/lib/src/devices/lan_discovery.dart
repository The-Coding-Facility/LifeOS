import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:bonsoir/bonsoir.dart';
import 'package:flutter/foundation.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

/// Meldet dieses Gerät im WLAN an (mDNS, `_lifeos._tcp`) und gibt gefundene
/// LifeOS-Geräte an den Sync weiter. Fehler stören den Sync nie; ohne
/// Finden bleibt die eingetippte Adresse.
class LanDiscovery {
  LanDiscovery(this._sync);

  final SyncService _sync;

  /// Zufälliger Dienstname je App-Start, nie der Gerätename.
  final String serviceName =
      'LifeOS-${List.generate(6, (_) => Random.secure().nextInt(16).toRadixString(16)).join()}';

  BonsoirBroadcast? _broadcast;
  BonsoirDiscovery? _discovery;
  StreamSubscription<void>? _changes;
  StreamSubscription<BonsoirDiscoveryEvent>? _events;
  Future<void> _pending = Future<void>.value();

  static bool get supported => Platform.isAndroid || Platform.isWindows || Platform.isIOS || Platform.isMacOS;

  Future<void> start() async {
    if (!supported || _sync.port == 0) return;
    _announce();
    _changes = _sync.discoveryChanged.listen((_) => _announce());
    try {
      final discovery = BonsoirDiscovery(type: DiscoveryProtocol.serviceType, printLogs: false);
      await discovery.initialize();
      _events = discovery.eventStream?.listen((event) => _onEvent(discovery, event));
      await discovery.start();
      _discovery = discovery;
    } on Object catch (error) {
      debugPrint('Geräte im WLAN können nicht gesucht werden: $error');
    }
  }

  void _onEvent(BonsoirDiscovery discovery, BonsoirDiscoveryEvent event) {
    switch (event) {
      case BonsoirDiscoveryServiceFoundEvent():
        if (event.service.name == serviceName) return;
        if (event.service.hostAddresses.isEmpty) {
          unawaited(event.service.resolve(discovery.serviceResolver).catchError((Object _) {}));
        } else {
          _seen(event.service);
        }
      case BonsoirDiscoveryServiceResolvedEvent():
        _seen(event.service);
      case BonsoirDiscoveryServiceUpdatedEvent():
        _seen(event.service);
      case BonsoirDiscoveryServiceLostEvent():
        final lost = event.service as BonsoirService?;
        if (lost != null) _sync.peerLost(lost.name);
      default:
        break;
    }
  }

  void _seen(BonsoirService service) {
    if (service.name == serviceName) return;
    unawaited(
      _sync
          .peerSeen(DiscoveredPeer(
            serviceName: service.name,
            hosts: service.hostAddresses,
            port: service.port,
            attributes: service.attributes,
          ))
          .catchError((Object error) => debugPrint('Gefundenes Gerät nicht verarbeitet: $error')),
    );
  }

  /// Anmeldung neu setzen (TXT-Einträge lassen sich nur so ändern).
  void _announce() {
    _pending = _pending.then((_) async {
      try {
        await _broadcast?.stop();
        final broadcast = BonsoirBroadcast(
          printLogs: false,
          service: BonsoirService(
            name: serviceName,
            type: DiscoveryProtocol.serviceType,
            port: _sync.port,
            attributes: await _sync.discoveryAttributes(),
          ),
        );
        await broadcast.initialize();
        await broadcast.start();
        _broadcast = broadcast;
      } on Object catch (error) {
        debugPrint('Anmeldung im WLAN fehlgeschlagen: $error');
      }
    });
  }

  Future<void> dispose() async {
    await _changes?.cancel();
    await _events?.cancel();
    try {
      await _discovery?.stop();
      await _broadcast?.stop();
    } on Object {
      // Schon beendet.
    }
  }
}
