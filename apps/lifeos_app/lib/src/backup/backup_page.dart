import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';
import 'package:lifeos_security/lifeos_security.dart';

import '../app_providers.dart';
import 'backup_files.dart';

/// Einstellungen → Sicherung: von Hand sichern, automatisch am PC,
/// wiederherstellen.
class BackupPage extends ConsumerStatefulWidget {
  const BackupPage({super.key});

  @override
  ConsumerState<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends ConsumerState<BackupPage> {
  var _busy = false;
  DateTime? _last;
  AutoBackupStatus? _auto;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final last = await ref.read(backupServiceProvider).lastBackup();
    final auto = await ref.read(autoBackupProvider)?.status();
    if (!mounted) return;
    setState(() {
      _last = last;
      _auto = auto;
    });
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _guard(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } on Object catch (error) {
      _message('$error');
    } finally {
      if (mounted) setState(() => _busy = false);
      await _refresh();
    }
  }

  Future<void> _backupNow() async {
    final password = await askNewBackupPassword(context);
    if (password == null) return;
    final service = ref.read(backupServiceProvider);
    await _guard(() async {
      final bytes = await service.create(password);
      final saved = await saveBackupFile(service.suggestedFileName(), bytes);
      if (!saved) return;
      await service.recordBackup();
      _message('Sicherung gespeichert. Bewahre das Passwort gut auf.');
    });
  }

  Future<void> _enableAuto(AutoBackup auto) async {
    final folder = await pickBackupFolder();
    if (folder == null || !mounted) return;
    final password = await askNewBackupPassword(
      context,
      note: 'Der PC merkt sich dieses Passwort in seinem Schlüsselspeicher, damit er jede Woche allein sichern kann.',
    );
    if (password == null) return;
    await _guard(() async {
      await auto.enable(folder, password);
      _message('Automatische Sicherung ist an. Die erste liegt schon im Ordner.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auto = ref.watch(autoBackupProvider);
    final autoStatus = _auto;
    final last = _last;
    return Scaffold(
      appBar: AppBar(title: const Text('Sicherung')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Eine Sicherung enthält alle Daten, Rezeptfotos und eigenen Wecktöne in einer verschlüsselten Datei. '
              'Ohne das Backup-Passwort lässt sie sich nicht öffnen – auch nicht von mir oder dir.',
              style: theme.textTheme.bodyMedium,
            ),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text(last == null ? 'Noch keine Sicherung' : 'Letzte Sicherung: ${_when(last)}'),
            ),
            FilledButton.icon(
              onPressed: _backupNow,
              icon: const Icon(Icons.save_alt),
              label: Text(Platform.isWindows ? 'Jetzt sichern …' : 'Jetzt sichern und teilen …'),
            ),
            if (auto != null) ...[
              const Divider(height: 32),
              Text('Automatisch jede Woche', style: theme.textTheme.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Der PC legt einmal pro Woche eine Sicherung in einen Ordner, z. B. OneDrive oder einen USB-Stick, '
                'und behält die letzten vier.',
                style: theme.textTheme.bodySmall,
              ),
              if (autoStatus != null && autoStatus.enabled) ...[
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    autoStatus.error == null ? Icons.event_repeat : Icons.error_outline,
                    color: autoStatus.error == null ? null : theme.colorScheme.error,
                  ),
                  title: Text(autoStatus.folder!),
                  subtitle: Text(
                    autoStatus.error ??
                        (autoStatus.last == null ? 'Noch nicht gesichert' : 'Zuletzt ${_when(autoStatus.last!)}'),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(onPressed: () => _enableAuto(auto), child: const Text('Ordner oder Passwort ändern')),
                    TextButton(
                      onPressed: () => _guard(() async {
                        await auto.disable();
                        _message('Automatische Sicherung ist aus.');
                      }),
                      child: const Text('Ausschalten'),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _enableAuto(auto),
                  icon: const Icon(Icons.folder_open),
                  label: const Text('Ordner wählen und einschalten …'),
                ),
              ],
            ],
            const Divider(height: 32),
            Text('Wiederherstellen', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Ersetzt alle Daten auf diesem Gerät durch die Sicherung. Danach beendet sich LifeOS einmal, '
              'und du koppelst deine Geräte neu.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => startRestore(context, ref),
              icon: const Icon(Icons.restore),
              label: const Text('Sicherung einspielen …'),
            ),
          ],
        ),
      ),
    );
  }
}

String _when(DateTime utc) {
  final local = utc.toLocal();
  return '${formatDate(local)}, ${formatTime(local)}';
}

/// PIN-Einrichtung eines neuen Geräts mit „Aus Sicherung wiederherstellen“.
class SetupWithRestore extends ConsumerWidget {
  const SetupWithRestore({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      PinSetupPage(onRestore: () => startRestore(context, ref));
}

/// Wählt eine Sicherung, fragt das Passwort und spielt sie ein. Danach
/// beendet sich die App, damit sie mit neuer Geräte-ID startet.
Future<void> startRestore(BuildContext context, WidgetRef ref) async {
  final service = ref.read(backupServiceProvider);
  final Uint8List? bytes;
  try {
    bytes = await pickBackupFile();
  } on Object catch (error) {
    if (context.mounted) await _showInfo(context, 'Datei nicht lesbar', '$error');
    return;
  }
  if (bytes == null || !context.mounted) return;
  final BackupHeader header;
  try {
    header = service.inspect(bytes);
  } on BackupException catch (error) {
    await _showInfo(context, 'Nicht möglich', error.message);
    return;
  }
  final created = header.created;
  final password = await askBackupPassword(
    context,
    title: created == null ? 'Sicherung einspielen' : 'Sicherung vom ${_when(created)}',
    message: 'Alle Daten auf diesem Gerät werden durch die Sicherung ersetzt.',
  );
  if (password == null || !context.mounted) return;

  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 16),
            Expanded(child: Text('Sicherung wird eingespielt …')),
          ],
        ),
      ),
    ),
  );
  try {
    await service.restore(bytes, password);
  } on BackupException catch (error) {
    navigator.pop();
    if (context.mounted) await _showInfo(context, 'Nicht wiederhergestellt', error.message);
    return;
  } on Object catch (error) {
    navigator.pop();
    if (context.mounted) await _showInfo(context, 'Nicht wiederhergestellt', '$error');
    return;
  }
  navigator.pop();
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => AlertDialog(
      title: const Text('Wiederhergestellt'),
      content: const Text(
        'LifeOS wird jetzt beendet. Öffne die App danach neu und entsperre sie mit der PIN aus der Sicherung. '
        'Deine anderen Geräte koppelst du danach neu; die Google-Anmeldung machst du auf diesem Gerät neu.',
      ),
      actions: [FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Beenden'))],
    ),
  );
  exit(0);
}

Future<void> _showInfo(BuildContext context, String title, String message) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('OK'))],
      ),
    );

/// Fragt ein Passwort ab, erstellt die Sicherung und lässt sie speichern.
/// `true`, wenn sie gespeichert wurde; Fehler werden angezeigt.
Future<bool> createBackupInteractive(BuildContext context, WidgetRef ref, {String? note}) async {
  final password = await askNewBackupPassword(context, note: note);
  if (password == null || !context.mounted) return false;
  final service = ref.read(backupServiceProvider);
  final navigator = Navigator.of(context, rootNavigator: true);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (context) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            CircularProgressIndicator(),
            SizedBox(width: 20),
            Expanded(child: Text('Sichere deine Daten …')),
          ],
        ),
      ),
    ),
  );
  try {
    final bytes = await service.create(password);
    navigator.pop();
    final saved = await saveBackupFile(service.suggestedFileName(), bytes);
    if (saved) await service.recordBackup();
    return saved;
  } on Object catch (error) {
    if (navigator.canPop()) navigator.pop();
    if (context.mounted) await _showInfo(context, 'Sicherung fehlgeschlagen', '$error');
    return false;
  }
}

/// Fragt ein neues Backup-Passwort zweimal ab; `null` bei Abbruch.
Future<String?> askNewBackupPassword(BuildContext context, {String? note}) {
  return showDialog<String>(context: context, builder: (context) => _NewPasswordDialog(note: note));
}

/// Fragt das Passwort einer vorhandenen Sicherung ab; `null` bei Abbruch.
Future<String?> askBackupPassword(BuildContext context, {required String title, required String message}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(message),
          const SizedBox(height: 12),
          TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Backup-Passwort'),
            onSubmitted: (value) => Navigator.of(context).pop(value),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen')),
        FilledButton(onPressed: () => Navigator.of(context).pop(controller.text), child: const Text('Einspielen')),
      ],
    ),
  );
}

class _NewPasswordDialog extends StatefulWidget {
  const _NewPasswordDialog({this.note});

  final String? note;

  @override
  State<_NewPasswordDialog> createState() => _NewPasswordDialogState();
}

class _NewPasswordDialogState extends State<_NewPasswordDialog> {
  final _first = TextEditingController();
  final _second = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    if (_first.text.length < BackupFormat.minPasswordLength) {
      setState(() => _error = 'Mindestens ${BackupFormat.minPasswordLength} Zeichen.');
      return;
    }
    if (_first.text != _second.text) {
      setState(() => _error = 'Die beiden Eingaben stimmen nicht überein.');
      return;
    }
    Navigator.of(context).pop(_first.text);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Backup-Passwort'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Ohne dieses Passwort lässt sich die Sicherung nie wieder öffnen. Schreib es dir auf.'),
          if (widget.note != null) ...[const SizedBox(height: 8), Text(widget.note!)],
          const SizedBox(height: 12),
          TextField(
            controller: _first,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'Passwort (mindestens 10 Zeichen)'),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _second,
            obscureText: true,
            decoration: InputDecoration(labelText: 'Passwort wiederholen', errorText: _error),
            onSubmitted: (_) => _submit(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen')),
        FilledButton(onPressed: _submit, child: const Text('Weiter')),
      ],
    );
  }
}
