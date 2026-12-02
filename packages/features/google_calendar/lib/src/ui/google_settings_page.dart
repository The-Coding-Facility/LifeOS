import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lifeos_calendar/lifeos_calendar.dart';
import 'package:lifeos_design_system/lifeos_design_system.dart';

import '../google_store.dart';
import '../google_sync.dart';
import '../providers.dart';

/// Einstellungen → Google Kalender: Zugangsdaten, Anmeldung dieses Geräts,
/// Kalenderauswahl, Standard-Kalender, Trennen.
class GoogleSettingsPage extends ConsumerStatefulWidget {
  const GoogleSettingsPage({super.key});

  @override
  ConsumerState<GoogleSettingsPage> createState() => _GoogleSettingsPageState();
}

class _GoogleSettingsPageState extends ConsumerState<GoogleSettingsPage> {
  final _clientId = TextEditingController();
  final _clientSecret = TextEditingController();
  var _secretVisible = false;
  var _editingClient = false;
  var _busy = false;

  @override
  void dispose() {
    _clientId.dispose();
    _clientSecret.dispose();
    super.dispose();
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
    }
  }

  Future<void> _saveClient() async {
    final id = _clientId.text.trim();
    final secret = _clientSecret.text.trim();
    if (!id.endsWith('.apps.googleusercontent.com')) {
      _message('Die Client-ID endet auf „.apps.googleusercontent.com“. Bitte vollständig einfügen.');
      return;
    }
    if (secret.isEmpty) {
      _message('Bitte auch das Client-Secret einfügen.');
      return;
    }
    await _guard(() async {
      await ref.read(googleSyncProvider).store.saveClient(id, secret);
      setState(() => _editingClient = false);
      _message('Zugangsdaten gespeichert. Sie gelten auch für deine anderen Geräte.');
    });
  }

  Future<void> _signIn() async {
    final sync = ref.read(googleSyncProvider);
    final browser = ref.read(googleBrowserProvider);
    await _guard(() async {
      _message('Der Browser öffnet sich. Melde dich an und kehre danach zu LifeOS zurück.');
      await sync.signIn(browser);
      await sync.run();
      final status = sync.current;
      _message(status.message ?? 'Mit Google verbunden.');
    });
  }

  Future<void> _syncNow() => _guard(() async {
        await runGoogleSyncAndReport(ref.read(googleSyncProvider));
        _message('Abgleich abgeschlossen.');
      });

  Future<void> _toggleCalendar(GoogleCalendarInfo calendar, bool selected) async {
    if (!selected) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('„${calendar.name}“ ausblenden?'),
          content: const Text('Die Termine dieses Kalenders verschwinden aus LifeOS. Bei Google bleiben sie.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Abbrechen')),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Ausblenden')),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    final sync = ref.read(googleSyncProvider);
    await _guard(() async {
      await sync.setCalendarSelected(calendar.id, selected);
      if (selected) await sync.run();
    });
  }

  Future<void> _upload(String calendarId, String name) => _guard(() async {
        final sync = ref.read(googleSyncProvider);
        final count = await sync.uploadExisting(calendarId);
        await sync.run();
        _message('$count Termine werden in „$name“ übernommen.');
      });

  Future<void> _disconnect() async {
    final keep = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Google trennen?'),
        content: const Text(
          'LifeOS meldet sich auf allen Geräten bei Google ab. Bei Google wird nichts gelöscht.\n\n'
          'Was soll mit den Google-Terminen in LifeOS passieren?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Abbrechen')),
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Aus LifeOS entfernen')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Als LifeOS-Termine behalten')),
        ],
      ),
    );
    if (keep == null) return;
    await _guard(() async {
      await ref.read(googleSyncProvider).signOut(keepEvents: keep);
      _message('Google ist getrennt.');
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final setup = ref.watch(googleSetupProvider).value ?? const GoogleSetup();
    final calendars = ref.watch(googleCalendarsProvider).value ?? const <GoogleCalendarInfo>[];
    final status = ref.watch(googleStatusProvider).value ?? const GoogleSyncStatus(GoogleSyncState.notConfigured);
    final events = ref.watch(eventsProvider).value ?? const <CalendarEvent>[];
    final localOnly = events.where((event) => event.calendarId == null).length;
    final signedIn = status.state == GoogleSyncState.ready ||
        status.state == GoogleSyncState.syncing ||
        status.state == GoogleSyncState.error;
    final connected = setup.enabled && signedIn;
    final writable = [for (final calendar in calendars) if (calendar.selected && calendar.writable) calendar];
    final defaultCalendar = writable.where((c) => c.id == setup.defaultCalendarId).firstOrNull;
    final showClientForm = !setup.configured || _editingClient;

    return Scaffold(
      appBar: AppBar(title: const Text('Google Kalender')),
      body: AbsorbPointer(
        absorbing: _busy,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Termine in beide Richtungen mit Google Kalender abgleichen. Dafür brauchst du einmal ein eigenes '
              'Google-Cloud-Projekt; die Schritte stehen in der Anleitung „LifeOS-Google-Einrichtung“.',
              style: theme.textTheme.bodyMedium,
            ),
            if (_busy) const Padding(padding: EdgeInsets.only(top: 12), child: LinearProgressIndicator()),
            const SizedBox(height: 16),
            Text('Zugangsdaten', style: theme.textTheme.titleMedium),
            if (showClientForm) ...[
              const SizedBox(height: 8),
              TextField(
                controller: _clientId,
                decoration: const InputDecoration(
                  labelText: 'Client-ID',
                  hintText: '…apps.googleusercontent.com',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _clientSecret,
                obscureText: !_secretVisible,
                decoration: InputDecoration(
                  labelText: 'Client-Secret',
                  suffixIcon: IconButton(
                    tooltip: _secretVisible ? 'Verbergen' : 'Anzeigen',
                    icon: Icon(_secretVisible ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _secretVisible = !_secretVisible),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton(onPressed: _saveClient, child: const Text('Speichern')),
                  if (setup.configured) ...[
                    const SizedBox(width: 8),
                    TextButton(onPressed: () => setState(() => _editingClient = false), child: const Text('Abbrechen')),
                  ],
                ],
              ),
            ] else
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.key_outlined),
                title: Text(_shortClientId(setup.clientId)),
                subtitle: const Text('Gilt für alle deine Geräte'),
                trailing: TextButton(
                  onPressed: () => setState(() {
                    _clientId.text = setup.clientId;
                    _clientSecret.text = setup.clientSecret;
                    _editingClient = true;
                  }),
                  child: const Text('Ändern'),
                ),
              ),
            if (setup.configured) ...[
              const Divider(height: 32),
              Text('Dieses Gerät', style: theme.textTheme.titleMedium),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(_statusIcon(status.state), color: status.state == GoogleSyncState.error ? theme.colorScheme.error : null),
                title: Text(_statusText(status, setup)),
                subtitle: status.message == null ? null : Text(status.message!),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (!signedIn || !setup.enabled)
                    FilledButton.icon(
                      onPressed: _signIn,
                      icon: const Icon(Icons.login),
                      label: const Text('Mit Google anmelden'),
                    )
                  else
                    FilledButton.icon(
                      onPressed: _syncNow,
                      icon: const Icon(Icons.cloud_sync_outlined),
                      label: const Text('Jetzt abgleichen'),
                    ),
                ],
              ),
            ],
            if (connected && !setup.uploadAsked && defaultCalendar != null && localOnly > 0) ...[
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Bisherige Termine übernehmen?', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 4),
                      Text(
                        'Du hast $localOnly Termine nur in LifeOS. Sollen sie auch in „${defaultCalendar.name}“ '
                        'bei Google erscheinen? Neue Termine landen ohnehin dort, solange du nichts anderes wählst.',
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        children: [
                          FilledButton(
                            onPressed: () => _upload(defaultCalendar.id, defaultCalendar.name),
                            child: const Text('Übernehmen'),
                          ),
                          TextButton(
                            onPressed: () => _guard(() => ref.read(googleSyncProvider).store.markUploadAsked()),
                            child: const Text('Nein, nur neue'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
            if (connected && calendars.isNotEmpty) ...[
              const Divider(height: 32),
              Text('Kalender in LifeOS anzeigen', style: theme.textTheme.titleMedium),
              for (final calendar in calendars)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: CircleAvatar(
                    radius: 8,
                    backgroundColor: calendar.colorValue == null ? theme.colorScheme.primary : Color(calendar.colorValue!),
                  ),
                  title: Text(calendar.name),
                  subtitle: calendar.isPrimary || !calendar.writable
                      ? Text([
                          if (calendar.isPrimary) 'Hauptkalender',
                          if (!calendar.writable) 'nur lesen',
                        ].join(' · '))
                      : null,
                  value: calendar.selected,
                  onChanged: (value) => _toggleCalendar(calendar, value),
                ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: ValueKey('standard-${setup.defaultCalendarId}'),
                initialValue: defaultCalendar?.id,
                decoration: const InputDecoration(labelText: 'Neue Termine anlegen in'),
                items: [
                  const DropdownMenuItem<String?>(value: null, child: Text('LifeOS (nur deine Geräte)')),
                  for (final calendar in writable) DropdownMenuItem<String?>(value: calendar.id, child: Text(calendar.name)),
                ],
                onChanged: (value) => _guard(() => ref.read(googleSyncProvider).store.setDefaultCalendar(value)),
              ),
            ],
            if (setup.enabled) ...[
              const Divider(height: 32),
              OutlinedButton.icon(
                onPressed: _disconnect,
                icon: const Icon(Icons.link_off),
                label: const Text('Google trennen'),
              ),
              const SizedBox(height: 4),
              Text(
                'Tags, Projekte, Erinnerungen und Trainingspläne bleiben immer in LifeOS und gehen nicht zu Google.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  static String _shortClientId(String id) {
    final cut = id.indexOf('-');
    return cut > 0 ? 'Client ${id.substring(0, cut)}-…' : id;
  }

  static IconData _statusIcon(GoogleSyncState state) => switch (state) {
        GoogleSyncState.ready => Icons.cloud_done_outlined,
        GoogleSyncState.syncing => Icons.cloud_sync_outlined,
        GoogleSyncState.error => Icons.cloud_off_outlined,
        GoogleSyncState.signedOut || GoogleSyncState.notConfigured => Icons.cloud_outlined,
      };

  static String _statusText(GoogleSyncStatus status, GoogleSetup setup) {
    final last = status.lastSync;
    final lastText = last == null ? '' : ' · zuletzt ${formatDate(last.toLocal())} ${formatTime(last.toLocal())}';
    return switch (status.state) {
      GoogleSyncState.notConfigured => 'Noch nicht eingerichtet',
      GoogleSyncState.signedOut => setup.enabled ? 'Dieses Gerät ist nicht angemeldet' : 'Nicht verbunden',
      GoogleSyncState.syncing => 'Gleicht gerade ab …',
      GoogleSyncState.ready => 'Verbunden$lastText',
      GoogleSyncState.error => 'Abgleich fehlgeschlagen$lastText',
    };
  }
}
