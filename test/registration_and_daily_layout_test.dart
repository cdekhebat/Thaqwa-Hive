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
    await tester.drag(find.byType(TabBar), const Offset(-300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Total'));
    await tester.pumpAndSettle();
    expect(
      find.text('Confirm all three shifts to review the daily total.'),
      findsOneWidget,
    );
    await tester.drag(find.byType(TabBar), const Offset(300, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Morning'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Confirm Morning Shift'),
      400,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('Morning')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Confirm Morning Shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm').last);
    await tester.pumpAndSettle();
    expect(
      (await db.collection('daily_transaction_drafts').get()).docs.single
          .data()['stage'],
      1,
    );
    await tester.scrollUntilVisible(
      find.text('Confirm Afternoon Shift'),
      400,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('Afternoon')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Confirm Afternoon Shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm').last);
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Confirm Night Shift'),
      400,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('Night')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(find.text('Confirm Night Shift'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm').last);
    await tester.pumpAndSettle();
    expect(find.text('Closing cash denomination'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Submit Daily Report'),
      400,
      scrollable: find
          .descendant(
            of: find.byKey(const PageStorageKey('Total')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Submit Daily Report'), findsOneWidget);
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
      'phone': '0123456789',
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
    expect(find.text('active@example.test'), findsOneWidget);
    await tester.tap(find.text('Active Staff'));
    await tester.pumpAndSettle();
    expect(find.text('Staff details'), findsOneWidget);
    expect(find.text('0123456789'), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Staff options').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove staff access'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Firebase sign-in account'), findsOneWidget);
    await tester.tap(find.text('Remove access'));
    await tester.pumpAndSettle();
    final removed = (await db.collection('users').doc('active').get()).data()!;
    expect(removed['active'], false);
    expect(removed['deleted'], true);
    expect(find.text('Active Staff'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
