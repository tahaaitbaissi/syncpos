import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:syncpos_app/app/app.dart';
import 'package:syncpos_app/core/storage/session_store.dart';
import 'package:syncpos_app/features/auth/application/session_controller.dart';
import 'package:syncpos_app/features/auth/domain/session_user.dart';

import 'support/fakes.dart';

void main() {
  const cashier = SessionUser(
    id: 2,
    username: 'cashier',
    fullName: 'Karim Bennani',
    role: 'ROLE_CASHIER',
    active: true,
  );
  const manager = SessionUser(
    id: 1,
    username: 'manager',
    fullName: 'Nadia El Fassi',
    role: 'ROLE_MANAGER',
    active: true,
  );

  testWidgets('renders the SyncPOS login shell', (tester) async {
    final session = SessionController(
      store: FakeSessionStore(),
      authApi: FakeAuthApi(loginUser: cashier),
    );

    await tester.pumpWidget(SyncPosApp(sessionController: session));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('SyncPOS sell sync grow'), findsOneWidget);
    expect(find.text('Point de vente hors-ligne'), findsOneWidget);
    expect(find.text('Se connecter'), findsOneWidget);
  });

  testWidgets('cashier login opens the cashier home', (tester) async {
    final session = SessionController(
      store: FakeSessionStore(),
      authApi: FakeAuthApi(loginUser: cashier),
    );

    await tester.pumpWidget(SyncPosApp(sessionController: session));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'cashier');
    await tester.enterText(find.byType(TextFormField).at(1), 'Password123!');
    await tester.tap(find.text('Se connecter'));
    await tester.pumpAndSettle();

    expect(find.text('Tableau de bord'), findsWidgets);
    expect(find.text('Bonjour, Karim'), findsOneWidget);
  });

  testWidgets('manager session opens the manager home', (tester) async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: manager.toJson(),
        lastAuthenticatedAt: DateTime.now(),
      ),
    );
    final session = SessionController(
      store: store,
      authApi: FakeAuthApi(meUser: manager),
    );

    await tester.pumpWidget(SyncPosApp(sessionController: session));
    await tester.pumpAndSettle();

    expect(find.text('Bonjour, Nadia'), findsOneWidget);
    expect(find.text('Rapports'), findsWidgets);
  });

  testWidgets('expired offline window shows the reconnect screen', (tester) async {
    final store = FakeSessionStore(
      StoredSession(
        accessToken: 'token',
        user: manager.toJson(),
        lastAuthenticatedAt: DateTime.now().subtract(const Duration(hours: 13)),
      ),
    );
    final session = SessionController(
      store: store,
      authApi: FakeAuthApi(meError: Exception('offline')),
    );

    await tester.pumpWidget(SyncPosApp(sessionController: session));
    await tester.pumpAndSettle();

    expect(find.text('Session expirée'), findsOneWidget);
    expect(find.text('Se reconnecter'), findsOneWidget);
  });
}
