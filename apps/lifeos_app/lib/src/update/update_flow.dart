import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_providers.dart';
import '../backup/backup_page.dart';
import '../version.dart';
import 'update_service.dart';

/// Wird in Tests überschrieben.
final updateServiceProvider = Provider<UpdateService>(
  (ref) => UpdateService(currentVersion: appVersion, platform: currentUpdatePlatform),
);

/// Eintrag in den Einstellungen.
class UpdateTile extends ConsumerWidget {
  const UpdateTile({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTile(
        leading: const Icon(Icons.system_update_alt),
        title: const Text('Nach Updates suchen'),
        subtitle: const Text('Fragt bei GitHub nach einer neuen Version. Vorher wird gesichert, deine Daten bleiben.'),
        onTap: () => checkForUpdates(context, ref),
      );
}

/// Zeigt [message] mit Fortschrittskreis, solange [task] läuft.
Future<T> _busy<T>(BuildContext context, String message, Future<T> Function() task) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const CircularProgressIndicator(),
            const SizedBox(width: 20),
            Expanded(child: Text(message)),
          ],
        ),
      ),
    ),
  );
  try {
    return await task();
  } finally {
    navigator.pop();
  }
}

Future<void> _info(BuildContext context, String title, String message) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
      ),
    );

/// Sucht nach einer neuen Version und führt durch Sicherung, Download und
/// Installation.
Future<void> checkForUpdates(BuildContext context, WidgetRef ref) async {
  final service = ref.read(updateServiceProvider);
  final UpdateCheck check;
  try {
    check = await _busy(context, 'Suche nach Updates …', service.check);
  } on UpdateException catch (error) {
    if (context.mounted) await _info(context, 'Suche nicht möglich', error.message);
    return;
  }
  if (!context.mounted) return;
  final latest = check.latest;
  if (!check.available || latest == null) {
    await _info(context, 'Alles aktuell', 'Du hast schon die neueste Version ($appVersion).');
    return;
  }
  final backupFirst = await showDialog<bool>(
    context: context,
    builder: (context) => _UpdateDialog(latest: latest, platform: service.platform),
  );
  if (backupFirst == null || !context.mounted) return;
  await _install(context, ref, service, latest.asset!, backupFirst: backupFirst);
}

/// Sichert vorher (am PC still über die automatische Sicherung, sonst mit
/// Passwort und Speicherort). `true`, wenn eine Sicherung entstanden ist.
Future<bool> backupBeforeUpdate(BuildContext context, WidgetRef ref) async {
  final auto = ref.read(autoBackupProvider);
  if (auto != null && (await auto.status()).enabled && context.mounted) {
    final done = await _busy(context, 'Sichere deine Daten …', auto.runNow);
    if (done) return true;
  }
  if (!context.mounted) return false;
  return createBackupInteractive(context, ref, note: 'Sicherung vor dem Update. Leg die Datei an einen sicheren Ort.');
}

Future<void> _install(
  BuildContext context,
  WidgetRef ref,
  UpdateService service,
  ReleaseAsset asset, {
  required bool backupFirst,
}) async {
  if (backupFirst && !await backupBeforeUpdate(context, ref)) {
    if (!context.mounted) return;
    final goOn = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Ohne Sicherung weiter?'),
        content: const Text('Es wurde keine Sicherung erstellt. Deine Daten bleiben beim Update normalerweise erhalten, '
            'eine Sicherung schützt aber, falls doch etwas schiefgeht.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Abbrechen')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Ohne Sicherung weiter')),
        ],
      ),
    );
    if (goOn != true) return;
  }
  if (!context.mounted) return;

  final progress = ValueNotifier<(int, int)>((0, asset.size));
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => PopScope(canPop: false, child: _DownloadDialog(progress: progress)),
  );
  File file;
  try {
    final directory = await getTemporaryDirectory();
    file = await service.download(asset, directory, onProgress: (received, total) => progress.value = (received, total));
  } on UpdateException catch (error) {
    navigator.pop();
    if (context.mounted) await _info(context, 'Download fehlgeschlagen', error.message);
    return;
  } finally {
    // Der Dialog liest den Fortschritt noch beim Ausblenden.
    Future<void>.delayed(const Duration(seconds: 1), progress.dispose);
  }
  navigator.pop();
  if (!context.mounted) return;

  if (Platform.isWindows) {
    await launchWindowsInstaller(file);
    if (context.mounted) {
      await _info(
        context,
        'Update startet',
        'Bestätige gleich die Windows-Abfrage. LifeOS schließt sich für das Update und startet danach von selbst neu.',
      );
    }
    return;
  }
  final problem = await openAndroidInstaller(file);
  if (problem != null && context.mounted) {
    await _info(
      context,
      'Installation nicht gestartet',
      'Erlaube LifeOS in den Android-Einstellungen, Apps zu installieren '
          '(Apps → LifeOS → „Unbekannte Apps installieren“), und versuche es dann noch einmal.\n\n($problem)',
    );
  }
}

/// Startet den Installer still. Windows fragt nach Admin-Rechten; der
/// Installer schließt LifeOS und startet es danach neu.
Future<void> launchWindowsInstaller(File installer) async {
  String quote(String text) => "'${text.replaceAll("'", "''")}'";
  const arguments = ['/SILENT', '/SP-', '/SUPPRESSMSGBOXES', '/NOCANCEL', '/CLOSEAPPLICATIONS'];
  await Process.start(
    'powershell',
    [
      '-NoProfile',
      '-ExecutionPolicy',
      'Bypass',
      '-WindowStyle',
      'Hidden',
      '-Command',
      'Start-Process -FilePath ${quote(installer.path)} -ArgumentList ${arguments.map(quote).join(',')}',
    ],
    mode: ProcessStartMode.detached,
  );
}

/// Öffnet den Android-Installationsdialog. Gibt bei einem Problem dessen
/// Beschreibung zurück.
Future<String?> openAndroidInstaller(File apk) async {
  final result = await OpenFilex.open(apk.path, type: 'application/vnd.android.package-archive');
  return result.type == ResultType.done ? null : result.message;
}

class _DownloadDialog extends StatelessWidget {
  const _DownloadDialog({required this.progress});

  final ValueNotifier<(int, int)> progress;

  static String _mb(int bytes) => (bytes / (1024 * 1024)).toStringAsFixed(1).replaceAll('.', ',');

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Lade das Update …'),
        content: ValueListenableBuilder<(int, int)>(
          valueListenable: progress,
          builder: (context, value, _) {
            final (received, total) = value;
            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                LinearProgressIndicator(value: total > 0 ? (received / total).clamp(0.0, 1.0) : null),
                const SizedBox(height: 12),
                Text(total > 0 ? '${_mb(received)} von ${_mb(total)} MB' : '${_mb(received)} MB'),
              ],
            );
          },
        ),
      );
}

/// Zeigt, was neu ist, und fragt nach der Sicherung. Gibt `true`/`false`
/// (vorher sichern ja/nein) zurück oder `null` bei Abbruch.
class _UpdateDialog extends ConsumerStatefulWidget {
  const _UpdateDialog({required this.latest, required this.platform});

  final ReleaseInfo latest;
  final UpdatePlatform platform;

  @override
  ConsumerState<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends ConsumerState<_UpdateDialog> {
  var _backup = true;

  Future<void> _openPage() => launchUrl(widget.latest.pageUrl, mode: LaunchMode.externalApplication);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final latest = widget.latest;
    final unsignedPhone = widget.platform == UpdatePlatform.android && !kSignedBuild;
    final noFile = latest.asset == null;
    return AlertDialog(
      title: Text('LifeOS ${latest.version} ist da'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Du hast $appVersion.', style: theme.textTheme.bodySmall),
              if (latest.notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(latest.notes.replaceAll(RegExp(r'^#+\s*', multiLine: true), '')),
              ],
              const SizedBox(height: 16),
              if (unsignedPhone)
                const Text(
                  'Diese Handy-Version hat noch keinen festen Schlüssel. Einmalig musst du umziehen:\n'
                  '1. Sicherung erstellen und die Datei auf den PC legen.\n'
                  '2. LifeOS deinstallieren.\n'
                  '3. Die neue Version von der Release-Seite installieren.\n'
                  '4. Beim Einrichten „Aus Sicherung wiederherstellen“ wählen.\n'
                  'Danach installieren sich Updates direkt aus der App.',
                )
              else if (noFile)
                const Text('Für dieses Gerät liegt der neuen Version keine Installationsdatei bei.')
              else
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _backup,
                  onChanged: (value) => setState(() => _backup = value ?? true),
                  title: const Text('Vorher sichern (empfohlen)'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Später')),
        if (unsignedPhone) ...[
          TextButton(
            onPressed: () => createBackupInteractive(
              context,
              ref,
              note: 'Sicherung für den Umzug. Leg die Datei auf den PC, bevor du LifeOS deinstallierst.',
            ),
            child: const Text('Sicherung erstellen'),
          ),
          FilledButton(onPressed: _openPage, child: const Text('Release-Seite')),
        ] else if (noFile)
          FilledButton(onPressed: _openPage, child: const Text('Release-Seite'))
        else
          FilledButton(onPressed: () => Navigator.of(context).pop(_backup), child: const Text('Installieren')),
      ],
    );
  }
}
