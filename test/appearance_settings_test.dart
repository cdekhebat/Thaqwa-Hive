import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/driver/driver_operations_screen.dart';
import 'package:thaqwa_hive/screens/orders/operations_dashboard.dart';
import 'package:thaqwa_hive/screens/supervisor/supervisor_dashboard.dart';
import 'package:thaqwa_hive/services/auth_service.dart';
import 'package:thaqwa_hive/services/daily_transaction_service.dart';
import 'package:thaqwa_hive/services/item_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';

class _Auth extends Fake implements AuthService {
  int logouts = 0;
  @override
  Future<void> logout() async {
    logouts++;
  }
}

void main() {
  const sv = AppUser(
    uid: 'sv',
    email: 'sv@example.test',
    name: 'SV',
    role: 'SV',
    branchId: 'b1',
    driverCode: '',
  );
  const pm = AppUser(
    uid: 'pm',
    email: 'pm@example.test',
    name: 'PM',
    role: 'PM',
    branchId: '',
    driverCode: '',
  );
  const driver = AppUser(
    uid: 'driver',
    email: 'driver@example.test',
    name: 'Driver',
    role: 'Driver',
    branchId: '',
    driverCode: 'D',
  );
  Widget app(Widget page) => ValueListenableBuilder<bool>(
    valueListenable: darkMode,
    builder: (_, dark, _) => MaterialApp(
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: page,
    ),
  );
  setUp(() => setDarkMode(false));
  tearDown(() => setDarkMode(false));
  testWidgets('SV settings switch theme and expose logout', (tester) async {
    final db = FakeFirebaseFirestore();
    final auth = _Auth();
    await tester.pumpWidget(
      app(
        SupervisorDashboard(
          user: sv,
          auth: auth,
          itemService: ItemService(db),
          orderService: OrderService(db),
          dailyTransactionService: DailyTransactionService(db),
          database: db,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Log out'), findsOneWidget);
    await tester.tap(find.byType(CheckedPopupMenuItem<String>));
    await tester.pumpAndSettle();
    expect(darkMode.value, isTrue);
    expect(find.text('Create Branch Order'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Create Branch Order'))).brightness,
      Brightness.dark,
    );
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(auth.logouts, 1);
  });
  testWidgets('Driver settings switch theme and expose logout', (tester) async {
    final db = FakeFirebaseFirestore();
    var loggedOut = false;
    await tester.pumpWidget(
      app(
        DriverOperationsScreen(
          user: driver,
          database: db,
          onLogout: () async {
            loggedOut = true;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(CheckedPopupMenuItem<String>));
    await tester.pumpAndSettle();
    expect(darkMode.value, isTrue);
    expect(find.text('Driver Operations'), findsOneWidget);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    expect(loggedOut, isTrue);
  });
  testWidgets('PM drawer contains appearance setting', (tester) async {
    final db = FakeFirebaseFirestore();
    await tester.pumpWidget(
      app(OperationsDashboard(user: pm, auth: _Auth(), database: db)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Settings'));
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Dark mode'));
    await tester.tap(find.text('Dark mode'));
    await tester.pumpAndSettle();
    expect(darkMode.value, isTrue);
    expect(
      Theme.of(tester.element(find.text('Settings'))).brightness,
      Brightness.dark,
    );
  });
}
