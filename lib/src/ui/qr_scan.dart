import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import 'icons.dart';
import 'theme.dart';

/// Сканер QR-кодов есть только на телефоне.
bool get canScanQr => Platform.isAndroid;

/// Камера на весь экран: возвращает текст первого QR-кода или null, если закрыли.
Future<String?> scanQr(BuildContext context) =>
    Navigator.of(context).push<String>(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const _QrPage()));

class _QrPage extends StatefulWidget {
  const _QrPage();

  @override
  State<_QrPage> createState() => _QrPageState();
}

class _QrPageState extends State<_QrPage> {
  final _ctl = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture c) {
    if (_done) return;
    final v = c.barcodes.map((b) => b.rawValue?.trim() ?? '').firstWhere((s) => s.isNotEmpty, orElse: () => '');
    if (v.isEmpty) return;
    _done = true;
    Navigator.pop(context, v);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final box = size.shortestSide * 0.68;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(
            controller: _ctl,
            onDetect: _onDetect,
            errorBuilder: (context, e) => Center(
              child: Padding(
                padding: const EdgeInsets.all(Sp.xl),
                child: Text(
                  e.errorCode == MobileScannerErrorCode.permissionDenied
                      ? 'Нет доступа к камере. Разрешите его в настройках Android.'
                      : 'Камера недоступна',
                  textAlign: TextAlign.center,
                  style: Tx.body.copyWith(color: Colors.white),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              width: box,
              height: box,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 2),
                borderRadius: BorderRadius.circular(Rad.card),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(Sp.lg),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Закрыть',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Lu.x, color: Colors.white),
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Фонарик',
                        onPressed: _ctl.toggleTorch,
                        icon: const Icon(Lu.sun, color: Colors.white),
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    'Наведите камеру на QR-код подписки',
                    textAlign: TextAlign.center,
                    style: Tx.body.copyWith(color: Colors.white),
                  ),
                  const SizedBox(height: Sp.xl),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
