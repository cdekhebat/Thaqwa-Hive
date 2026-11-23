import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/owner/admin_management_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/daily_transaction_screen.dart';
import 'package:thaqwa_hive/services/daily_transaction_service.dart';

const owner = AppUser(
  uid: 'owner',
  email: 'owner@example.test',
  role: 'Owner',
  name: 'Owner',
  branchId: '',
  driverCode: '',
);

const supervisor = AppUser(
  uid: 'sv',
  email: 'sv@example.test',
  role: 'SV',
  name: 'Supervisor',
  branchId: 'branch_01',
  driverCode: '',
);

void main() {
  testWidgets('daily report exposes three shifts and a total tab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: DailyTransactionScreen(
          user: supervisor,
          service: DailyTransactionService(db),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('Afternoon'), findsOneWidget);
    expect(find.text('Night'), findsOneWidget);
    expect(find.text('Total'), findsOneWidget);
    expect(find.byKey(const Key('daily-date-field')), findsOneWidget);
    expect(find.byKey(const Key('daily-summary-card')), findsOneWidget);
    expect(find.text('Submit Daily Report'), findsOneWidget);
    await tester.drag(find.byType(TabBar), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Total'));
    await tester.pumpAndSettle();
    expect(find.text('Closing cash denomination'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('administration opens on staff with visible approval actions', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    await db.collection('users').doc('pending').set({
      'name': 'Pending Staff',
      'email': 'pending@example.test',
      'role': 'SV',
      'branch_id': '',
      'driver_code': '',
      'active': false,
    });
    await db.collection('users').doc('active').set({
      'name': 'Active Staff',
      'email': 'active@example.test',
      'role': 'PM',
      'branch_id': '',
      'driver_code': '',
      'active': true,
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: AdminManagementScreen(user: owner, database: db),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Staff'), findsOneWidget);
    expect(find.text('Approve'), findsOneWidget);
    expect(find.text('Edit role'), findsOneWidget);
    expect(find.text('Pending Staff'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
