import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../app_lock_controller.dart';
import '../biometric.dart';
import 'auth_layout.dart';

/// Sperrbildschirm: PIN eingeben.
class LockPage extends ConsumerStatefulWidget {
  const LockPage({super.key, required this.onForgotPin});

  /// Öffnet den Reset mit Wiederherstellungscode.
  final VoidCallback onForgotPin;

  @override
  ConsumerState<LockPage> createState() => _LockPageState();
}

class _LockPageState extends ConsumerState<LockPage> {
  final _pin = TextEditingController();
  String? _error;
  bool _busy = false;

  var _biometricAsked = false;

  @override
  void initState() {
    super.initState();
    // Einmal von selbst fragen, sobald die Seite steht.
    WidgetsBinding.instance.addPostFrameCallback((_) => _biometric(auto: true));
  }

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _biometric({bool auto = false}) async {
    final auth = ref.read(biometricAuthProvider);
    final lock = ref.read(appLockControllerProvider);
    if (auth == null || !lock.biometricEnabled || _busy) return;
    if (auto && _biometricAsked) return;
    _biometricAsked = true;
    setState(() => _busy = true);
    await lock.unlockWithBiometrics(auth);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _submit() async {
    if (_busy || _pin.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref.read(appLockControllerProvider).unlock(_pin.text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _pin.clear();
      _error = switch (result) {
        UnlockSuccess() => null,
        UnlockWrongPin(retryAfter: final DateTime until) =>
          'Falsche PIN. Nächster Versuch ab ${formatClockTime(until)}.',
        UnlockWrongPin() => 'Falsche PIN.',
        UnlockBlocked(:final retryAfter) =>
          'Zu viele Fehlversuche. Nächster Versuch ab ${formatClockTime(retryAfter)}.',
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(biometricAuthProvider);
    return AuthLayout(
      title: 'LifeOS ist gesperrt',
      subtitle: 'Gib deine PIN ein.',
      children: [
        PinField(
          controller: _pin,
          label: 'PIN',
          autofocus: true,
          errorText: _error,
          enabled: !_busy,
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 24),
        BusyButton(label: 'Entsperren', busy: _busy, onPressed: _submit),
        if (auth != null && ref.watch(appLockControllerProvider).biometricEnabled) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _biometric,
            icon: const Icon(Icons.fingerprint),
            label: Text('Mit ${auth.name} entsperren'),
          ),
        ],
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : widget.onForgotPin,
          child: const Text('PIN vergessen?'),
        ),
      ],
    );
  }
}
