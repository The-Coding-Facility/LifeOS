import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';

import 'network.dart';
import 'pairing_code.dart';

/// Feste Werte für das Finden im WLAN (mDNS / DNS-SD).
abstract final class DiscoveryProtocol {
  static const String serviceType = '_lifeos._tcp';

  /// TXT-Schlüssel (höchstens 9 Zeichen, RFC 6763).
  static const String versionKey = 'v';
  static const String hashKey = 'h';
  static const String pairingKey = 'p';
  static const String nameKey = 'n';

  /// Kennung eines Geräts im Bestand. Nur wer die Bestands-ID kennt, kann
  /// sie einem Gerät zuordnen; Fremde im WLAN sehen eine zufällige Zeichenfolge.
  static String hashFor(String vaultId, String deviceId) =>
      sha256.convert(utf8.encode('lifeos-discovery|$vaultId|$deviceId')).toString().substring(0, 16);
}

/// Gültige private IPv4-Adresse (keine Namen, kein IPv6).
bool isPrivateIPv4Address(String host) {
  final parsed = InternetAddress.tryParse(host);
  return parsed != null && parsed.type == InternetAddressType.IPv4 && isPrivateIPv4(host);
}

/// Ein im WLAN gefundener LifeOS-Dienst.
class DiscoveredPeer {
  const DiscoveredPeer({
    required this.serviceName,
    required this.hosts,
    required this.port,
    this.attributes = const {},
  });

  /// Name des mDNS-Dienstes (zufällig je App-Start).
  final String serviceName;

  /// Adressen, wie das Betriebssystem sie meldet (auch IPv6 möglich).
  final List<String> hosts;
  final int port;
  final Map<String, String> attributes;

  /// Nur private IPv4-Adressen mit Port, Heimnetz zuerst.
  List<String> get addresses {
    final ipv4 = [for (final host in hosts) if (isPrivateIPv4Address(host)) host]
      ..sort((a, b) => (a.startsWith('192.168.') ? 0 : 1) - (b.startsWith('192.168.') ? 0 : 1));
    return [for (final host in ipv4.toSet()) '$host:$port'];
  }

  bool get pairingOpen => attributes[DiscoveryProtocol.pairingKey] == '1';
}

/// Ein Gerät in der Nähe, das gerade eine Kopplung anbietet.
class PairingCandidate {
  const PairingCandidate({required this.serviceName, required this.name, required this.addresses});

  final String serviceName;
  final String name;

  /// `host:port`, Heimnetz zuerst.
  final List<String> addresses;
}

/// Inhalt des Kopplungs-QR-Codes:
/// `lifeos://koppeln?c=<Code>&p=<Port>&a=<IP1>,<IP2>&n=<Name>`.
abstract final class PairingQr {
  static String encode({
    required String code,
    required int port,
    required List<String> addresses,
    required String name,
  }) =>
      Uri(
        scheme: 'lifeos',
        host: 'koppeln',
        queryParameters: {
          'c': code,
          'p': '$port',
          'a': addresses.join(','),
          'n': name,
        },
      ).toString();

  /// Liest einen QR-Code. `null`, wenn er nicht von LifeOS stammt oder
  /// unvollständig ist. Nur private IPv4-Adressen werden übernommen.
  static ({String code, List<String> addresses, String name})? decode(String text) {
    final Uri uri;
    try {
      uri = Uri.parse(text.trim());
    } on FormatException {
      return null;
    }
    if (uri.scheme != 'lifeos' || uri.host != 'koppeln') return null;
    final code = PairingCode.normalize(uri.queryParameters['c'] ?? '');
    final port = int.tryParse(uri.queryParameters['p'] ?? '');
    if (code == null || port == null || port <= 0 || port > 65535) return null;
    final addresses = [
      for (final host in (uri.queryParameters['a'] ?? '').split(','))
        if (isPrivateIPv4Address(host.trim())) '${host.trim()}:$port',
    ];
    if (addresses.isEmpty) return null;
    final name = uri.queryParameters['n']?.trim();
    return (code: code, addresses: addresses, name: name == null || name.isEmpty ? 'Gerät' : name);
  }
}
