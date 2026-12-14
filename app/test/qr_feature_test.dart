import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:syncpos_app/components/ui/qr_code.dart';
import 'package:syncpos_app/core/theme/app_theme.dart';
import 'package:syncpos_app/features/sale/presentation/barcode_scanner_page.dart';

void main() {
  testWidgets('SyncPosQrCode renders a QR image', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const Scaffold(
          body: Center(
            child: SyncPosQrCode(
              data: 'syncpos://product/6111000000017',
              semanticsLabel: 'QR code du produit',
              size: 120,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byWidgetPredicate(
        (widget) => widget is CustomPaint && widget.painter is QrPainter,
      ),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('QR code du produit'), findsOneWidget);
  });

  testWidgets('manual entry returns a normalized product barcode', (
    tester,
  ) async {
    String? captured;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () async {
                  captured = await Navigator.of(context).push<String>(
                    MaterialPageRoute<String>(
                      builder: (context) =>
                          const BarcodeScannerPage(useCamera: false),
                    ),
                  );
                },
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Ouvrir'));
    await tester.pumpAndSettle();

    expect(find.text('Caméra non disponible'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField),
      'syncpos://product/6111000000017',
    );
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();

    expect(captured, '6111000000017');
  });

  testWidgets('manual entry rejects an unrelated code', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: const BarcodeScannerPage(useCamera: false),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField),
      'https://example.test/product/1',
    );
    await tester.tap(find.text('Ajouter'));
    await tester.pumpAndSettle();

    expect(find.text('Code non reconnu pour un produit.'), findsOneWidget);
  });
}
