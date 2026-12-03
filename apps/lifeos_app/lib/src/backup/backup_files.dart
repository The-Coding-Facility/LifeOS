import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

const XTypeGroup _backupType = XTypeGroup(label: 'LifeOS-Sicherung', extensions: ['lifeos']);

bool get _isPhone => Platform.isAndroid || Platform.isIOS;

/// Speichert eine Sicherung: am PC über „Speichern unter“, am Handy über den
/// Teilen-Dialog (Google Drive, Dateien, Mail …). `false` bei Abbruch.
Future<bool> saveBackupFile(String name, List<int> bytes) async {
  if (_isPhone) {
    final directory = await getTemporaryDirectory();
    final file = File(p.join(directory.path, name));
    await file.writeAsBytes(bytes, flush: true);
    final result = await SharePlus.instance.share(ShareParams(files: [XFile(file.path)], subject: name));
    return result.status != ShareResultStatus.dismissed;
  }
  final location = await getSaveLocation(suggestedName: name, acceptedTypeGroups: const [_backupType]);
  if (location == null) return false;
  await File(location.path).writeAsBytes(bytes, flush: true);
  return true;
}

/// Wählt eine Sicherungsdatei; `null` bei Abbruch.
Future<Uint8List?> pickBackupFile() async {
  final file = await openFile(acceptedTypeGroups: _isPhone ? const [] : const [_backupType]);
  return file?.readAsBytes();
}

/// Ordner für die automatische Sicherung (nur PC).
Future<String?> pickBackupFolder() => getDirectoryPath(confirmButtonText: 'Diesen Ordner nehmen');
