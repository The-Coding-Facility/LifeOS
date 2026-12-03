import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_kitchen/lifeos_kitchen.dart';
import 'package:lifeos_persistence/lifeos_persistence.dart';

void main() {
  late LifeosDatabase db;
  late Directory temp;
  late RecipeRepository recipes;

  setUp(() async {
    db = LifeosDatabase(NativeDatabase.memory());
    temp = await Directory.systemTemp.createTemp('lifeos_recipe_');
    recipes = RecipeRepository(db, await ChangeRecorder.open(db), files: BlobStore(temp));
  });

  tearDown(() async {
    await db.close();
    await temp.delete(recursive: true);
  });

  test('Foto setzen, als Datei für den Sync anmelden, entfernen', () async {
    final id = await recipes.create(const RecipeDraft(title: 'Pfannkuchen'));
    final photo = utf8.encode('jpeg');
    await recipes.setImage(id, photo);

    final recipe = (await recipes.watchAll().first).single;
    final hash = BlobStore.hashOf(photo);
    expect(recipe.imageHash, hash);
    expect(await recipes.imageBytes(hash), photo);
    final blob = (await db.select(db.blobs).get()).single;
    expect(blob.id, hash);
    expect(blob.kind, 'image');
    expect(blob.extension, 'jpg');

    await recipes.setImage(id, photo);
    expect((await db.select(db.blobs).get()).length, 1, reason: 'gleiches Foto, keine zweite Datei');

    await recipes.removeImage(id);
    expect((await recipes.watchAll().first).single.imageHash, isNull);
  });

  test('ohne Ablage gibt es eine klare Meldung', () async {
    final noFiles = RecipeRepository(db, await ChangeRecorder.open(db));
    final id = await noFiles.create(const RecipeDraft(title: 'Suppe'));
    await expectLater(noFiles.setImage(id, [1, 2, 3]), throwsStateError);
    expect(await noFiles.imageBytes('0' * 64), isNull);
  });
}
