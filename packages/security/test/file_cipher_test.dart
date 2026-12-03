import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:lifeos_security/lifeos_security.dart';

void main() {
  late Directory temp;

  setUp(() async => temp = await Directory.systemTemp.createTemp('lifeos_files_'));
  tearDown(() async => temp.delete(recursive: true));

  test('Bilder liegen verschlüsselt, Töne im Klartext, der Hash gilt für den Klartext', () async {
    final store = BlobStore(temp, cipher: AesGcmBlobCipher(List.filled(32, 7)));
    final photo = utf8.encode('JPEG Pfannkuchen ' * 50);
    final hash = await store.save(photo, 'jpg');
    expect(hash, BlobStore.hashOf(photo));
    final onDisk = await store.file(hash, 'jpg').readAsBytes();
    expect(utf8.decode(onDisk, allowMalformed: true), isNot(contains('Pfannkuchen')));
    expect(await store.read(hash, 'jpg'), photo);

    final tone = utf8.encode('RIFF Ton');
    final toneHash = await store.save(tone, 'wav');
    expect(await store.file(toneHash, 'wav').readAsBytes(), tone);
    expect(await store.list(), unorderedEquals([(hash, 'jpg'), (toneHash, 'wav')]));
  });

  test('ein anderes Gerät prüft am Klartext-Hash und verschlüsselt mit eigenem Schlüssel', () async {
    final pc = BlobStore(Directory('${temp.path}/pc'), cipher: AesGcmBlobCipher(List.filled(32, 1)));
    final phone = BlobStore(Directory('${temp.path}/phone'), cipher: AesGcmBlobCipher(List.filled(32, 2)));
    final photo = utf8.encode('Foto vom Kuchen');
    final hash = await pc.save(photo, 'jpg');
    final sent = (await pc.read(hash, 'jpg'))!;
    expect(await phone.saveVerified(hash, 'jpg', utf8.encode('manipuliert')), isFalse);
    expect(await phone.saveVerified(hash, 'jpg', sent), isTrue);
    expect(await phone.read(hash, 'jpg'), photo);
    expect(
      await phone.file(hash, 'jpg').readAsBytes(),
      isNot(await pc.file(hash, 'jpg').readAsBytes()),
    );
  });

  test('ältere unverschlüsselte Bilder bleiben lesbar, fremde Schlüssel nicht', () async {
    final plain = BlobStore(temp);
    final photo = utf8.encode('altes Bild');
    final hash = await plain.save(photo, 'png');
    final withKey = BlobStore(temp, cipher: AesGcmBlobCipher(List.filled(32, 3)));
    expect(await withKey.read(hash, 'png'), photo);

    final other = await withKey.save(utf8.encode('neues Bild'), 'jpg');
    final wrongKey = BlobStore(temp, cipher: AesGcmBlobCipher(List.filled(32, 4)));
    expect(await wrongKey.read(other, 'jpg'), isNull);
  });
}
