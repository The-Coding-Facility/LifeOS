import 'package:drift/drift.dart' show Value;
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:test/test.dart';

import 'support.dart';

void main() {
  group('QR-Code', () {
    test('hin und zurück, nur private IPv4-Adressen', () {
      final text = PairingQr.encode(
        code: 'ABCD-EFGH-JKMN-PQRS',
        port: 47321,
        addresses: ['192.168.178.20', '8.8.8.8', '10.0.0.5'],
        name: 'Arbeits-PC',
      );
      final decoded = PairingQr.decode(text)!;
      expect(decoded.code, 'ABCDEFGHJKMNPQRS');
      expect(decoded.addresses, ['192.168.178.20:47321', '10.0.0.5:47321']);
      expect(decoded.name, 'Arbeits-PC');
    });

    test('fremde oder kaputte Codes werden abgelehnt', () {
      expect(PairingQr.decode('https://example.org'), isNull);
      expect(PairingQr.decode('lifeos://koppeln?c=kurz&p=47321&a=192.168.1.2'), isNull);
      expect(PairingQr.decode('lifeos://koppeln?c=ABCD-EFGH-JKMN-PQRS&p=47321&a=8.8.8.8'), isNull);
      expect(PairingQr.decode('lifeos://koppeln?c=ABCD-EFGH-JKMN-PQRS&p=0&a=192.168.1.2'), isNull);
    });
  });

  test('Kennung im WLAN ist stabil und verrät die Geräte-ID nicht', () {
    final a = DiscoveryProtocol.hashFor('bestand', 'handy');
    expect(a, DiscoveryProtocol.hashFor('bestand', 'handy'));
    expect(a, hasLength(16));
    expect(a, isNot(contains('handy')));
    expect(a, isNot(DiscoveryProtocol.hashFor('anderer', 'handy')));
  });

  test('gefundene Adressen: nur private IPv4, Heimnetz zuerst', () {
    const peer = DiscoveredPeer(
      serviceName: 's',
      hosts: ['fe80::1', '10.0.0.7', '192.168.1.9', 'pc.local', '8.8.8.8'],
      port: 47321,
    );
    expect(peer.addresses, ['192.168.1.9:47321', '10.0.0.7:47321']);
  });

  group('mit Sync-Dienst', () {
    late TestDevice device;
    late SyncService service;

    setUp(() async {
      device = await TestDevice.create();
      service = await SyncService.create(
        db: device.db,
        recorder: device.recorder,
        platform: 'android',
        defaultName: 'Handy',
      );
    });

    tearDown(() async {
      await service.syncNow();
      await service.dispose();
      await device.close();
    });

    test('Kopplung offen: Name nur dann in der Anmeldung', () async {
      var attributes = await service.discoveryAttributes();
      expect(attributes.containsKey(DiscoveryProtocol.pairingKey), isFalse);
      expect(attributes.containsKey(DiscoveryProtocol.nameKey), isFalse);

      await service.startPairing();
      attributes = await service.discoveryAttributes();
      expect(attributes[DiscoveryProtocol.pairingKey], '1');
      expect(attributes[DiscoveryProtocol.nameKey], 'Handy');
      expect(attributes[DiscoveryProtocol.hashKey], hasLength(16));

      service.cancelPairing();
      attributes = await service.discoveryAttributes();
      expect(attributes.containsKey(DiscoveryProtocol.nameKey), isFalse);
    });

    test('Angebote in der Nähe erscheinen, eigene Anmeldung nicht, Abmelden entfernt', () async {
      await service.startPairing();
      final own = await service.discoveryAttributes();
      await service.peerSeen(DiscoveredPeer(serviceName: 'ich', hosts: const ['192.168.1.4'], port: 47321, attributes: own));
      expect(service.pairingCandidates, isEmpty);

      await service.peerSeen(const DiscoveredPeer(
        serviceName: 'pc',
        hosts: ['192.168.1.30'],
        port: 47321,
        attributes: {'v': '1', 'p': '1', 'n': 'Arbeits-PC'},
      ));
      expect(service.pairingCandidates.single.name, 'Arbeits-PC');
      expect(service.pairingCandidates.single.addresses, ['192.168.1.30:47321']);

      service.peerLost('pc');
      expect(service.pairingCandidates, isEmpty);
      service.cancelPairing();
    });

    test('gekoppeltes Gerät mit neuer Adresse wird übernommen', () async {
      await SyncSettings(LocalMetaStore(device.db)).writeVault('bestand-1', List<int>.filled(32, 7));
      await device.db.into(device.db.pairedDevices).insert(
            PairedDevicesCompanion.insert(
              deviceId: 'pc',
              name: 'PC',
              platform: 'windows',
              address: const Value('192.168.1.20:47321'),
              addedAt: 1,
            ),
          );
      await service.peerSeen(DiscoveredPeer(
        serviceName: 'x',
        hosts: const ['192.168.1.77'],
        port: 47321,
        attributes: {'v': '1', 'h': DiscoveryProtocol.hashFor('bestand-1', 'pc')},
      ));
      final stored = await device.db.select(device.db.pairedDevices).getSingle();
      expect(stored.address, '192.168.1.77:47321');
    });
  });

  test('joinWithAny nimmt die erste erreichbare Adresse', () async {
    final pcDevice = await TestDevice.create();
    final phoneDevice = await TestDevice.create();
    final pc = await SyncService.create(db: pcDevice.db, recorder: pcDevice.recorder, platform: 'windows', defaultName: 'PC');
    final phone =
        await SyncService.create(db: phoneDevice.db, recorder: phoneDevice.recorder, platform: 'android', defaultName: 'Handy');
    await pc.start(port: 0);
    await phone.start(port: 0);
    addTearDown(() async {
      await phone.syncNow();
      await pc.dispose();
      await phone.dispose();
      await pcDevice.close();
      await phoneDevice.close();
    });
    final offer = await pc.startPairing();
    final paired = await phone.joinWithAny(addresses: ['127.0.0.1:1', '127.0.0.1:${pc.port}'], code: offer.code);
    expect(paired.deviceId, pc.identity.id);
  });
}
