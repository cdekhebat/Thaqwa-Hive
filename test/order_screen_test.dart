import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/supervisor/supervisor_order_screen.dart';
import 'package:thaqwa_hive/services/item_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';

void main() {
  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('live inventory and cart at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = FakeFirebaseFirestore();
      await db.collection('items').doc('carrot').set({
        'name': 'Carrot',
        'category': 'Vegetables',
        'unit_type': 'KG',
        'supplier': 'Pasar',
        'active': true,
      });
      const user = AppUser(
        uid: 'sv',
        email: 'sv@example.test',
        role: 'SV',
        name: 'Supervisor',
        branchId: 'b1',
        driverCode: '',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: SupervisorOrderScreen(
            user: user,
            itemService: ItemService(db),
            orderService: OrderService(db),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Carrot'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byIcon(Icons.add_circle).first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cart 1').first);
      await tester.pumpAndSettle();
      expect(find.text('Submit'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Balaji'));
      await tester.pumpAndSettle();
      expect(find.text('No Balaji items yet.'), findsOneWidget);
      await db.collection('items').doc('new').set({
        'name': 'New Balaji item',
        'category': 'Food',
        'unit_type': 'KG',
        'supplier': 'Balaji',
        'active': true,
      });
      await tester.pumpAndSettle();
      expect(find.text('New Balaji item'), findsOneWidget);
    });
  }
}
