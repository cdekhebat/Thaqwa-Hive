import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/order_quantities.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/models/driver_manifest.dart';
import 'package:thaqwa_hive/models/item.dart';
import 'package:thaqwa_hive/services/app_notification_service.dart';
import 'package:thaqwa_hive/services/workflow_service.dart';
import 'package:thaqwa_hive/services/driver_workflow_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';
import 'package:thaqwa_hive/screens/orders/monthly_review_screen.dart';
import 'package:thaqwa_hive/screens/orders/order_workspace_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/order_history_screen.dart';

const sv = AppUser(
  uid: 'sv',
  email: 'sv@example.test',
  role: 'SV',
  name: 'Supervisor',
  branchId: 'b1',
  driverCode: '',
);
const pm = AppUser(
  uid: 'pm',
  email: 'pm@example.test',
  role: 'PM',
  name: 'Manager',
  branchId: '',
  driverCode: '',
);
const other = AppUser(
  uid: 'other',
  email: 'other@example.test',
  role: 'SV',
  name: 'Other',
  branchId: 'b2',
  driverCode: '',
);

void main() {
  test(
    'SV can add a catalog item to a pending order with an audit reason',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'status': 'pending',
        'destination': 'Pasar',
        'revision': 0,
      });
      await db.collection('items').doc('sawi').set({
        'name': 'Sawi',
        'category': 'Vegetables',
        'unit_type': 'kg',
        'supplier': 'Pasar',
        'pasar_supplier': 'CTG',
        'active': true,
      });
      const item = Item(
        id: 'sawi',
        name: 'Sawi',
        category: 'Vegetables',
        unit: 'kg',
        supplier: 'Pasar',
      );
      await WorkflowService(
        db,
      ).addItem(sv, 'o', 0, item, changeReason: 'Forgot this item');
      final order = (await db.collection('branch_orders').doc('o').get())
          .data()!;
      final lines = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: 'o')
          .get();
      final events = await db
          .collection('branch_orders')
          .doc('o')
          .collection('events')
          .get();
      expect(order['quantity_adjusted'], isTrue);
      expect(lines.docs.single.data()['item_name'], 'Sawi');
      expect(events.docs.single.data()['change_reason'], 'Forgot this item');
    },
  );
  test(
    'SV can confirm collected stock and later report a shortage without overwriting delivery',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'status': 'collected',
        'revision': 0,
        'supervisor_id': 'sv',
        'driver_id': 'driver',
      });
      await db.collection('order_items').doc('i').set({
        'branch_order_id': 'o',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'supplier': 'Pasar',
        'unit_type': 'kg',
        'approved_qty': 10,
        'collected_qty': 10,
        'collected_unit': 'kg',
        'delivered_qty': 0,
      });
      final service = WorkflowService(db);
      await service.correctReceived(
        user: sv,
        orderId: 'o',
        revision: 0,
        quantities: {'i': 10},
        reason: '',
      );
      expect(
        (await db.collection('branch_orders').doc('o').get())
            .data()!['sv_receipt_confirmed'],
        isTrue,
      );
      expect((await db.collection('manager_alerts').get()).docs, isEmpty);
      await expectLater(
        service.correctReceived(
          user: sv,
          orderId: 'o',
          revision: 1,
          quantities: {'i': 8},
          reason: '',
        ),
        throwsStateError,
      );
      await service.correctReceived(
        user: sv,
        orderId: 'o',
        revision: 1,
        quantities: {'i': 8},
        reason: 'Two missing',
      );
      expect((await db.collection('manager_alerts').get()).docs, hasLength(1));
      const driver = AppUser(
        uid: 'driver',
        email: 'driver@example.test',
        role: 'Driver',
        name: 'Driver',
        branchId: '',
        driverCode: '',
      );
      const assignment = DriverAssignment(
        id: 'o',
        branchId: 'b1',
        branchName: 'Branch 1',
        date: '2026-11-30',
        status: 'collected',
        revision: 2,
      );
      await DriverWorkflowService(db).confirmDelivery(
        user: driver,
        order: assignment,
        quantities: {'i': 10},
        units: {'i': 'kg'},
      );
      final item = (await db.collection('order_items').doc('i').get()).data()!;
      expect(item['delivered_qty'], 10);
      expect(finalReceivedQuantity(item), 8);
      expect(
        (await db.collection('branch_orders').doc('o').get()).data()!['status'],
        'completed',
      );
      await expectLater(
        service.correctReceived(
          user: sv,
          orderId: 'o',
          revision: 3,
          quantities: {'i': 7},
          reason: 'Too late',
        ),
        throwsStateError,
      );
    },
  );

  testWidgets('SV can confirm the collected order when quantities are enough', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();
    await db.collection('branch_orders').doc('o').set({
      'branch_id': 'b1',
      'date': '2026-11-30',
      'status': 'collected',
      'revision': 0,
      'supervisor_id': 'sv',
    });
    await db.collection('order_items').doc('i').set({
      'branch_order_id': 'o',
      'branch_id': 'b1',
      'item_name': 'Sawi',
      'supplier': 'Pasar',
      'unit_type': 'kg',
      'requested_qty': 10,
      'approved_qty': 10,
      'collected_qty': 10,
      'collected_unit': 'kg',
      'delivered_qty': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OrderWorkspaceScreen(user: sv, orderId: 'o', database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quantity-editor-i')), findsNothing);
    expect(find.text('10.0 kg'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm received'));
    await tester.tap(find.text('Confirm received'));
    await tester.pumpAndSettle();
    expect(find.text('Reason for changes'), findsNothing);
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(find.text('Receipt confirmed by supervisor.'), findsOneWidget);
    expect(
      (await db.collection('branch_orders').doc('o').get()).data()!['status'],
      'collected',
    );
  });
  test(
    'driver purchase partial failure reports saved orders with audit',
    () async {
      final db = FakeFirebaseFirestore();
      const driver = AppUser(
        uid: 'driver',
        email: 'driver@example.test',
        role: 'Driver',
        name: 'Driver',
        branchId: '',
        driverCode: '',
      );
      final assignments = <DriverAssignment>[];
      for (var i = 1; i <= 2; i++) {
        await db.collection('branch_orders').doc('o$i').set({
          'branch_id': 'b$i',
          'driver_id': 'driver',
          'status': 'assigned',
          'revision': i == 1 ? 0 : 1,
        });
        await db.collection('order_items').doc('i$i').set({
          'branch_order_id': 'o$i',
          'branch_id': 'b$i',
          'item_name': 'Sawi',
          'supplier': 'Pasar',
          'unit_type': 'kg',
          'approved_qty': 1,
          'purchase_confirmed': false,
        });
        assignments.add(
          DriverAssignment(
            id: 'o$i',
            branchId: 'b$i',
            branchName: 'Branch $i',
            date: '2026-11-30',
            status: 'assigned',
            revision: 0,
          ),
        );
      }
      await expectLater(
        DriverWorkflowService(db).confirmPurchases(
          user: driver,
          orders: assignments,
          allocations: {'i1': 1, 'i2': 1},
          units: {'i1': 'kg', 'i2': 'kg'},
        ),
        throwsA(
          isA<StateError>().having(
            (e) => e.message,
            'message',
            contains('1 orders confirmed'),
          ),
        ),
      );
      expect(
        (await db.collection('branch_orders').doc('o1').get())
            .data()!['status'],
        'collected',
      );
      expect(
        (await db
                .collection('branch_orders')
                .doc('o1')
                .collection('events')
                .get())
            .docs
            .single
            .data()['action'],
        'confirm purchases',
      );
      expect(
        (await db.collection('branch_orders').doc('o2').get())
            .data()!['status'],
        'assigned',
      );
    },
  );
  testWidgets(
    'supervisor corrects collected items and completed orders are read-only',
    (tester) async {
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = FakeFirebaseFirestore();
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'date': '2026-11-30',
        'status': 'collected',
        'revision': 0,
        'supervisor_id': 'sv',
      });
      await db.collection('order_items').doc('i').set({
        'branch_order_id': 'o',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'supplier': 'Pasar',
        'unit_type': 'kg',
        'requested_qty': 10,
        'approved_qty': 10,
        'collected_qty': 10,
        'collected_unit': 'kg',
        'delivered_qty': 0,
        'delivered_unit': 'kg',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: OrderWorkspaceScreen(user: sv, orderId: 'o', database: db),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Collected: 10 kg'), findsOneWidget);
      expect(find.byKey(const Key('quantity-editor-i')), findsNothing);
      await tester.tap(find.byTooltip('Edit order'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('quantity-editor-i')), '8');
      await tester.ensureVisible(find.text('Confirm received'));
      await tester.tap(find.text('Confirm received'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextFormField),
        'Two kilograms missing',
      );
      await tester.tap(find.text('Save reason'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Collected: 10 kg'), findsOneWidget);
      expect(find.textContaining('Final received: 8.0 kg'), findsOneWidget);
      await db.collection('branch_orders').doc('o').update({
        'status': 'completed',
        'revision': 2,
      });
      await db.collection('order_items').doc('i').update({'delivered_qty': 10});
      await tester.tap(find.byTooltip('Refresh'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quantity-editor-i')), findsNothing);
      expect(find.byTooltip('Edit order'), findsNothing);
      expect(find.text('Confirm received'), findsNothing);
      expect(find.textContaining('Driver delivered: 10 kg'), findsOneWidget);
      expect(find.textContaining('Final received: 8.0 kg'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          home: OrderHistoryScreen(user: sv, orderService: OrderService(db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('History options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All records, including undated'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Quantity adjusted'), findsWidgets);
      await tester.ensureVisible(find.text('Adjusted'));
      await tester.tap(find.text('Adjusted'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-o')), findsOneWidget);
    },
  );
  test(
    'received correction keeps driver value, audit, alert, and later PM edits',
    () async {
      final db = FakeFirebaseFirestore();
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'status': 'collected',
        'revision': 0,
        'pm_edit_count': 0,
      });
      await db.collection('order_items').doc('i').set({
        'branch_order_id': 'o',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'unit_type': 'kg',
        'approved_qty': 10,
        'collected_qty': 10,
        'collected_unit': 'kg',
        'delivered_qty': 10,
        'delivered_unit': 'kg',
        'rejection_reason': '',
      });
      final service = WorkflowService(db);
      Future<void> correct(AppUser user, String reason) =>
          service.correctReceived(
            user: user,
            orderId: 'o',
            revision: 0,
            quantities: {'i': 8},
            reason: reason,
          );
      await expectLater(correct(other, 'Wrong branch'), throwsStateError);
      await expectLater(correct(sv, ''), throwsStateError);
      await correct(sv, 'Two kilograms missing');
      final first = (await db.collection('order_items').doc('i').get()).data()!;
      expect(first['delivered_qty'], 10);
      expect(finalReceivedQuantity(first), 8);
      expect(finalReceivedUnit(first), 'kg');
      final events = await db
          .collection('branch_orders')
          .doc('o')
          .collection('events')
          .get();
      expect(
        events.docs.single.data()['change_reason'],
        'Two kilograms missing',
      );
      expect(events.docs.single.data()['at'], isNotNull);
      final notifications = AppNotificationService(db);
      final alert =
          (await notifications.watch(pm).firstWhere((n) => n.isNotEmpty))
              .single;
      expect(alert.body, contains('Two kilograms missing'));
      await notifications.markRead(pm, alert.id);
      final saved = (await db.collection('manager_alerts').get()).docs.single
          .data();
      expect((saved['read_by'] as Map)['pm'], isNotNull);
      const secondManager = AppUser(
        uid: 'pm2',
        email: 'pm2@example.test',
        role: 'PM',
        name: 'Another manager',
        branchId: '',
        driverCode: '',
      );
      final secondAlert =
          (await notifications
                  .watch(secondManager)
                  .firstWhere((items) => items.isNotEmpty))
              .single;
      expect(secondAlert.isRead, isFalse);
      await db.collection('branch_orders').doc('o').update({
        'status': 'completed',
      });
      await service.save(
        user: pm,
        orderId: 'o',
        revision: 1,
        action: 'manager_edit',
        quantities: {'i': 10},
        units: {'i': 'kg'},
        changeReason: 'PM correction',
      );
      final last = (await db.collection('order_items').doc('i').get()).data()!;
      expect(last['delivered_qty'], 10);
      expect(finalReceivedQuantity(last), 10);
      expect(
        (await db.collection('branch_orders').doc('o').get()).data()!['status'],
        'completed',
      );
    },
  );

  testWidgets('monthly report sums supervisor corrected quantity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();
    final now = DateTime.now();
    final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-05';
    await db.collection('branches').doc('b1').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('o').set({
      'branch_id': 'b1',
      'date': date,
      'status': 'completed',
    });
    await db.collection('order_items').doc('i').set({
      'branch_order_id': 'o',
      'supplier': 'Pasar',
      'item_name': 'Sawi',
      'unit_type': 'kg',
      'delivered_qty': 10,
      'delivered_unit': 'kg',
      'sv_received_qty': 8,
      'sv_received_unit': 'kg',
      'final_source': 'sv',
    });
    await tester.pumpWidget(
      MaterialApp(home: MonthlyReviewScreen(database: db)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('10 kg'), findsOneWidget);
    expect(find.text('8 kg'), findsOneWidget);
    expect(find.text('-2 kg'), findsOneWidget);
  });
}
