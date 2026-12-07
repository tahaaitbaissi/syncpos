import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/app/app.dart';

void main() {
  testWidgets('renders the SyncPOS shell', (tester) async {
    await tester.pumpWidget(const SyncPosApp());

    expect(find.text('SyncPOS'), findsOneWidget);
    expect(find.text('Point de vente hors-ligne'), findsOneWidget);
  });
}
