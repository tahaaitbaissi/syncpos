import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/theme/app_theme.dart';

/// Square QR code rendered with the terminal palette.
///
/// Uses [QrPainter] directly instead of `QrImageView`: the latter builds on a
/// `LayoutBuilder`, which cannot answer intrinsic-dimension queries inside
/// dialogs. QR codes need a light quiet zone and dark modules; the surface
/// token provides the light background and the primary text token the modules.
class SyncPosQrCode extends StatelessWidget {
  const SyncPosQrCode({
    super.key,
    required this.data,
    required this.semanticsLabel,
    this.size = 160,
  });

  final String data;
  final String semanticsLabel;
  final double size;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    late final QrPainter painter;
    try {
      painter = QrPainter(
        data: data,
        version: QrVersions.auto,
        errorCorrectionLevel: QrErrorCorrectLevel.M,
        gapless: true,
        eyeStyle: const QrEyeStyle(
          eyeShape: QrEyeShape.square,
          color: DesignTokens.textPrimary,
        ),
        dataModuleStyle: const QrDataModuleStyle(
          dataModuleShape: QrDataModuleShape.square,
          color: DesignTokens.textPrimary,
        ),
      );
    } catch (_) {
      return SizedBox(
        width: size,
        height: size,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.qr_code_2_outlined,
              size: 32,
              color: DesignTokens.textSecondary,
            ),
            const SizedBox(height: 8),
            Text(
              'QR indisponible',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      );
    }

    return Semantics(
      label: semanticsLabel,
      child: Container(
        color: DesignTokens.bgSurface,
        padding: const EdgeInsets.all(8),
        child: SizedBox.square(
          dimension: size,
          child: CustomPaint(painter: painter, size: Size.square(size)),
        ),
      ),
    );
  }
}
