import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/owner/owner_dashboard.dart';
import 'package:thaqwa_hive/services/auth_service.dart';
import 'package:thaqwa_hive/services/item_service.dart';

class _Auth extends Fake implements AuthService {}

void main() {
  for (final dark in [false, true]) {
    testWidgets(
      'activity switch shows branch cash in hand without demo totals in ${dark ? 'dark' : 'light'} mode',
      (tester) async {
        tester.view.physicalSize = const Size(320, 850);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final db = FakeFirebaseFirestore();
        final now = DateTime.now();
        final day =
            '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        await db.collection('branches').doc('one').set({'name': 'Balakong'});
        await db.collection('branch_orders').doc('a').set({
          'date': day,
          'branch_id': 'one',
          'status': 'pending',
        });
        await db.collection('branch_orders').doc('b').set({
          'date': day,
          'branch_id': 'one',
          'status': 'assigned',
        });
        await db.collection('daily_transactions').doc('one').set({
          'date': day,
          'branch_id': 'one',
          'total_sales': 100.5,
          'cash_in_hand': 80,
          'shifts': {
            'Morning': {'cash_in_hand': 900},
            'Night': {'cash_in_hand': 30},
          },
        });
        await db.collection('daily_transactions').doc('two').set({
          'date': day,
          'branch_id': 'two',
          'total_sales': 50.5,
          'cash_in_hand': 20,
          'shifts': {
            'Afternoon': {'cash_in_hand': 800},
            'Night': {'cash_in_hand': 20},
          },
        });
        await db.collection('daily_transactions').doc('demo').set({
          'date': day,
          'demo': true,
          'total_sales': 1000,
          'cash_in_hand': 1000,
          'shifts': {
            'Night': {'cash_in_hand': 1000},
          },
        });
        await db.collection('daily_transactions').doc('legacy').set({
          'date': day,
          'branch_id': 'three',
          'cash_in_hand': 200,
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: OwnerDashboard(
              user: const AppUser(
                uid: 'owner',
                email: 'owner@example.test',
                name: 'Owner',
                role: 'Owner',
                branchId: '',
                driverCode: '',
              ),
              auth: _Auth(),
              itemService: ItemService(db),
              database: db,
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (dark) {
          await tester.tap(find.byTooltip('Dark mode'));
          await tester.pumpAndSettle();
        }
        expect(find.byTooltip('2 orders'), findsOneWidget);
        expect(
          tester
              .widget<Switch>(find.byKey(const Key('activity-type-switch')))
              .value,
          isFalse,
        );
        await tester.tap(find.byKey(const Key('activity-type-switch')));
        await tester.pumpAndSettle();
        expect(find.text('Daily transactions'), findsOneWidget);
        expect(
          tester
              .widget<Switch>(find.byKey(const Key('activity-type-switch')))
              .value,
          isTrue,
        );
        expect(find.textContaining('Night cash in hand (RM)'), findsOneWidget);
        expect(find.byTooltip('RM 50.00 Night cash in hand'), findsOneWidget);
        expect(find.byTooltip('RM 100.00 Night cash in hand'), findsNothing);
        expect(
          find.text('1 report is missing Night shift cash.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Weekly'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Yearly').last);
        await tester.pumpAndSettle();
        expect(find.byTooltip('RM 50.00 Night cash in hand'), findsOneWidget);
        await tester.tap(find.byKey(const Key('activity-type-switch')));
        await tester.pumpAndSettle();
        expect(find.byTooltip('2 orders'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }
  testWidgets(
    'owner dashboard shows live counts and changes activity period on mobile',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = FakeFirebaseFirestore();
      await db.collection('branches').doc('one').set({'name': 'Balakong'});
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await db.collection('branch_orders').doc('a').set({
        'date': date,
        'branch_id': 'one',
        'status': 'pending',
      });
      await db.collection('branch_orders').doc('b').set({
        'date': date,
        'branch_id': 'one',
        'status': 'assigned',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OwnerDashboard(
            user: const AppUser(
              uid: 'owner',
              email: 'owner@example.test',
              name: 'Owner',
              role: 'Owner',
              branchId: '',
              driverCode: '',
            ),
            auth: _Auth(),
            itemService: ItemService(db),
            database: db,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Pending orders'), findsOneWidget);
      expect(find.text('Active deliveries'), findsOneWidget);
      expect(find.text('Balakong'), findsWidgets);
      await tester.tap(find.text('Weekly'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Yearly').last);
      await tester.pumpAndSettle();
      expect(find.text('Yearly'), findsOneWidget);
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('Order history report'), findsOneWidget);
      expect(find.text('Administration'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
