import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lifeos_app/src/dashboard_page.dart';
import 'package:lifeos_dashboard/lifeos_dashboard.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:path/path.dart' as p;

import 'support/sample_world.dart';

/// Erzeugt Bilder der Übersicht unter `build/screenshots`, damit das
/// Aussehen ohne Gerät geprüft werden kann (CI lädt sie hoch). Mit echter
/// Schrift, wenn das Flutter-SDK sie mitbringt, sonst mit der Testschrift.
final _shot = GlobalKey();

Future<void> _loadFonts() async {
  final roboto = FontLoader('Roboto');
  final icons = FontLoader('MaterialIcons');
  final found = <String>[];
  void scan(String path, bool Function(String name) isText) {
    final dir = Directory(path);
    if (!dir.existsSync()) return;
    for (final file in dir.listSync(recursive: true).whereType<File>()) {
      final name = p.basename(file.path);
      final bytes = Future.value(ByteData.sublistView(file.readAsBytesSync()));
      if (isText(name)) {
        roboto.addFont(bytes);
        found.add(name);
      } else if (name.toLowerCase().startsWith('materialicons-regular') && !found.contains(name)) {
        icons.addFont(bytes);
        found.add(name);
      }
    }
  }

  final sdkFonts = [
    if (Platform.environment['FLUTTER_ROOT'] case final root?) p.join(root, 'bin', 'cache', 'artifacts', 'material_fonts'),
    p.join(p.dirname(p.dirname(p.dirname(Platform.resolvedExecutable))), 'material_fonts'),
  ];
  for (final path in sdkFonts) {
    scan(path, (name) => name.startsWith('Roboto-') && name.endsWith('.ttf'));
    if (found.isNotEmpty) break;
  }
  // Ohne Roboto im SDK: Segoe UI von Windows sieht ähnlich genug aus.
  if (!found.any((name) => name.startsWith('Roboto')) && Platform.isWindows) {
    final windows = Platform.environment['WINDIR'] ?? r'C:\Windows';
    final dir = Directory(p.join(windows, 'Fonts'));
    if (dir.existsSync()) {
      for (final file in dir.listSync().whereType<File>()) {
        final name = p.basename(file.path).toLowerCase();
        if (const {'segoeui.ttf', 'segoeuib.ttf', 'seguisb.ttf', 'segoeuil.ttf'}.contains(name)) {
          roboto.addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
          found.add(name);
        }
      }
    }
  }
  // ignore: avoid_print
  print('Schriften für Vorschaubilder (gesucht in ${sdkFonts.join(' | ')}): ${found.join(', ')}');
  await roboto.load();
  await icons.load();
}

Future<void> _save(WidgetTester tester, String name) async {
  final boundary = _shot.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final bytes = await tester.runAsync(() async {
    final image = await boundary.toImage();
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    return data!.buffer.asUint8List();
  });
  final dir = Directory(p.join('build', 'screenshots'))..createSync(recursive: true);
  File(p.join(dir.path, '$name.png')).writeAsBytesSync(bytes!);
  // In der CI zusätzlich ins Protokoll, falls das Artefakt nicht erreichbar ist.
  if (Platform.environment['CI'] == 'true') {
    final text = base64Encode(bytes);
    const chunk = 3000;
    for (var i = 0; i * chunk < text.length; i++) {
      // ignore: avoid_print
      print('LIFEOS-SHOT $name $i ${text.substring(i * chunk, math.min((i + 1) * chunk, text.length))}');
    }
  }
}

Future<void> _show(WidgetTester tester, Size size, DeviceClass deviceClass, Brightness brightness) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(RepaintBoundary(
    key: _shot,
    child: sampleScope(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildLifeosTheme(brightness),
        home: DashboardPage(deviceClass: deviceClass),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(_loadFonts);

  const views = {
    'handy': (Size(412, 1900), DeviceClass.phone),
    'tablet': (Size(820, 1500), DeviceClass.phone),
    'pc': (Size(1440, 1300), DeviceClass.desktop),
  };

  for (final MapEntry(key: name, value: (size, deviceClass)) in views.entries) {
    for (final brightness in Brightness.values) {
      testWidgets('Bild der Übersicht: $name, ${brightness.name}', (tester) async {
        await _show(tester, size, deviceClass, brightness);
        expect(tester.takeException(), isNull);
        await _save(tester, 'uebersicht-$name-${brightness.name}');
      });
    }
  }

  testWidgets('Bild der Übersicht: Bearbeiten am Handy', (tester) async {
    await _show(tester, const Size(412, 1900), DeviceClass.phone, Brightness.light);
    await tester.tap(find.byTooltip('Übersicht anpassen'));
    await tester.pumpAndSettle();
    await _save(tester, 'uebersicht-handy-bearbeiten');
  });
}
