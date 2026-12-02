import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// A QR code the scanner offers when there is no camera or nothing real to
/// scan (emulator, demo, evaluation set).
class TestCode {
  const TestCode(this.label, this.payload, {this.subtitle});

  final String label;
  final String payload;
  final String? subtitle;
}

/// Opens the camera and returns the text of the first QR code it sees, or
/// null if the user backs out. [testCodes] are offered under the viewfinder.
Future<String?> scanQr(
  BuildContext context, {
  required String title,
  required String hint,
  List<TestCode> testCodes = const [],
}) => Navigator.of(context).push<String>(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => QrScannerScreen(title: title, hint: hint, testCodes: testCodes),
  ),
);

/// Widget tests have no camera plugin, so the viewfinder is left out there.
final bool _hasCamera = !Platform.environment.containsKey('FLUTTER_TEST');

class QrScannerScreen extends StatefulWidget {
  const QrScannerScreen({super.key, required this.title, required this.hint, this.testCodes = const []});

  final String title;
  final String hint;
  final List<TestCode> testCodes;

  @override
  State<QrScannerScreen> createState() => _QrScannerScreenState();
}

class _QrScannerScreenState extends State<QrScannerScreen> {
  final MobileScannerController? _controller = _hasCamera
      ? MobileScannerController(formats: const [BarcodeFormat.qrCode], detectionSpeed: DetectionSpeed.noDuplicates)
      : null;
  bool _done = false;

  void _finish(String value) {
    if (_done) return;
    _done = true;
    Navigator.of(context).pop(value);
  }

  void _onDetect(BarcodeCapture capture) {
    final value = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstOrNull;
    if (value != null && value.isNotEmpty) _finish(value);
  }

  Future<void> _pickTestCode() async {
    final code = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const ListTile(
                title: Text('Use a test code', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Labelled codes from the evaluation set'),
              ),
              for (final t in widget.testCodes)
                ListTile(
                  leading: const Icon(Icons.qr_code_2),
                  title: Text(t.label),
                  subtitle: Text(t.subtitle ?? t.payload, maxLines: 1, overflow: TextOverflow.ellipsis),
                  onTap: () => Navigator.pop(c, t.payload),
                ),
            ],
          ),
        ),
      ),
    );
    if (code != null && mounted) _finish(code);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(widget.title, style: const TextStyle(color: Colors.white, fontSize: 20)),
        actions: [
          if (controller != null)
            IconButton(
              tooltip: 'Torch',
              color: Colors.white,
              icon: const Icon(Icons.flashlight_on),
              onPressed: () => controller.toggleTorch(),
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (controller != null)
                  MobileScanner(
                    controller: controller,
                    onDetect: _onDetect,
                    errorBuilder: (context, error) => _CameraProblem(error: error),
                  )
                else
                  const _CameraProblem(),
                IgnorePointer(child: CustomPaint(painter: _Viewfinder())),
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: 24,
                  child: Text(
                    widget.hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 16, shadows: [Shadow(blurRadius: 6)]),
                  ),
                ),
              ],
            ),
          ),
          if (widget.testCodes.isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white54),
                    ),
                    onPressed: _pickTestCode,
                    icon: const Icon(Icons.science_outlined),
                    label: const Text('Use a test code'),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _CameraProblem extends StatelessWidget {
  const _CameraProblem({this.error});

  final MobileScannerException? error;

  @override
  Widget build(BuildContext context) {
    final denied = error?.errorCode == MobileScannerErrorCode.permissionDenied;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.no_photography, color: Colors.white54, size: 48),
            const SizedBox(height: 12),
            Text(
              denied
                  ? 'TrustFlow needs the camera to scan QR codes. Allow it in your phone\'s settings.'
                  : 'The camera is not available. You can use a test code instead.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
      ),
    );
  }
}

/// Dimmed surround with a clear square in the middle.
class _Viewfinder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = size.shortestSide * 0.7;
    final rect = Rect.fromCenter(center: size.center(Offset.zero), width: side, height: side);
    final hole = RRect.fromRectAndRadius(rect, const Radius.circular(20));
    canvas.drawPath(
      Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), Path()..addRRect(hole)),
      Paint()..color = Colors.black54,
    );
    canvas.drawRRect(
      hole,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3,
    );
  }

  @override
  bool shouldRepaint(_Viewfinder old) => false;
}
