import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../components/ui/primitives.dart';
import '../../../core/qr/qr_payload.dart';
import '../../../core/theme/app_theme.dart';

/// Camera scanner for product barcodes and product QR codes.
///
/// Returns the normalized product barcode through `Navigator.pop`. The manual
/// entry row is the fallback for denied camera permission and for desktop
/// platforms where the scanner plugin is unsupported.
class BarcodeScannerPage extends StatefulWidget {
  const BarcodeScannerPage({super.key, this.useCamera = true});

  /// Set to `false` in tests and manual-only embeds.
  final bool useCamera;

  @override
  State<BarcodeScannerPage> createState() => _BarcodeScannerPageState();
}

class _BarcodeScannerPageState extends State<BarcodeScannerPage> {
  final _manual = TextEditingController();
  MobileScannerController? _controller;
  var _handled = false;
  var _torchOn = false;
  String? _message;

  bool get _canUseCamera {
    if (!widget.useCamera) {
      return false;
    }
    // The web implementation runs in the browser, so the host OS reported by
    // defaultTargetPlatform (for example Windows) does not matter there.
    if (kIsWeb) {
      return true;
    }
    return defaultTargetPlatform != TargetPlatform.windows &&
        defaultTargetPlatform != TargetPlatform.linux;
  }

  @override
  void initState() {
    super.initState();
    if (_canUseCamera) {
      _controller = MobileScannerController(
        detectionSpeed: DetectionSpeed.noDuplicates,
        formats: const [
          BarcodeFormat.ean13,
          BarcodeFormat.ean8,
          BarcodeFormat.upcA,
          BarcodeFormat.upcE,
          BarcodeFormat.code128,
          BarcodeFormat.code39,
          BarcodeFormat.code93,
          BarcodeFormat.codabar,
          BarcodeFormat.itf14,
          BarcodeFormat.dataMatrix,
          BarcodeFormat.qrCode,
        ],
      );
    }
  }

  @override
  void dispose() {
    _manual.dispose();
    final controller = _controller;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_handled || capture.barcodes.isEmpty) {
      return;
    }
    final barcode = capture.barcodes.first;
    final raw = barcode.rawValue ?? barcode.displayValue;
    final code = extractProductBarcode(raw);
    if (code == null) {
      setState(() => _message = 'Code non reconnu pour un produit.');
      return;
    }
    _handled = true;
    HapticFeedback.mediumImpact();
    Navigator.of(context).pop(code);
  }

  void _submitManual() {
    final code = extractProductBarcode(_manual.text);
    if (code == null) {
      setState(() => _message = 'Code non reconnu pour un produit.');
      return;
    }
    _handled = true;
    HapticFeedback.lightImpact();
    Navigator.of(context).pop(code);
  }

  Future<void> _toggleTorch() async {
    final controller = _controller;
    if (controller == null) {
      return;
    }
    try {
      await controller.toggleTorch();
      if (mounted) {
        setState(() => _torchOn = !_torchOn);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'La lampe n’est pas disponible.');
      }
    }
  }

  Future<void> _switchCamera() async {
    final controller = _controller;
    if (controller == null) {
      return;
    }
    try {
      await controller.switchCamera();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Impossible de changer de caméra.');
      }
    }
  }

  String _errorMessage(MobileScannerException error) {
    return switch (error.errorCode) {
      MobileScannerErrorCode.permissionDenied => 'Accès à la caméra refusé. Autorisez la caméra ou saisissez le code manuellement.',
      MobileScannerErrorCode.unsupported =>
        'Aucune caméra disponible. Saisissez le code manuellement.',
      _ => 'La caméra n’a pas pu démarrer. Saisissez le code manuellement.',
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = _controller;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(
                horizontal: DesignTokens.screenPadding,
              ),
              decoration: const BoxDecoration(
                color: DesignTokens.bgSurface,
                border: Border(
                  bottom: BorderSide(color: DesignTokens.borderSubtle),
                ),
              ),
              child: Row(
                children: [
                  IconButton(
                    tooltip: 'Fermer le scanner',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, size: 20),
                  ),
                  const SizedBox(width: 4),
                  Text('Scanner', style: theme.textTheme.titleLarge),
                  const Spacer(),
                  if (controller != null && !kIsWeb)
                    IconButton(
                      tooltip: _torchOn
                          ? 'Éteindre la lampe'
                          : 'Allumer la lampe',
                      onPressed: _toggleTorch,
                      icon: Icon(
                        _torchOn
                            ? Icons.flash_on_outlined
                            : Icons.flash_off_outlined,
                        size: 20,
                      ),
                    ),
                  if (controller != null)
                    IconButton(
                      tooltip: 'Changer de caméra',
                      onPressed: _switchCamera,
                      icon: const Icon(Icons.cameraswitch_outlined, size: 20),
                    ),
                ],
              ),
            ),
            Expanded(
              child: controller == null
                  ? const Center(
                      child: Padding(
                        padding: EdgeInsets.all(DesignTokens.screenPadding),
                        child: EmptyState(
                          icon: Icons.videocam_off_outlined,
                          title: 'Caméra non disponible',
                          message: 'Utilisez la saisie manuelle ci-dessous ou un lecteur de code-barres externe.',
                        ),
                      ),
                    )
                  : MobileScanner(
                      controller: controller,
                      onDetect: _onDetect,
                      placeholderBuilder: (context) => const ColoredBox(
                        color: DesignTokens.bgCanvas,
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              ),
                              SizedBox(height: 10),
                              Text('Démarrage de la caméra…'),
                            ],
                          ),
                        ),
                      ),
                      overlayBuilder: (context, constraints) {
                        final width = (constraints.maxWidth * 0.78).clamp(
                          200.0,
                          320.0,
                        );
                        return IgnorePointer(
                          child: Center(
                            child: Container(
                              width: width,
                              height: 190,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(
                                  DesignTokens.radiusLg,
                                ),
                                border: Border.all(
                                  color: DesignTokens.accentPrimary,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                      errorBuilder: (context, error) => ColoredBox(
                        color: DesignTokens.bgCanvas,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(
                              DesignTokens.screenPadding,
                            ),
                            child: EmptyState(
                              icon: Icons.videocam_off_outlined,
                              title: 'Caméra indisponible',
                              message: _errorMessage(error),
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
            Container(
              padding: const EdgeInsets.all(DesignTokens.cardPadding),
              decoration: const BoxDecoration(
                color: DesignTokens.bgSurface,
                border: Border(
                  top: BorderSide(color: DesignTokens.borderSubtle),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Présentez le code-barres ou le QR du produit dans le cadre.',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (_message != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _message!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: DesignTokens.statusDanger,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: DesignTokens.touchTarget,
                          child: TextField(
                            controller: _manual,
                            autofocus: controller == null,
                            textInputAction: TextInputAction.go,
                            onSubmitted: (_) => _submitManual(),
                            decoration: const InputDecoration(
                              labelText: 'Code-barres',
                              hintText: 'Saisir manuellement',
                              prefixIcon: Icon(
                                Icons.keyboard_alt_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        height: DesignTokens.touchTarget,
                        child: FilledButton(
                          onPressed: _submitManual,
                          child: const Text('Ajouter'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
