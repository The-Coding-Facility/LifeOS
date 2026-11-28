import 'package:flutter/material.dart';
import 'package:lifeos_sync/lifeos_sync.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Inhalt eines gelesenen Kopplungs-QR-Codes.
typedef ScannedPairing = ({String code, List<String> addresses, String name});

/// Kamera-Ansicht zum Scannen des Kopplungs-QR-Codes (nur Android).
/// Schließt sich mit dem gelesenen Inhalt.
class QrScanPage extends StatefulWidget {
  const QrScanPage({super.key});

  @override
  State<QrScanPage> createState() => _QrScanPageState();
}

class _QrScanPageState extends State<QrScanPage> {
  var _done = false;
  String? _hint;

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final barcode in capture.barcodes) {
      final value = barcode.rawValue;
      if (value == null) continue;
      final pairing = PairingQr.decode(value);
      if (pairing == null) {
        setState(() => _hint = 'Das ist kein LifeOS-Code.');
        continue;
      }
      _done = true;
      Navigator.of(context).pop<ScannedPairing>(pairing);
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('QR-Code scannen')),
      body: Stack(
        children: [
          MobileScanner(
            onDetect: _onDetect,
            errorBuilder: (context, error) => Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  'Die Kamera lässt sich nicht öffnen. Erlaube LifeOS den Zugriff auf die Kamera '
                  'oder koppele über die Liste „Geräte in der Nähe“.\n\n($error)',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  _hint ?? 'Richte die Kamera auf den QR-Code, den das andere Gerät unter „Gerät hinzufügen“ zeigt.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
