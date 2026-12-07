import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/app/app.dart';

void main() {
  testWidgets('renders the SyncPOS login shell', (tester) async {
    await tester.pumpWidget(const SyncPosApp());

    expect(find.text('SyncPOS'), findsOneWidget);
    expect(find.text('Point de vente hors-ligne'), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
  });

  testWidgets('opens the cashier and manager preview routes', (tester) async {
    await tester.pumpWidget(const SyncPosApp());

    await tester.tap(find.text('Aperçu caissier'));
    await tester.pumpAndSettle();
    expect(find.text('Espace caissier'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aperçu manager'));
    await tester.pumpAndSettle();
    expect(find.text('Espace manager'), findsOneWidget);
  });
}
