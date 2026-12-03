import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:lifeos_app/src/platform/recipe_photo.dart';
import 'package:lifeos_app/src/trash_page.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

void main() {
  test('Fotos werden auf höchstens 1600 Pixel verkleinert und als JPEG gespeichert', () {
    final wide = img.Image(width: 3200, height: 1600);
    final shrunk = shrinkPhoto(img.encodePng(wide));
    final decoded = img.decodeJpg(shrunk)!;
    expect(decoded.width, 1600);
    expect(decoded.height, 800);

    final tall = img.Image(width: 900, height: 2400);
    final tallShrunk = img.decodeJpg(shrinkPhoto(img.encodePng(tall)))!;
    expect(tallShrunk.height, 1600);
    expect(tallShrunk.width, 600);

    final small = img.decodeJpg(shrinkPhoto(img.encodePng(img.Image(width: 400, height: 300))))!;
    expect(small.width, 400);
    expect(() => shrinkPhoto(Uint8List.fromList([1, 2, 3])), throwsArgumentError);
  });

  test('Papierkorb-Gruppe wird lesbar beschrieben', () {
    TrashEntry entry(String title) => TrashEntry(
          entity: 'tasks',
          id: title,
          label: 'Aufgabe',
          title: title,
          deletedAt: DateTime.utc(2026, 12, 3, 9, 15),
          deletedBy: 'pc',
        );
    final group = TrashGroup([entry('Umzug'), entry('Kartons'), entry('Zähler'), entry('Post')]);
    expect(describeTrashGroup(group), startsWith('mit „Kartons“, „Zähler“ und 1 weiteren · gelöscht am '));
    expect(describeTrashGroup(TrashGroup([entry('Allein')])), startsWith('gelöscht am '));
  });
}
