import 'dart:io';

import 'package:flutter/material.dart';
import 'package:lifeos_sync/lifeos_sync.dart';

import 'qr_scan_page.dart';

/// Verbindet dieses Gerät mit einem anderen, das gerade eine Kopplung
/// anbietet: per QR-Code (Android), über „Geräte in der Nähe“ plus Code
/// oder mit eingetippter Adresse. Schließt sich mit `true`, wenn die
/// Kopplung geklappt hat.
class JoinDialog extends StatefulWidget {
  const JoinDialog({super.key, required this.service});

  final SyncService service;

  @override
  State<JoinDialog> createState() => _JoinDialogState();
}

class _JoinDialogState extends State<JoinDialog> {
  final _address = TextEditingController();
  final _code = TextEditingController();
  PairingCandidate? _selected;
  var _manual = false;
  String? _error;
  bool _busy = false;

  static bool get _canScan => Platform.isAndroid || Platform.isIOS;

  @override
  void dispose() {
    _address.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() join) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await join();
      if (mounted) Navigator.of(context).pop(true);
    } on FormatException {
      if (mounted) setState(() => _error = 'Bitte die Adresse eingeben, z. B. 192.168.178.20:47321.');
    } on Object catch (error) {
      if (mounted) setState(() => _error = describeSyncError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final scanned = await Navigator.of(context).push<ScannedPairing>(
      MaterialPageRoute(builder: (_) => const QrScanPage()),
    );
    if (scanned == null || !mounted) return;
    await _run(() => widget.service.joinWithAny(addresses: scanned.addresses, code: scanned.code));
  }

  Future<void> _connect() async {
    final selected = _selected;
    if (_manual || selected == null) {
      await _run(() => widget.service.joinWith(address: _address.text, code: _code.text).then((_) {}));
    } else {
      await _run(() => widget.service.joinWithAny(addresses: selected.addresses, code: _code.text).then((_) {}));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text('Mit anderem Gerät verbinden'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Öffne auf dem anderen Gerät „Gerät hinzufügen“. Beide Geräte müssen im selben WLAN sein.',
              ),
              if (_canScan) ...[
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy ? null : _scan,
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('QR-Code scannen'),
                ),
              ],
              const SizedBox(height: 16),
              Text('Geräte in der Nähe', style: theme.textTheme.labelLarge),
              StreamBuilder<List<PairingCandidate>>(
                stream: widget.service.pairingCandidateChanges,
                builder: (context, snapshot) {
                  final candidates = snapshot.data ?? const <PairingCandidate>[];
                  if (candidates.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text('Suche … Das andere Gerät muss „Gerät hinzufügen“ geöffnet haben.',
                                style: theme.textTheme.bodySmall),
                          ),
                        ],
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final candidate in candidates)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            _selected?.serviceName == candidate.serviceName && !_manual
                                ? Icons.radio_button_checked
                                : Icons.radio_button_unchecked,
                          ),
                          title: Text(candidate.name),
                          subtitle: Text(candidate.addresses.first),
                          onTap: _busy
                              ? null
                              : () => setState(() {
                                    _selected = candidate;
                                    _manual = false;
                                  }),
                        ),
                    ],
                  );
                },
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: _busy ? null : () => setState(() => _manual = !_manual),
                  child: Text(_manual ? 'Gerät aus der Liste wählen' : 'Adresse selbst eingeben'),
                ),
              ),
              if (_manual)
                TextField(
                  controller: _address,
                  enabled: !_busy,
                  keyboardType: TextInputType.url,
                  decoration: const InputDecoration(labelText: 'Adresse', hintText: '192.168.178.20:47321'),
                ),
              const SizedBox(height: 12),
              TextField(
                controller: _code,
                enabled: !_busy,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  labelText: 'Code',
                  hintText: 'XXXX-XXXX-XXXX-XXXX',
                  errorText: _error,
                  errorMaxLines: 3,
                ),
                onSubmitted: (_) => _connect(),
              ),
              const SizedBox(height: 12),
              Text(
                'Hinweis: Gibt es auf diesem Gerät schon Einträge, werden sie mit denen des anderen Geräts zusammengeführt.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: _busy || (!_manual && _selected == null) ? null : _connect,
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Verbinden'),
        ),
      ],
    );
  }
}
