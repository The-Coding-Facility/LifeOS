import 'dart:io';

import 'package:lifeos_persistence/lifeos_persistence.dart';
import 'package:test/test.dart';

void main() {
  late Directory dir;
  late BlobStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('lifeos_blobs');
    store = BlobStore(Directory('${dir.path}/files'));
  });

  tearDown(() => dir.delete(recursive: true));

  test('speichert unter dem Hash und liest zurück', () async {
    final hash = await store.save([1, 2, 3], 'mp3');
    expect(hash, BlobStore.hashOf([1, 2, 3]));
    expect(BlobStore.validHash(hash), isTrue);
    expect(store.has(hash, 'mp3'), isTrue);
    expect(store.file(hash, 'mp3').path, endsWith('$hash.mp3'));
    expect(await store.read(hash, 'mp3'), [1, 2, 3]);
    await store.remove(hash, 'mp3');
    expect(store.has(hash, 'mp3'), isFalse);
  });

  test('fremde Dateien nur mit passendem Hash', () async {
    final hash = BlobStore.hashOf([9, 9]);
    expect(await store.saveVerified(hash, 'wav', [9, 8]), isFalse);
    expect(store.has(hash, 'wav'), isFalse);
    expect(await store.saveVerified(hash, 'wav', [9, 9]), isTrue);
    expect(store.has(hash, 'wav'), isTrue);
  });

  test('ungültige Namen erzeugen nie einen Pfad', () {
    expect(() => store.file('../../etc/passwd', 'mp3'), throwsArgumentError);
    expect(() => store.file(BlobStore.hashOf([1]), 'm/p3'), throwsArgumentError);
    expect(store.has('abc', 'mp3'), isFalse);
    expect(BlobStore.validExtension('mp3'), isTrue);
    expect(BlobStore.validExtension('MP3'), isFalse);
  });
}
