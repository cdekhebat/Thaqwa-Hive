import 'package:lucide_icons/lucide_icons.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/supervisor/supervisor_order_screen.dart';
import 'package:thaqwa_hive/services/item_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';
import 'package:thaqwa_hive/models/item.dart';

class RetryCatalog extends ItemService {
  RetryCatalog(super.db);
  int attempts = 0;
  @override
  Stream<List<Item>> activeItemsForBranch(String branchId) {
    if (++attempts == 1) {
      return Stream.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
    }
    return Stream.value([
      const Item(
        id: 'x',
        name: 'Carrot',
        category: 'Vegetables',
        unit: 'kg',
        supplier: 'Pasar',
      ),
    ]);
  }
}

void main() {
  testWidgets('quantities can be typed in inventory and cart', (tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('branches').doc('b1').set({
      'name': 'Test',
      'active': true,
    });
    await db.collection('items').doc('carrot').set({
      'name': 'Carrot',
      'category': 'Vegetables',
      'unit_type': 'kg',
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
        home: SupervisorOrderScreen(
          user: user,
          itemService: ItemService(db),
          orderService: OrderService(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final quantity = find.byKey(const Key('order-quantity-Carrot'));
    await tester.enterText(quantity, '2.5');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cart 1').first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quantity).controller!.text, '2.5');
    await tester.enterText(quantity, '4.25');
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(LucideIcons.minusCircle).first);
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(quantity).controller!.text, '3.25');
    await tester.enterText(quantity, '0');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('No items added yet.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inventory and cart use dark surfaces', (tester) async {
    final db = FakeFirebaseFirestore();
    await db.collection('branches').doc('b1').set({
      'name': 'Test',
      'active': true,
    });
    await db.collection('items').doc('carrot').set({
      'name': 'Carrot',
      'category': 'Vegetables',
      'unit_type': 'kg',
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
        theme: AppTheme.dark(),
        home: SupervisorOrderScreen(
          user: user,
          itemService: ItemService(db),
          orderService: OrderService(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final container = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Carrot'),
            matching: find.byWidgetPredicate(
              (w) => w is Container && w.decoration is BoxDecoration,
            ),
          )
          .first,
    );
    expect(
      (container.decoration! as BoxDecoration).color,
      AppTheme.dark().colorScheme.surface,
    );
    await tester.tap(find.byIcon(LucideIcons.plusCircle).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cart 1').first);
    await tester.pumpAndSettle();
    expect(find.text('Carrot'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('inventory explains access errors and retries', (tester) async {
    final db = FakeFirebaseFirestore();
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
        home: SupervisorOrderScreen(
          user: user,
          itemService: RetryCatalog(db),
          orderService: OrderService(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('permission-denied'), findsOneWidget);
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('Carrot'), findsOneWidget);
  });
  for (final width in [320.0, 390.0, 600.0]) {
    testWidgets('live inventory and cart at width $width', (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = FakeFirebaseFirestore();
      await db.collection('branches').doc('b1').set({
        'name': 'Test',
        'active': true,
        'admin_store_section': 'Thaqwa Store',
      });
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
      await tester.tap(find.byIcon(LucideIcons.plusCircle).first);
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
