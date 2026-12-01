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
