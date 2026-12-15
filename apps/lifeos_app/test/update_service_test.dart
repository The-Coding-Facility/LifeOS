import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/src/update/update_service.dart';

/// Kleiner Server auf dem eigenen Rechner statt GitHub.
class _FakeGitHub {
  late HttpServer server;
  int status = 200;
  String latest = '';
  List<int> file = const [];
  int? sendOnly;

  Uri get latestUri => Uri.http('127.0.0.1:${server.port}', '/latest');
  Uri get fileUri => Uri.http('127.0.0.1:${server.port}', '/LifeOS-0.14.0.apk');

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final response = request.response..statusCode = status;
      if (request.uri.path == '/latest') {
        response.write(latest);
      } else {
        response.add(sendOnly == null ? file : file.sublist(0, sendOnly));
      }
      await response.close();
    });
  }
}

Map<String, Object?> _release({String tag = 'v0.14.0', bool prerelease = false, String? digest}) => {
      'tag_name': tag,
      'draft': false,
      'prerelease': prerelease,
      'html_url': 'https://github.com/The-Coding-Facility/LifeOS/releases/tag/$tag',
      'body': '## Neu\n- Updater',
      'assets': [
        {
          'name': 'LifeOS-Setup-0.14.0.exe',
          'size': 1000,
          'browser_download_url': 'https://github.com/x/LifeOS-Setup-0.14.0.exe',
          'digest': 'sha256:ABCDEF',
        },
        {'name': 'LifeOS-0.14.0.apk', 'size': 2000, 'browser_download_url': 'https://github.com/x/LifeOS-0.14.0.apk'},
        {'name': 'LifeOS-0.14.0.apk.sig', 'size': 1, 'browser_download_url': 'https://github.com/x/sig'},
      ],
    };

void main() {
  test('Versionen vergleichen', () {
    expect(compareVersions('0.13.0', '0.12.9'), 1);
    expect(compareVersions('0.9.0', '0.10.0'), -1);
    expect(compareVersions('v0.13.0', '0.13'), 0);
    expect(compareVersions('0.13.0+13', '0.13.0'), 0);
    expect(compareVersions('1.0.0-beta', '0.99.0'), 1);
  });

  test('Release lesen: passende Datei je System, Prüfsumme, Vorab-Versionen nicht', () {
    final windows = parseRelease(_release(), UpdatePlatform.windows)!;
    expect(windows.version, '0.14.0');
    expect(windows.asset!.name, 'LifeOS-Setup-0.14.0.exe');
    expect(windows.asset!.sha256, 'abcdef');
    expect(windows.notes, contains('Updater'));
    final android = parseRelease(_release(), UpdatePlatform.android)!;
    expect(android.asset!.name, 'LifeOS-0.14.0.apk');
    expect(android.asset!.size, 2000);
    expect(android.asset!.sha256, isNull);
    expect(parseRelease(_release(), UpdatePlatform.other)!.asset, isNull);
    expect(parseRelease(_release(prerelease: true), UpdatePlatform.windows), isNull);
    expect(parseRelease(_release(tag: 'nightly'), UpdatePlatform.windows), isNull);
    expect(parseRelease('kaputt', UpdatePlatform.windows), isNull);
    final noFiles = parseRelease({..._release(), 'assets': null}, UpdatePlatform.android)!;
    expect(noFiles.asset, isNull);
    final insecure = parseRelease({
      ..._release(),
      'assets': [
        {'name': 'LifeOS-0.14.0.apk', 'size': 1, 'browser_download_url': 'http://example.org/LifeOS-0.14.0.apk'},
      ],
    }, UpdatePlatform.android)!;
    expect(insecure.asset, isNull, reason: 'nur https');
  });

  group('mit Server', () {
    final github = _FakeGitHub();
    late Directory temp;

    setUp(() async {
      await github.start();
      temp = await Directory.systemTemp.createTemp('lifeos_update_');
      github
        ..status = 200
        ..sendOnly = null;
    });

    tearDown(() async {
      await github.server.close(force: true);
      await temp.delete(recursive: true);
    });

    UpdateService service([String current = '0.13.0']) =>
        UpdateService(currentVersion: current, platform: UpdatePlatform.android, latestUri: github.latestUri);

    test('neue Version gefunden, gleiche Version ist aktuell, noch kein Release', () async {
      github.latest = jsonEncode(_release());
      final check = await service().check();
      expect(check.available, isTrue);
      expect(check.latest!.asset!.name, 'LifeOS-0.14.0.apk');
      expect((await service('0.14.0').check()).available, isFalse);

      github.status = 404;
      final none = await service().check();
      expect((none.available, none.latest), (false, null));
    });

    test('Fehler werden zu verständlichen Meldungen', () async {
      github.status = 500;
      await expectLater(service().check(), throwsA(isA<UpdateException>()));
      github
        ..status = 200
        ..latest = '<html>';
      await expectLater(
        service().check(),
        throwsA(isA<UpdateException>().having((e) => e.message, 'Meldung', contains('unlesbar'))),
      );
      final port = github.server.port;
      await github.server.close(force: true);
      final offline = UpdateService(
        currentVersion: '0.13.0',
        platform: UpdatePlatform.android,
        latestUri: Uri.http('127.0.0.1:$port', '/latest'),
      );
      await expectLater(
        offline.check(),
        throwsA(isA<UpdateException>().having((e) => e.message, 'Meldung', contains('Verbindung'))),
      );
      await github.start();
    });

    test('Download: richtige Datei bleibt, falsche oder halbe wird gelöscht', () async {
      github.file = List.generate(5000, (i) => i % 251);
      final hash = sha256.convert(github.file).toString();
      final progress = <int>[];
      final file = await service().download(
        ReleaseAsset(name: 'LifeOS-0.14.0.apk', url: github.fileUri, size: 5000, sha256: hash),
        temp,
        onProgress: (received, total) {
          expect(total, 5000);
          progress.add(received);
        },
      );
      expect(await file.readAsBytes(), github.file);
      expect(progress.last, 5000);
      expect(temp.listSync(), hasLength(1));
      await file.delete();

      await expectLater(
        service().download(
          ReleaseAsset(name: 'LifeOS-0.14.0.apk', url: github.fileUri, size: 5000, sha256: 'falsch'),
          temp,
        ),
        throwsA(isA<UpdateException>().having((e) => e.message, 'Meldung', contains('Prüfsumme'))),
      );
      expect(temp.listSync(), isEmpty);

      github.sendOnly = 1200;
      await expectLater(
        service().download(ReleaseAsset(name: 'LifeOS-0.14.0.apk', url: github.fileUri, size: 5000), temp),
        throwsA(isA<UpdateException>()),
      );
      expect(temp.listSync(), isEmpty);

      github
        ..sendOnly = null
        ..status = 404;
      await expectLater(
        service().download(ReleaseAsset(name: 'LifeOS-0.14.0.apk', url: github.fileUri, size: 5000), temp),
        throwsA(isA<UpdateException>()),
      );
      expect(temp.listSync(), isEmpty);
    });
  });
}
