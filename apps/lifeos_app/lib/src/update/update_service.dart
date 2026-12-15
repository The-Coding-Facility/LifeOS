import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

/// Ob diese App mit dem festen Schlüssel gebaut wurde. Nur dann lässt sich
/// am Handy eine neue Version über die alte installieren. Die CI setzt es
/// mit `--dart-define=LIFEOS_SIGNED=true`.
const bool kSignedBuild = bool.fromEnvironment('LIFEOS_SIGNED');

/// Für welches System die Installationsdatei gesucht wird.
enum UpdatePlatform { windows, android, other }

UpdatePlatform get currentUpdatePlatform => Platform.isWindows
    ? UpdatePlatform.windows
    : Platform.isAndroid
        ? UpdatePlatform.android
        : UpdatePlatform.other;

/// Vergleicht Versionen wie `0.13.0` und `v0.12.1`: negativ, 0 oder positiv.
/// Zusätze wie `-beta` oder `+13` zählen nicht.
int compareVersions(String a, String b) {
  List<int> parts(String version) {
    final core = version.trim().replaceFirst(RegExp('^[vV]'), '').split(RegExp('[-+]')).first;
    return [for (final part in core.split('.')) int.tryParse(part) ?? 0];
  }

  final left = parts(a);
  final right = parts(b);
  for (var i = 0; i < math.max(left.length, right.length); i++) {
    final diff = (i < left.length ? left[i] : 0) - (i < right.length ? right[i] : 0);
    if (diff != 0) return diff.sign;
  }
  return 0;
}

/// Eine Datei eines Releases.
class ReleaseAsset {
  const ReleaseAsset({required this.name, required this.url, required this.size, this.sha256});

  final String name;
  final Uri url;

  /// In Bytes; 0, wenn unbekannt.
  final int size;

  /// Kleinbuchstaben-Hex, wenn GitHub die Prüfsumme mitliefert.
  final String? sha256;
}

/// Die neueste veröffentlichte Version.
class ReleaseInfo {
  const ReleaseInfo({required this.version, required this.notes, required this.pageUrl, this.asset});

  final String version;
  final String notes;
  final Uri pageUrl;

  /// Installationsdatei für dieses System; `null`, wenn keine dabei ist.
  final ReleaseAsset? asset;
}

/// Ergebnis einer Suche nach Updates.
class UpdateCheck {
  const UpdateCheck({required this.current, this.latest});

  final String current;
  final ReleaseInfo? latest;

  bool get available => latest != null && compareVersions(latest!.version, current) > 0;
}

/// Verständliche Fehlermeldung beim Suchen oder Laden.
class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Seite mit allen Versionen.
final Uri releasesPage = Uri.https('github.com', '/The-Coding-Facility/LifeOS/releases');

/// Liest die Antwort von `releases/latest`. `null` bei Entwürfen,
/// Vorab-Versionen oder einer Antwort ohne lesbare Versionsnummer.
ReleaseInfo? parseRelease(Object? json, UpdatePlatform platform) {
  if (json is! Map) return null;
  if (json['draft'] == true || json['prerelease'] == true) return null;
  final tag = json['tag_name'];
  if (tag is! String || !RegExp(r'^[vV]?\d+(\.\d+)*$').hasMatch(tag.trim())) return null;
  final pattern = switch (platform) {
    UpdatePlatform.windows => RegExp(r'^LifeOS-Setup-[\d.]+\.exe$'),
    UpdatePlatform.android => RegExp(r'^LifeOS-[\d.]+\.apk$'),
    UpdatePlatform.other => null,
  };
  ReleaseAsset? asset;
  final assets = json['assets'];
  if (pattern != null && assets is List) {
    for (final item in assets) {
      if (item is! Map) continue;
      final name = item['name'];
      final url = Uri.tryParse('${item['browser_download_url']}');
      if (name is! String || !pattern.hasMatch(name) || url == null || url.scheme != 'https') continue;
      final size = item['size'];
      final digest = item['digest'];
      asset = ReleaseAsset(
        name: name,
        url: url,
        size: size is int ? size : 0,
        sha256: digest is String && digest.startsWith('sha256:') ? digest.substring(7).toLowerCase() : null,
      );
      break;
    }
  }
  final page = json['html_url'];
  return ReleaseInfo(
    version: tag.trim().replaceFirst(RegExp('^[vV]'), ''),
    notes: '${json['body'] ?? ''}'.trim(),
    pageUrl: (page is String ? Uri.tryParse(page) : null) ?? releasesPage,
    asset: asset,
  );
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Sucht bei GitHub nach der neuesten Version und lädt Installationsdateien.
/// Spricht nur mit GitHub und nur, wenn eine Methode aufgerufen wird.
class UpdateService {
  UpdateService({
    required this.currentVersion,
    required this.platform,
    Uri? latestUri,
    HttpClient Function()? client,
  })  : latestUri = latestUri ?? Uri.https('api.github.com', '/repos/The-Coding-Facility/LifeOS/releases/latest'),
        _client = client ?? HttpClient.new;

  final String currentVersion;
  final UpdatePlatform platform;
  final Uri latestUri;
  final HttpClient Function() _client;

  String get _agent => 'LifeOS/$currentVersion';

  Future<UpdateCheck> check() async {
    final client = _client()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(latestUri);
      request.headers
        ..set(HttpHeaders.acceptHeader, 'application/vnd.github+json')
        ..set(HttpHeaders.userAgentHeader, _agent);
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode == HttpStatus.notFound) {
        await response.drain<void>();
        return UpdateCheck(current: currentVersion);
      }
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateException('GitHub antwortet gerade nicht richtig (Fehler ${response.statusCode}). Später noch einmal versuchen.');
      }
      final text = await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
      return UpdateCheck(current: currentVersion, latest: parseRelease(jsonDecode(text), platform));
    } on UpdateException {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('GitHub antwortet nicht. Später noch einmal versuchen.');
    } on FormatException {
      throw const UpdateException('Die Antwort von GitHub war unlesbar.');
    } on IOException {
      throw const UpdateException('Keine Verbindung zu GitHub. Bist du online?');
    } finally {
      client.close();
    }
  }

  /// Lädt [asset] nach [directory] und prüft Größe und Prüfsumme. Eine
  /// halbe oder falsche Datei bleibt nicht liegen.
  Future<File> download(
    ReleaseAsset asset,
    Directory directory, {
    void Function(int received, int total)? onProgress,
  }) async {
    final target = File(p.join(directory.path, asset.name));
    final partial = File('${target.path}.part');
    final client = _client()..connectionTimeout = const Duration(seconds: 15);
    IOSink? sink;
    try {
      final request = await client.getUrl(asset.url);
      request.headers.set(HttpHeaders.userAgentHeader, _agent);
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        throw UpdateException('Download fehlgeschlagen (Fehler ${response.statusCode}).');
      }
      final total = asset.size > 0 ? asset.size : math.max(0, response.contentLength);
      final digest = _DigestSink();
      final hasher = sha256.startChunkedConversion(digest);
      final out = sink = partial.openWrite();
      var received = 0;
      await for (final chunk in response.timeout(const Duration(seconds: 60))) {
        out.add(chunk);
        hasher.add(chunk);
        received += chunk.length;
        onProgress?.call(received, total);
      }
      await out.flush();
      await out.close();
      sink = null;
      hasher.close();
      if (asset.size > 0 && received != asset.size) {
        throw const UpdateException('Der Download ist unvollständig. Bitte noch einmal versuchen.');
      }
      if (asset.sha256 case final expected? when digest.value.toString() != expected) {
        throw const UpdateException('Die geladene Datei ist beschädigt (Prüfsumme falsch). Bitte noch einmal versuchen.');
      }
      if (await target.exists()) await target.delete();
      return await partial.rename(target.path);
    } on UpdateException {
      rethrow;
    } on TimeoutException {
      throw const UpdateException('Der Download hängt. Bitte noch einmal versuchen.');
    } on IOException {
      throw const UpdateException('Der Download ist abgebrochen. Bist du online?');
    } finally {
      await sink?.close();
      if (await partial.exists()) await partial.delete();
      client.close();
    }
  }
}
