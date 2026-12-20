import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:qr/qr.dart';

/// 软件内嵌支付二维码渲染组件（纯 Flutter CustomPaint + package:qr，零 Material 依赖）
class XuezhangQrView extends StatelessWidget {
  const XuezhangQrView({
    super.key,
    this.data,
    this.imageBytes,
    this.size = 196,
  });

  final String? data;
  final Uint8List? imageBytes;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (imageBytes != null && imageBytes!.isNotEmpty) {
      return Container(
        width: size + 20,
        height: size + 20,
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFFFF),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFEBD9CE)),
          boxShadow: const <BoxShadow>[
            BoxShadow(
              color: Color(0x141A1311),
              blurRadius: 14,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Image.memory(
          imageBytes!,
          width: size,
          height: size,
          fit: BoxFit.contain,
        ),
      );
    }

    final payload = data?.trim() ?? '';
    if (payload.isEmpty) {
      return const SizedBox.shrink();
    }

    QrImage? qrImage;
    try {
      final qrCode = QrCode.fromData(
        data: payload,
        errorCorrectLevel: QrErrorCorrectLevel.M,
      );
      qrImage = QrImage(qrCode);
    } catch (_) {
      qrImage = null;
    }

    if (qrImage == null) {
      return const SizedBox.shrink();
    }

    return Container(
      width: size + 24,
      height: size + 24,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEBD9CE)),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: Color(0x141A1311),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: CustomPaint(
        size: Size.square(size),
        painter: _QrCodePainter(qrImage),
      ),
    );
  }
}

class _QrCodePainter extends CustomPainter {
  const _QrCodePainter(this.qrImage);

  final QrImage qrImage;

  @override
  void paint(Canvas canvas, Size size) {
    final count = qrImage.moduleCount;
    if (count <= 0) return;

    final paint = Paint()
      ..color = const Color(0xFF1A1311)
      ..style = PaintingStyle.fill
      ..isAntiAlias = false;

    final moduleSize = size.width / count;
    // 略微重叠 0.3px 避免高 DPI 下模块间出现细微白缝
    final drawSize = moduleSize + 0.3;

    for (var y = 0; y < count; y++) {
      for (var x = 0; x < count; x++) {
        if (qrImage.isDark(y, x)) {
          canvas.drawRect(
            Rect.fromLTWH(
              x * moduleSize,
              y * moduleSize,
              drawSize,
              drawSize,
            ),
            paint,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _QrCodePainter oldDelegate) =>
      oldDelegate.qrImage != qrImage;
}
