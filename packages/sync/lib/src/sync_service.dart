import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:drift/drift.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

import 'discovery.dart';
import 'network.dart';
import 'pairing_code.dart';
import 'sync_crypto.dart';
import 'sync_engine.dart';
import 'sync_entry.dart';
import 'sync_errors.dart';
import 'sync_protocol.dart';
import 'sync_settings.dart';
import 'transport.dart';

/// Grober Zustand für das Sync-Symbol auf dem Dashboard.
enum SyncPhase { localOnly, syncing, synced, offline }

class SyncState {
  const SyncState({
    required this.phase,
    this.pending = 0,
    this.conflicts = 0,
    this.lastSync,
    this.message,
  });

  final SyncPhase phase;

  /// Eigene Änderungen, die noch nicht jedes gekoppelte Gerät hat.
  final int pending;

  /// Offene Konflikte.
  final int conflicts;
  final DateTime? lastSync;

  /// Letzte Fehlermeldung, falls kein Gerät erreichbar war.
  final String? message;
}

/// Angebot zum Koppeln, angezeigt auf dem Gerät, das schon Daten hat.
class PairingOffer {
  const PairingOffer({
    required this.code,
    required this.expiresAt,
    required this.addresses,
    required this.port,
  });

  final String code;
  final DateTime expiresAt;

  /// Eigene Adressen im lokalen Netz, ohne Port.
  final List<String> addresses;
  final int port;
}

/// Steuert Server, Kopplung und regelmäßigen Abgleich mit allen gekoppelten
/// Geräten.
///
/// Ausgelöst wird der Abgleich beim Start, alle 30 Sekunden, 2 Sekunden
/// nach jeder Änderung und auf Knopfdruck.
class SyncService {
  SyncService._(this._db, this.engine, this._settings, this.identity, this._blobs)
      : _client = SyncClient(identity),
        _server = SyncServer(db: _db, engine: engine, settings: _settings, identity: identity, blobs: _blobs);

  /// Baut den Dienst auf. [defaultName] gilt, solange kein Name gespeichert ist.
  static Future<SyncService> create({
    required LifeosDatabase db,
    required ChangeRecorder recorder,
    required String platform,
    required String defaultName,
    BlobStore? blobs,
  }) async {
    final settings = SyncSettings(LocalMetaStore(db));
    final name = await settings.readDeviceName() ?? defaultName;
    final identity = DeviceIdentity(id: recorder.deviceId, name: name, platform: platform);
    return SyncService._(db, SyncEngine(db, recorder), settings, identity, blobs);
  }

  final LifeosDatabase _db;
  final SyncEngine engine;
  final SyncSettings _settings;
  final DeviceIdentity identity;
  final SyncClient _client;
  final SyncServer _server;

  /// Ablage für Dateien (Wecktöne). Fehlende Dateien holt der Abgleich.
  final BlobStore? _blobs;

  final _states = StreamController<SyncState>.broadcast();
  final _discoveryChanged = StreamController<void>.broadcast();
  final _candidateChanges = StreamController<List<PairingCandidate>>.broadcast();
  final _candidates = <String, ({PairingCandidate candidate, DateTime seen})>{};
  Timer? _pairingExpiry;
  StreamSubscription<String>? _pairedSubscription;
  SyncState _state = const SyncState(phase: SyncPhase.localOnly);
  Timer? _ticker;
  Timer? _debounce;
  StreamSubscription<Object?>? _changes;
  Future<void>? _inFlight;
  bool _again = false;

  SyncState get state => _state;

  Stream<SyncState> get states => _states.stream;

  /// Meldet die ID eines Geräts, das sich gerade mit diesem gekoppelt hat.
  Stream<String> get onPaired => _server.onPaired;

  /// Port des eigenen Servers, 0 wenn er nicht läuft.
  int get port => _server.port;

  bool get serverRunning => _server.isRunning;

  /// Startet Server und Zeitgeber. Scheitert der Server (z. B. keine
  /// Netzwerkrechte), funktioniert die App trotzdem, nur ohne Sync-Empfang.
  Future<void> start({int port = SyncProtocol.defaultPort}) async {
    try {
      await _server.start(port: port);
    } on Object catch (error) {
      _emit(SyncState(phase: SyncPhase.offline, message: 'Sync-Server startet nicht: $error'));
    }
    _pairedSubscription = _server.onPaired.listen((_) => _announceChange());
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) => syncNow());
    _changes = _db.tableUpdates(TableUpdateQuery.onTable(_db.changeLog)).listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(seconds: 2), syncNow);
    });
    unawaited(syncNow());
  }

  Future<void> dispose() async {
    _ticker?.cancel();
    _debounce?.cancel();
    _pairingExpiry?.cancel();
    await _changes?.cancel();
    await _pairedSubscription?.cancel();
    await _discoveryChanged.close();
    await _candidateChanges.close();
    await _server.stop();
    await _states.close();
  }

  Stream<List<PairedDevice>> watchDevices() => _db.select(_db.pairedDevices).watch();

  /// Gleicht mit allen gekoppelten Geräten ab. Läuft schon ein Abgleich,
  /// wird direkt danach ein weiterer gestartet. Das zurückgegebene Future
  /// endet erst, wenn auch dieser fertig ist.
  Future<void> syncNow() {
    final running = _inFlight;
    if (running != null) {
      _again = true;
      return running;
    }
    final future = _runLoop();
    _inFlight = future;
    return future;
  }

  Future<void> _runLoop() async {
    try {
      do {
        _again = false;
        await _syncAllOnce();
      } while (_again);
    } on Object catch (error) {
      _emit(SyncState(
        phase: SyncPhase.offline,
        pending: _state.pending,
        lastSync: _state.lastSync,
        message: describeSyncError(error),
      ));
    } finally {
      _inFlight = null;
    }
  }

  // ---------------------------------------------------------------- Kopplung

  /// Öffnet eine Kopplung für 10 Minuten und liefert Code und Adressen.
  Future<PairingOffer> startPairing() async {
    await _settings.ensureVault();
    final code = PairingCode.generate();
    final key = await SyncCrypto.pairingKey(PairingCode.normalize(code)!);
    final expiresAt = DateTime.now().add(const Duration(minutes: 10));
    _server.invite = PairingInvite(key: key, expiresAt: expiresAt);
    _pairingExpiry?.cancel();
    _pairingExpiry = Timer(const Duration(minutes: 10), _announceChange);
    _announceChange();
    return PairingOffer(
      code: code,
      expiresAt: expiresAt,
      addresses: await localAddresses(),
      port: _server.port,
    );
  }

  void cancelPairing() {
    _server.invite = null;
    _pairingExpiry?.cancel();
    _announceChange();
  }

  /// Koppelt dieses Gerät mit dem Gerät unter [address], das gerade
  /// [code] anzeigt. Übernimmt dessen Bestandsschlüssel und gleicht ab.
  Future<PairedDevice> joinWith({required String address, required String code}) async {
    final normalizedCode = PairingCode.normalize(code);
    if (normalizedCode == null) {
      throw const SyncException('Der Code muss 16 Zeichen haben, z. B. ABCD-EFGH-JKMN-PQRS.');
    }
    final target = normalizeAddress(address);
    final key = await SyncCrypto.pairingKey(normalizedCode);
    final (serverId, reply) = await _client.post(target, '/pair', {
      'deviceId': identity.id,
      'name': identity.name,
      'platform': identity.platform,
      'port': _server.port,
    }, key);
    if (serverId.isEmpty || serverId == identity.id) {
      throw const SyncException('Das Gerät hat sich nicht korrekt ausgewiesen.');
    }
    await _settings.writeVault(
      reply['vaultId'] as String,
      base64Decode(reply['vaultKey'] as String),
    );
    await _db.into(_db.pairedDevices).insertOnConflictUpdate(
          PairedDevicesCompanion.insert(
            deviceId: serverId,
            name: reply['name'] as String? ?? 'Gerät',
            platform: reply['platform'] as String? ?? 'unbekannt',
            address: Value(target),
            addedAt: DateTime.now().toUtc().millisecondsSinceEpoch,
          ),
        );
    _announceChange();
    unawaited(syncNow());
    return (_db.select(_db.pairedDevices)..where((device) => device.deviceId.equals(serverId)))
        .getSingle();
  }

  /// Wie [joinWith], probiert aber mehrere Adressen nacheinander (aus einem
  /// QR-Code oder aus der Liste „Geräte in der Nähe“). Antwortet ein Gerät
  /// mit einem Fehler (z. B. falscher Code), wird nicht weiter probiert.
  Future<PairedDevice> joinWithAny({required List<String> addresses, required String code}) async {
    Object? lastError;
    for (final address in addresses) {
      try {
        return await joinWith(address: address, code: code);
      } on SyncHttpException {
        rethrow;
      } on SyncException {
        rethrow;
      } on Object catch (error) {
        lastError = error;
      }
    }
    throw lastError ?? const SyncException('Keine Adresse für das andere Gerät.');
  }

  // ------------------------------------------------------------ Im WLAN finden

  /// Meldet, dass sich die eigene Anmeldung im WLAN ändern muss (Kopplung
  /// geöffnet oder geschlossen, erster Bestand angelegt).
  Stream<void> get discoveryChanged => _discoveryChanged.stream;

  /// TXT-Einträge für die eigene Anmeldung. Den Gerätenamen gibt es nur,
  /// solange eine Kopplung offen ist.
  Future<Map<String, String>> discoveryAttributes() async {
    final vaultId = await _settings.readVaultId();
    final invite = _server.invite;
    final open = invite != null && !invite.expired;
    final name = identity.name.length > 40 ? identity.name.substring(0, 40) : identity.name;
    return {
      DiscoveryProtocol.versionKey: '${SyncProtocol.version}',
      if (vaultId != null) DiscoveryProtocol.hashKey: DiscoveryProtocol.hashFor(vaultId, identity.id),
      if (open) DiscoveryProtocol.pairingKey: '1',
      if (open) DiscoveryProtocol.nameKey: name,
    };
  }

  /// Geräte in der Nähe, die gerade eine Kopplung anbieten.
  List<PairingCandidate> get pairingCandidates {
    final cutoff = DateTime.now().subtract(const Duration(minutes: 10));
    _candidates.removeWhere((_, entry) => entry.seen.isBefore(cutoff));
    return [for (final entry in _candidates.values) entry.candidate];
  }

  Stream<List<PairingCandidate>> get pairingCandidateChanges async* {
    yield pairingCandidates;
    yield* _candidateChanges.stream;
  }

  /// Verarbeitet einen im WLAN gefundenen LifeOS-Dienst: Kopplungsangebote
  /// kommen in die Liste, gekoppelte Geräte bekommen ihre neue Adresse.
  Future<void> peerSeen(DiscoveredPeer peer) async {
    final addresses = peer.addresses;
    if (addresses.isEmpty) return;
    final vaultId = await _settings.readVaultId();
    final hash = peer.attributes[DiscoveryProtocol.hashKey];
    if (vaultId != null && hash == DiscoveryProtocol.hashFor(vaultId, identity.id)) return;

    if (peer.pairingOpen) {
      _candidates[peer.serviceName] = (
        candidate: PairingCandidate(
          serviceName: peer.serviceName,
          name: peer.attributes[DiscoveryProtocol.nameKey] ?? 'Gerät',
          addresses: addresses,
        ),
        seen: DateTime.now(),
      );
      _emitCandidates();
    } else if (_candidates.remove(peer.serviceName) != null) {
      _emitCandidates();
    }

    if (vaultId == null || hash == null) return;
    for (final device in await _db.select(_db.pairedDevices).get()) {
      if (DiscoveryProtocol.hashFor(vaultId, device.deviceId) != hash) continue;
      if (addresses.contains(device.address)) return;
      await (_db.update(_db.pairedDevices)..where((row) => row.deviceId.equals(device.deviceId)))
          .write(PairedDevicesCompanion(address: Value(addresses.first)));
      unawaited(syncNow());
      return;
    }
  }

  /// Ein Dienst hat sich abgemeldet.
  void peerLost(String serviceName) {
    if (_candidates.remove(serviceName) != null) _emitCandidates();
  }

  void _announceChange() {
    if (!_discoveryChanged.isClosed) _discoveryChanged.add(null);
  }

  void _emitCandidates() {
    if (!_candidateChanges.isClosed) _candidateChanges.add(pairingCandidates);
  }

  /// Neue Adresse für ein gekoppeltes Gerät, z. B. nach IP-Wechsel.
  Future<void> updateAddress(String deviceId, String address) async {
    await (_db.update(_db.pairedDevices)..where((device) => device.deviceId.equals(deviceId)))
        .write(PairedDevicesCompanion(address: Value(normalizeAddress(address))));
    unawaited(syncNow());
  }

  /// Entfernt ein Gerät nur aus der lokalen Liste. Ein echter Widerruf mit
  /// Schlüsselwechsel folgt mit den Gerätezertifikaten.
  Future<void> forget(String deviceId) async {
    await (_db.delete(_db.pairedDevices)..where((device) => device.deviceId.equals(deviceId))).go();
    unawaited(syncNow());
  }

  // ---------------------------------------------------------------- Abgleich

  Future<void> _syncAllOnce() async {
    final peers = await _db.select(_db.pairedDevices).get();
    if (peers.isEmpty) {
      _emit(SyncState(phase: SyncPhase.localOnly, conflicts: await engine.openConflictCount()));
      return;
    }
    final key = await _settings.readVaultKey();
    if (key == null) {
      _emit(const SyncState(phase: SyncPhase.offline, message: 'Kein Bestandsschlüssel. Bitte neu koppeln.'));
      return;
    }

    _emit(SyncState(
      phase: SyncPhase.syncing,
      pending: _state.pending,
      conflicts: _state.conflicts,
      lastSync: _state.lastSync,
    ));

    var reachedAny = false;
    String? lastError;
    for (final peer in peers) {
      final address = peer.address;
      if (address == null) continue;
      try {
        await _syncWith(peer, address, key);
        reachedAny = true;
      } on Object catch (error) {
        lastError = '${peer.name}: ${describeSyncError(error)}';
      }
    }

    _emit(SyncState(
      phase: reachedAny ? SyncPhase.synced : SyncPhase.offline,
      pending: await _pendingCount(),
      conflicts: await engine.openConflictCount(),
      lastSync: reachedAny ? DateTime.now() : _state.lastSync,
      message: reachedAny ? null : lastError ?? 'Kein gekoppeltes Gerät hat eine Adresse.',
    ));
  }

  Future<void> _syncWith(PairedDevice peer, String address, List<int> key) async {
    final (serverId, hello) = await _client.post(address, '/hello', {
      'protocol': SyncProtocol.version,
      'schema': engine.schemaVersion,
      'deviceId': identity.id,
      'name': identity.name,
      'platform': identity.platform,
      'port': _server.port,
      'vector': await engine.versionVector(),
    }, key);
    if (serverId != peer.deviceId) {
      throw SyncException('Unter $address antwortet ein anderes Gerät.');
    }
    if (hello['error'] == 'version') {
      throw const SyncException('Die App-Versionen passen nicht zusammen. Bitte beide Geräte aktualisieren.');
    }

    // Abgeben: alles, was das andere Gerät noch nicht hat.
    var remoteVector = Map<String, int>.from(hello['vector'] as Map<String, dynamic>);
    while (true) {
      final batch = await engine.entriesMissingFrom(remoteVector, limit: SyncProtocol.batchSize);
      if (batch.isEmpty) break;
      final (_, pushed) = await _client.post(address, '/push', {
        'entries': [for (final entry in batch) entry.toJson()],
      }, key);
      final nextVector = Map<String, int>.from(pushed['vector'] as Map<String, dynamic>);
      if (_sameVector(nextVector, remoteVector)) {
        throw const SyncException('Das andere Gerät hat die Änderungen nicht übernommen.');
      }
      remoteVector = nextVector;
    }

    // Abholen: alles, was dieses Gerät noch nicht hat.
    var more = true;
    while (more) {
      final (_, pulled) = await _client.post(address, '/pull', {
        'vector': await engine.versionVector(),
        'limit': SyncProtocol.batchSize,
      }, key);
      final entries = [
        for (final item in pulled['entries'] as List<dynamic>)
          SyncEntry.fromJson(item as Map<String, dynamic>),
      ];
      if (entries.isNotEmpty) await engine.applyEntries(entries);
      more = pulled['more'] == true && entries.isNotEmpty;
    }

    await _fetchFiles(address, key);

    await (_db.update(_db.pairedDevices)..where((device) => device.deviceId.equals(peer.deviceId)))
        .write(
      PairedDevicesCompanion(
        name: Value(hello['name'] as String? ?? peer.name),
        lastSyncAt: Value(DateTime.now().toUtc().millisecondsSinceEpoch),
        ackedSeq: Value(remoteVector[identity.id] ?? 0),
      ),
    );
  }

  /// Holt Dateien, deren Datensatz schon da ist, die Datei aber nicht.
  /// Jede Datei wird am Hash geprüft. Fehlt sie auch beim anderen Gerät,
  /// kommt sie beim nächsten Abgleich vielleicht von einem dritten.
  Future<void> _fetchFiles(String address, List<int> key) async {
    final store = _blobs;
    if (store == null) return;
    final rows = await (_db.select(_db.blobs)..where((b) => b.deletedHlc.isNull())).get();
    for (final row in rows) {
      if (!BlobStore.validHash(row.id) || !BlobStore.validExtension(row.extension)) continue;
      if (store.has(row.id, row.extension)) continue;
      try {
        final (_, reply) = await _client.post(address, '/file', {'hash': row.id}, key);
        final data = reply['data'];
        if (data is! String) continue;
        await store.saveVerified(row.id, row.extension, base64Decode(data));
      } on Object {
        // Dateien sind Zusatz: Der Datenabgleich gilt trotzdem als gelungen.
        break;
      }
    }
  }

  Future<int> _pendingCount() async {
    final own = await engine.ownLatestSeq();
    final peers = await _db.select(_db.pairedDevices).get();
    if (peers.isEmpty) return 0;
    final minAcked = peers.map((peer) => peer.ackedSeq).reduce(math.min);
    return math.max(0, own - minAcked);
  }

  static bool _sameVector(Map<String, int> a, Map<String, int> b) =>
      a.length == b.length && a.entries.every((entry) => b[entry.key] == entry.value);

  void _emit(SyncState state) {
    _state = state;
    if (!_states.isClosed) _states.add(state);
  }
}
