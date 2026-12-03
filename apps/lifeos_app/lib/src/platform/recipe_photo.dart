import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';

/// Foto mit Kamera oder aus Galerie/Datei, verkleinert als JPEG.
Future<List<int>?> pickRecipePhoto({required bool camera}) async {
  final file = await ImagePicker().pickImage(
    source: camera ? ImageSource.camera : ImageSource.gallery,
    requestFullMetadata: false,
  );
  if (file == null) return null;
  final bytes = await file.readAsBytes();
  return Isolate.run(() => shrinkPhoto(bytes));
}

/// Dreht nach EXIF, verkleinert auf höchstens [maxSide] Pixel an der
/// längsten Seite und speichert als JPEG mit Qualität 85.
Uint8List shrinkPhoto(Uint8List bytes, {int maxSide = 1600}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) throw ArgumentError('Dieses Bildformat wird nicht unterstützt.');
  var image = img.bakeOrientation(decoded);
  if (image.width > maxSide || image.height > maxSide) {
    image = image.width >= image.height ? img.copyResize(image, width: maxSide) : img.copyResize(image, height: maxSide);
  }
  return img.encodeJpg(image, quality: 85);
}
