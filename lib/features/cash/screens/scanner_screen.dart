import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../app/lang.dart';

/// Camera view that returns the first barcode it reads (EAN, UPC, QR...).
class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> {
  final _camera = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
  );
  bool _done = false;

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  void _found(BarcodeCapture c) {
    if (_done) return;
    final code = c.barcodes
        .map((b) => b.rawValue ?? '')
        .firstWhere((v) => v.isNotEmpty, orElse: () => '');
    if (code.isEmpty) return;
    _done = true;
    Navigator.pop(context, code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(tr('Scan a barcode', 'Imbas kod bar')),
      actions: [
        IconButton(
          tooltip: tr('Light', 'Lampu'),
          icon: const Icon(Icons.flashlight_on_outlined),
          onPressed: _camera.toggleTorch,
        ),
      ],
    ),
    body: Stack(
      children: [
        MobileScanner(
          controller: _camera,
          onDetect: _found,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                tr(
                  'The camera could not start. Allow camera access for AkarApps in the phone settings.',
                  'Kamera tidak dapat dibuka. Benarkan akses kamera untuk AkarApps dalam tetapan telefon.',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        // A frame to aim with.
        Center(
          child: Container(
            width: 260,
            height: 140,
            decoration: BoxDecoration(
              border: Border.all(color: Colors.white70, width: 2),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 32,
          child: Text(
            tr(
              'Point at the barcode on the product',
              'Halakan ke kod bar produk',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white),
          ),
        ),
      ],
    ),
  );
}
