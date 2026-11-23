import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:excel/excel.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/models/cart_line.dart';
import 'package:thaqwa_hive/models/driver_manifest.dart';
import 'package:thaqwa_hive/models/item.dart';
import 'package:thaqwa_hive/services/driver_workflow_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';
import 'package:thaqwa_hive/services/order_issue_service.dart';
import 'package:thaqwa_hive/services/item_service.dart';
import 'package:thaqwa_hive/services/workflow_service.dart';
import 'package:thaqwa_hive/services/daily_transaction_service.dart';
import 'package:thaqwa_hive/modules/excel_export/workbook_export.dart';
import 'package:thaqwa_hive/screens/orders/operations_dashboard.dart';
import 'package:thaqwa_hive/screens/orders/order_workspace_screen.dart';
import 'package:thaqwa_hive/screens/orders/monthly_review_screen.dart';
import 'package:thaqwa_hive/screens/driver/driver_operations_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/order_history_screen.dart';

const sv = AppUser(
  uid: 'sv',
  email: 'sv@example.test',
  role: 'SV',
  name: 'SV',
  branchId: 'b1',
  driverCode: '',
);
const pm = AppUser(
  uid: 'pm',
  email: 'pm@example.test',
  role: 'PM',
  name: 'PM',
  branchId: '',
  driverCode: '',
);
const driver = AppUser(
  uid: 'driver',
  email: 'driver@example.test',
  role: 'Driver',
  name: 'Driver',
  branchId: '',
  driverCode: 'A',
);

DriverManifestLine manifestLine({
  required String id,
  required String item,
  required String branch,
}) => DriverManifestLine(
  id: id,
  orderId: 'order-$branch',
  branchId: branch,
  branchName: branch,
  date: '2026-10-01',
  orderStatus: 'assigned',
  itemId: item.toLowerCase().replaceAll(' ', '-'),
  itemName: item,
  category: 'Dry Goods',
  unit: 'kg',
  supplier: 'Pasar',
  approvedQty: 1,
  purchasedQty: 0,
  purchasedUnit: 'kg',
  deliveredQty: 0,
  deliveredUnit: 'kg',
);

void main() {
  late FakeFirebaseFirestore db;
  late WorkflowService workflow;
  setUp(() async {
    db = FakeFirebaseFirestore();
    workflow = WorkflowService(db);
    await db.collection('users').doc('driver').set({
      'role': 'Driver',
      'active': true,
    });
    await db.collection('branch_orders').doc('o1').set({
      'branch_id': 'b1',
      'supervisor_id': 'sv',
      'status': 'pending',
      'revision': 0,
    });
    await db.collection('order_items').doc('i1').set({
      'branch_order_id': 'o1',
      'branch_id': 'b1',
      'item_name': 'Carrot',
      'supplier': 'Pasar',
      'requested_qty': 4,
      'approved_qty': 0,
      'collected_qty': 0,
      'delivered_qty': 0,
    });
  });
  test(
    'SV edits, PM verifies and assigns, and only the driver delivers',
    () async {
      await workflow.save(
        user: sv,
        orderId: 'o1',
        revision: 0,
        action: 'edit',
        quantities: {'i1': 5},
      );
      await workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 1,
        action: 'verify',
        quantities: {'i1': 4},
      );
      await expectLater(
        workflow.save(
          user: sv,
          orderId: 'o1',
          revision: 2,
          action: 'edit',
          quantities: {'i1': 6},
        ),
        throwsStateError,
      );
      await workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 2,
        action: 'assign',
        quantities: {},
        driverId: 'driver',
      );
      await workflow.save(
        user: driver,
        orderId: 'o1',
        revision: 3,
        action: 'collect',
        quantities: {'i1': 4},
        payment: 12.50,
      );
      await workflow.save(
        user: driver,
        orderId: 'o1',
        revision: 4,
        action: 'deliver',
        quantities: {'i1': 4},
      );
      expect(
        (await db.collection('branch_orders').doc('o1').get())
            .data()!['status'],
        'completed',
      );
      expect(
        (await db.collection('order_items').doc('i1').get())
            .data()!['delivered_qty'],
        4,
      );
      expect(
        (await db
                .collection('branch_orders')
                .doc('o1')
                .collection('events')
                .get())
            .docs
            .length,
        5,
      );
    },
  );
  test('SV cannot assign a verified order to a driver', () async {
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'verify',
      quantities: {'i1': 4},
    );
    await expectLater(
      workflow.save(
        user: sv,
        orderId: 'o1',
        revision: 1,
        action: 'assign',
        quantities: {},
        driverId: 'driver',
      ),
      throwsStateError,
    );
  });
  test(
    'Driver can record purchase and delivery above the approved value',
    () async {
      await workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 0,
        action: 'verify',
        quantities: {'i1': 4},
      );
      await workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 1,
        action: 'assign',
        quantities: {},
        driverId: 'driver',
      );
      await workflow.save(
        user: driver,
        orderId: 'o1',
        revision: 2,
        action: 'collect',
        quantities: {'i1': 6},
        payment: 12.50,
      );
      await workflow.save(
        user: driver,
        orderId: 'o1',
        revision: 3,
        action: 'deliver',
        quantities: {'i1': 7},
      );
      final item = await db.collection('order_items').doc('i1').get();
      expect(item.data()!['collected_qty'], 6);
      expect(item.data()!['delivered_qty'], 7);
    },
  );
  test('PM supplies a reason for every rejected item', () async {
    await db.collection('order_items').doc('i2').set({
      'branch_order_id': 'o1',
      'branch_id': 'b1',
      'item_name': 'Rice',
      'supplier': 'Admin Store',
      'requested_qty': 2,
      'approved_qty': 0,
      'collected_qty': 0,
      'delivered_qty': 0,
    });
    await expectLater(
      workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 0,
        action: 'verify',
        quantities: {'i1': 0, 'i2': 2},
      ),
      throwsStateError,
    );
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'verify',
      quantities: {'i1': 0, 'i2': 2},
      rejectionReasons: {'i1': 'Branch still has sufficient stock'},
    );
    final rejected = await db.collection('order_items').doc('i1').get();
    expect(
      rejected.data()!['rejection_reason'],
      'Branch still has sufficient stock',
    );
  });
  test('PM rejection requires and stores a whole-order reason', () async {
    await expectLater(
      workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 0,
        action: 'reject',
        quantities: {},
      ),
      throwsStateError,
    );
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'reject',
      quantities: {},
      note: 'Duplicate branch request',
    );
    final order = await db.collection('branch_orders').doc('o1').get();
    expect(order.data()!['status'], 'rejected');
    expect(order.data()!['rejection_reason'], 'Duplicate branch request');
  });
  test('Driver records the actual collection quantity', () async {
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'verify',
      quantities: {'i1': 4},
    );
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 1,
      action: 'assign',
      quantities: {},
      driverId: 'driver',
    );
    await workflow.save(
      user: driver,
      orderId: 'o1',
      revision: 2,
      action: 'collect',
      quantities: {'i1': 3},
      payment: 10,
    );
    final item = await db.collection('order_items').doc('i1').get();
    expect(item.data()!['collected_qty'], 3);
  });
  test('Driver reports a shortage without changing quantities', () async {
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'verify',
      quantities: {'i1': 4},
    );
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 1,
      action: 'assign',
      quantities: {},
      driverId: 'driver',
    );
    await OrderIssueService(db).report(
      user: driver,
      orderId: 'o1',
      itemId: 'i1',
      type: 'Shortage',
      details: 'Supplier is short by one unit',
      affectedQuantity: 1,
    );
    final item = await db.collection('order_items').doc('i1').get();
    expect(item.data()!['approved_qty'], 4);
    expect(item.data()!['collected_qty'], 0);
    final issues = await db
        .collection('branch_orders')
        .doc('o1')
        .collection('issues')
        .get();
    expect(issues.docs.single.data()['type'], 'Shortage');
  });
  test(
    'Driver purchases remain by branch and allow new quantities and units',
    () async {
      const date = '2026-09-21';
      for (var index = 1; index <= 3; index++) {
        final orderId = 'order$index';
        final branchId = 'branch_$index';
        await db.collection('branches').doc(branchId).set({
          'name': 'Branch $index',
        });
        await db.collection('branch_orders').doc(orderId).set({
          'branch_id': branchId,
          'date': date,
          'status': 'assigned',
          'revision': 0,
          'driver_id': 'driver',
        });
        await db.collection('order_items').doc('onion$index').set({
          'branch_order_id': orderId,
          'branch_id': branchId,
          'item_id': 'onion',
          'item_name': 'Onion',
          'category': 'Vegetables',
          'supplier': 'Pasar',
          'unit_type': 'KG',
          'approved_qty': 1,
          'collected_qty': 0,
          'delivered_qty': 0,
        });
      }
      final service = DriverWorkflowService(db);
      final orderDocs = await db
          .collection('branch_orders')
          .where('driver_id', isEqualTo: 'driver')
          .get();
      final manifest = await service.loadManifest(orderDocs.docs);
      final purchaseLines = manifest.purchaseLines(date);

      expect(purchaseLines, hasLength(3));
      expect(purchaseLines.map((line) => line.branchName), [
        'Branch 1',
        'Branch 2',
        'Branch 3',
      ]);

      await service.confirmPurchases(
        user: driver,
        orders: manifest.assignments,
        allocations: {'onion1': 2, 'onion2': 1, 'onion3': 1},
        units: {'onion1': 'g', 'onion2': 'kg', 'onion3': 'kg'},
      );
      for (var index = 1; index <= 3; index++) {
        final order = await db
            .collection('branch_orders')
            .doc('order$index')
            .get();
        final item = await db
            .collection('order_items')
            .doc('onion$index')
            .get();
        expect(order.data()!['status'], 'collected');
        expect(item.data()!['collected_qty'], index == 1 ? 2 : 1);
      }
      expect(
        (await db.collection('order_items').doc('onion1').get())
            .data()!['collected_unit'],
        'g',
      );

      final refreshedOrders = await db
          .collection('branch_orders')
          .where('driver_id', isEqualTo: 'driver')
          .get();
      final deliveryManifest = await service.loadManifest(refreshedOrders.docs);
      expect(deliveryManifest.deliveryOrders(date), hasLength(3));
      expect(deliveryManifest.linesForOrder('order1').single.purchasedQty, 2);
      await service.confirmDelivery(
        user: driver,
        order: deliveryManifest
            .deliveryOrders(date)
            .firstWhere((order) => order.id == 'order1'),
        quantities: {'onion1': 3},
        units: {'onion1': 'box'},
      );
      final delivered = await db.collection('order_items').doc('onion1').get();
      expect(delivered.data()!['delivered_qty'], 3);
      expect(delivered.data()!['delivered_unit'], 'box');
    },
  );
  test('Driver purchase list sorts the same item across branches together', () {
    final manifest = DriverManifest(
      assignments: const [],
      lines: [
        manifestLine(id: '3', item: 'Kacang Kuda', branch: 'Branch 2'),
        manifestLine(id: '2', item: 'Badam', branch: 'Branch 2'),
        manifestLine(id: '1', item: 'Badam', branch: 'Branch 1'),
      ],
    );

    expect(
      manifest
          .purchaseLines('2026-10-01')
          .map((line) => '${line.itemName} / ${line.branchName}'),
      ['Badam / Branch 1', 'Badam / Branch 2', 'Kacang Kuda / Branch 2'],
    );
  });

  testWidgets('Order history separates submitted and verified orders', (
    tester,
  ) async {
    await db.collection('branch_orders').doc('submitted-history').set({
      'branch_id': 'b1',
      'status': 'pending',
      'date': '2026-10-01',
    });
    await db.collection('branch_orders').doc('verified-history').set({
      'branch_id': 'b1',
      'status': 'verified',
      'date': '2026-10-02',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderHistoryScreen(user: sv, orderService: OrderService(db)),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Submitted'), findsOneWidget);
    expect(find.text('Verified'), findsOneWidget);

    await tester.tap(find.text('Verified'));
    await tester.pumpAndSettle();
    expect(find.text('2026-10-02').hitTestable(), findsOneWidget);
    expect(find.text('2026-10-01').hitTestable(), findsNothing);

    await tester.tap(find.text('Submitted'));
    await tester.pumpAndSettle();
    expect(find.text('2026-10-01').hitTestable(), findsOneWidget);
    expect(find.text('2026-10-02').hitTestable(), findsNothing);
  });

  testWidgets('Driver page keeps Pasar purchases separate by branch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const date = '2026-09-21';
    for (var index = 1; index <= 3; index++) {
      await db.collection('branches').doc('branch_$index').set({
        'name': 'Branch $index',
      });
      await db.collection('branch_orders').doc('order$index').set({
        'branch_id': 'branch_$index',
        'date': date,
        'status': 'assigned',
        'revision': 0,
        'driver_id': 'driver',
      });
      await db.collection('order_items').doc('onion$index').set({
        'branch_order_id': 'order$index',
        'branch_id': 'branch_$index',
        'item_id': 'onion',
        'item_name': 'Onion',
        'category': 'Vegetables',
        'supplier': 'Pasar',
        'unit_type': 'KG',
        'approved_qty': 1,
        'collected_qty': 0,
        'delivered_qty': 0,
      });
    }

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: DriverOperationsScreen(
          user: driver,
          database: db,
          onLogout: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Onion'), findsNWidgets(3));
    expect(find.textContaining('Branch 1'), findsOneWidget);
    expect(find.textContaining('Branch 2'), findsOneWidget);
    expect(find.textContaining('Branch 3'), findsOneWidget);
    expect(find.textContaining('combined'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('PM monthly review separates suppliers for one branch', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('b1').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('monthly').set({
      'branch_id': 'b1',
      'date': '$month-05',
      'status': 'completed',
    });
    await db.collection('order_items').doc('monthly-pasar').set({
      'branch_order_id': 'monthly',
      'supplier': 'Pasar',
      'item_name': 'Onion',
      'unit_type': 'kg',
      'requested_qty': 2,
      'approved_qty': 2,
      'delivered_qty': 2,
    });
    await db.collection('order_items').doc('monthly-admin').set({
      'branch_order_id': 'monthly',
      'supplier': 'Admin Store',
      'item_name': 'Rice',
      'unit_type': 'bag',
      'requested_qty': 1,
      'approved_qty': 1,
      'delivered_qty': 1,
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MonthlyReviewScreen(database: db),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Branch 1'), findsOneWidget);
    expect(find.text('MONTHLY ITEM TOTALS'), findsOneWidget);
    expect(find.text('Onion'), findsOneWidget);
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.text('Onion'), findsNWidgets(2));
    await tester.tap(find.text('Balaji'));
    await tester.pumpAndSettle();
    expect(
      find.text('No Balaji orders for this branch and month.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Admin Store'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ExpansionTile));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  for (final delivery in [true, false]) {
    testWidgets(
      'Driver ${delivery ? 'delivery' : 'purchase'} adjustment dismisses safely',
      (tester) async {
        await db.collection('branch_orders').doc('o1').update({
          'driver_id': 'driver',
          'date': '2026-09-21',
          'status': delivery ? 'collected' : 'assigned',
        });
        await db.collection('order_items').doc('i1').update({
          'approved_qty': 4,
          'collected_qty': 4,
          'unit_type': 'KG',
        });
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.light(),
            home: DriverOperationsScreen(
              user: driver,
              database: db,
              onLogout: () async {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        if (delivery) {
          await tester.tap(find.text('Delivery'));
          await tester.pumpAndSettle();
          await tester.tap(find.byType(ExpansionTile));
          await tester.pumpAndSettle();
        }
        final adjust = find.byTooltip(
          delivery
              ? 'Adjust delivered quantity'
              : 'Adjust purchased quantity and unit',
        );
        for (final dismissal in [
          'Cancel',
          'barrier',
          'back',
          'Apply',
          'Cancel',
        ]) {
          await tester.tap(adjust);
          await tester.pumpAndSettle();
          expect(
            tester.widget<TextField>(find.byType(TextField)).controller!.text,
            dismissal == 'Cancel' &&
                    tester
                            .widget<CheckboxListTile>(
                              find.byType(CheckboxListTile),
                            )
                            .value ==
                        true
                ? '2'
                : '4',
          );
          await tester.enterText(find.byType(TextField), '2');
          if (dismissal == 'barrier') {
            await tester.tapAt(const Offset(5, 5));
          } else if (dismissal == 'back') {
            await tester.binding.handlePopRoute();
          } else {
            await tester.tap(find.text(dismissal));
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.byType(AlertDialog), findsNothing);
        }
        expect(
          tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
          isTrue,
        );
        final saved = await db.collection('order_items').doc('i1').get();
        expect(saved.data()!['delivered_qty'], 0);
      },
    );
  }

  testWidgets(
    'Delivery branches expand independently and completed orders are separate',
    (tester) async {
      tester.view.physicalSize = const Size(400, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (var index = 1; index <= 3; index++) {
        await db.collection('branches').doc('b$index').set({
          'name': 'Branch $index',
        });
        await db.collection('branch_orders').doc('o$index').set({
          'branch_id': 'b$index',
          'driver_id': 'driver',
          'date': '2026-09-21',
          'status': index == 3 ? 'completed' : 'collected',
          'revision': 0,
        });
        await db.collection('order_items').doc('i$index').set({
          'branch_order_id': 'o$index',
          'branch_id': 'b$index',
          'item_name': 'Item $index',
          'supplier': 'Pasar',
          'unit_type': 'KG',
          'approved_qty': 4,
          'collected_qty': 4,
          'delivered_qty': index == 3 ? 4 : 0,
        });
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DriverOperationsScreen(
            user: driver,
            database: db,
            onLogout: () async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delivery'));
      await tester.pumpAndSettle();
      expect(find.text('Pending deliveries'), findsOneWidget);
      expect(find.text('Completed deliveries'), findsOneWidget);
      expect(find.text('Item 1'), findsNothing);
      for (final branch in ['Branch 1', 'Branch 2']) {
        await tester.tap(find.text(branch));
        await tester.pumpAndSettle();
      }
      expect(find.text('Item 1'), findsOneWidget);
      expect(find.text('Item 2'), findsOneWidget);
      await tester.tap(find.byKey(const Key('delivery-i1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Branch 1'));
      await tester.pumpAndSettle();
      expect(find.text('Item 1'), findsNothing);
      expect(find.text('Item 2'), findsOneWidget);
      await tester.tap(find.text('Branch 1'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const Key('delivery-i1')))
            .value,
        isTrue,
      );
      expect(
        tester.getTopLeft(find.text('Completed deliveries')).dy,
        greaterThan(tester.getTopLeft(find.text('Branch 2')).dy),
      );
      await tester.tap(find.text('Branch 3'));
      await tester.pumpAndSettle();
      expect(find.text('Item 3'), findsOneWidget);
      expect(
        tester
            .widget<CheckboxListTile>(find.byKey(const Key('delivery-i3')))
            .onChanged,
        isNull,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('Driver quantity is fixed in the order UI', (tester) async {
    tester.view.physicalSize = const Size(320, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await db.collection('branch_orders').doc('o1').update({
      'status': 'assigned',
      'revision': 2,
      'driver_id': 'driver',
    });
    await db.collection('order_items').doc('i1').update({'approved_qty': 4});

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderWorkspaceScreen(user: driver, orderId: 'o1', database: db),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('driver-fixed-quantity-i1')), findsOneWidget);
    expect(find.byKey(const Key('quantity-editor-i1')), findsNothing);
    expect(find.byIcon(Icons.add_circle_outline), findsNothing);
    expect(find.byIcon(Icons.remove_circle_outline), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('only PM sees Assign driver on a verified order', (tester) async {
    await db.collection('branch_orders').doc('o1').update({
      'status': 'verified',
      'revision': 1,
    });

    Future<void> showFor(AppUser user) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OrderWorkspaceScreen(user: user, orderId: 'o1', database: db),
        ),
      );
      await tester.pumpAndSettle();
    }

    await showFor(pm);
    await tester.drag(find.byType(ListView), const Offset(0, -500));
    await tester.pumpAndSettle();
    expect(find.text('Assign driver'), findsOneWidget);

    await showFor(sv);
    expect(find.text('Assign driver'), findsNothing);
  });
  testWidgets('PM can add or exclude items while verifying a pending order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderWorkspaceScreen(user: pm, orderId: 'o1', database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Add item'), findsOneWidget);
    expect(find.byTooltip('Exclude item from approval'), findsOneWidget);
    await tester.tap(find.byTooltip('Exclude item from approval'));
    await tester.pump();
    expect(find.byKey(const Key('rejection-reason-i1')), findsOneWidget);
  });
  test('stale PM review cannot verify a newer SV revision', () async {
    await workflow.save(
      user: sv,
      orderId: 'o1',
      revision: 0,
      action: 'edit',
      quantities: {'i1': 6},
    );
    await expectLater(
      workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 0,
        action: 'verify',
        quantities: {'i1': 4},
      ),
      throwsStateError,
    );
  });
  test('another branch cannot edit', () async {
    const other = AppUser(
      uid: 'other',
      email: 'other@example.test',
      role: 'SV',
      name: 'Other',
      branchId: 'b2',
      driverCode: '',
    );
    await expectLater(
      workflow.save(
        user: other,
        orderId: 'o1',
        revision: 0,
        action: 'edit',
        quantities: {'i1': 5},
      ),
      throwsStateError,
    );
  });
  test('invalid quantities rejected', () async {
    for (final value in [-1.0, double.nan, double.infinity]) {
      await expectLater(
        workflow.save(
          user: sv,
          orderId: 'o1',
          revision: 0,
          action: 'edit',
          quantities: {'i1': value},
        ),
        throwsStateError,
      );
    }
  });
  test('PM can edit a completed order without reopening SV access', () async {
    await db.collection('branch_orders').doc('o1').update({
      'status': 'completed',
      'revision': 4,
    });
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 4,
      action: 'manager_edit',
      quantities: {'i1': 8},
      units: {'i1': 'carton'},
    );
    final order = await db.collection('branch_orders').doc('o1').get();
    final item = await db.collection('order_items').doc('i1').get();
    expect(order.data()!['status'], 'completed');
    expect(order.data()!['pm_edited'], isTrue);
    expect(order.data()!['pm_edit_count'], 1);
    expect(item.data()!['approved_qty'], 8);
    expect(item.data()!['unit_type'], 'carton');
    await expectLater(
      workflow.save(
        user: sv,
        orderId: 'o1',
        revision: 5,
        action: 'edit',
        quantities: {'i1': 7},
      ),
      throwsStateError,
    );
  });
  test('retrying order submission uses the same order', () async {
    final service = OrderService(db);
    const item = Item(
      id: 'carrot',
      name: 'Carrot',
      category: 'Vegetables',
      unit: 'KG',
      supplier: 'Pasar',
    );
    final lines = [CartLine(item: item, qty: 2)];
    await db.collection('items').doc('carrot').set({'active': true});
    await service.submitSupervisorOrder(sv, lines, requestId: 'retry');
    await service.submitSupervisorOrder(sv, lines, requestId: 'retry');
    final docs = await db
        .collection('order_items')
        .where('branch_order_id', isEqualTo: 'retry')
        .get();
    expect(docs.docs.length, 1);
    expect(docs.docs.single.data()['approved_qty'], 0);
  });
  test(
    'daily report combines shifts and cannot be duplicated per date',
    () async {
      final service = DailyTransactionService(db);
      final payload = {
        'date': '2026-09-19',
        'shifts': {
          'Morning': {'total_sales': 40},
          'Afternoon': {'total_sales': 35},
          'Night': {'total_sales': 25},
        },
        'total_sales': 100,
      };
      final id = await service.save(sv, payload);
      expect(id, 'b1_2026-09-19');
      await expectLater(service.save(sv, payload), throwsStateError);
    },
  );
  test(
    'Excel separates suppliers and preserves fractional numeric quantities',
    () {
      final bytes = WorkbookExport.orderBytes(
        {'branch_id': 'b1', 'date': '2026-09-19', 'status': 'pending'},
        [
          {
            'item_name': 'Carrot',
            'supplier': 'Pasar',
            'unit_type': 'KG',
            'requested_qty': 1.5,
          },
          {
            'item_name': 'Rice',
            'supplier': 'Admin Store',
            'unit_type': 'BAG',
            'requested_qty': 2,
          },
        ],
      );
      final book = Excel.decodeBytes(bytes);
      expect(book.tables.keys.toList(), ['Pasar', 'Balaji', 'Admin Store']);
      expect(book['Pasar'].rows[3][3]!.value, DoubleCellValue(1.5));
      expect(book['Balaji'].maxRows, 3);
    },
  );
  test('daily Excel separates shifts and includes a total sheet', () {
    final bytes = WorkbookExport.dailyBytes({
      'branch_id': 'b1',
      'date': '2026-09-21',
      'shifts': {
        'Morning': {'sales_inclusive_tax': 40},
        'Afternoon': {'sales_inclusive_tax': 35},
        'Night': {'sales_inclusive_tax': 25},
      },
      'total_sales': 100,
    });
    final book = Excel.decodeBytes(bytes);
    expect(
      book.tables.keys,
      containsAll(['Morning', 'Afternoon', 'Night', 'Total']),
    );
    expect(
      book['Total'].rows[5][1]!.value,
      anyOf(IntCellValue(100), DoubleCellValue(100)),
    );
  });
  test(
    'Driver sees an assignment empty state instead of a connection error',
    () {
      expect(
        emptyOrderMessage(driver, hasOrders: false),
        contains('No deliveries assigned yet'),
      );
      expect(
        emptyOrderMessage(driver, hasOrders: true),
        'No orders match this search or status.',
      );
    },
  );
  test('permission errors explain the Driver account setup problem', () {
    final message = orderLoadErrorMessage(
      driver,
      FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
    );
    expect(message, contains('active'));
    expect(message, contains('Driver role'));
    expect(message, isNot(contains('connection')));
  });
  test('Excel source catalog keeps Balaji empty', () {
    final items = ItemService.starterItems();
    expect(items.where((item) => item.supplier == 'Balaji'), isEmpty);
    expect(items.where((item) => item.supplier == 'Admin Store').length, 60);
    expect(items.where((item) => item.supplier == 'Pasar').length, 105);
    expect(
      items.singleWhere((item) => item.name == 'Kaya').supplier,
      'Admin Store',
    );
  });
  test('catalog import repairs the legacy Balaji supplier value', () async {
    final service = ItemService(db);
    await db.collection('items').doc('item_balaji_kaya').set({
      'name': 'Kaya',
      'category': 'Dairy & Eggs',
      'unit_type': 'kg',
      'supplier': 'Balaji',
      'active': true,
    });

    await service.seedMasterData();

    final repaired = await db.collection('items').doc('item_balaji_kaya').get();
    expect(repaired.data()!['supplier'], 'Admin Store');
    final balaji = await db
        .collection('items')
        .where('supplier', isEqualTo: 'Balaji')
        .get();
    expect(balaji.docs, isEmpty);
  });
  test('catalog import repairs generated IDs by catalog name', () async {
    final service = ItemService(db);
    await db.collection('items').doc('legacy-generated-id').set({
      'name': '  KAYA  ',
      'category': 'Dairy & Eggs',
      'unit_type': 'kg',
      'supplier': 'Balaji',
      'active': true,
    });

    await service.seedMasterData();

    final repaired = await db
        .collection('items')
        .doc('legacy-generated-id')
        .get();
    expect(repaired.data()!['supplier'], 'Admin Store');
  });
  test('catalog import preserves a genuine new Balaji item', () async {
    final service = ItemService(db);
    await db.collection('items').doc('future-balaji-item').set({
      'name': 'Future Balaji Product',
      'category': 'Other',
      'unit_type': 'pack',
      'supplier': 'Balaji',
      'active': true,
    });

    await service.seedMasterData();

    final item = await db.collection('items').doc('future-balaji-item').get();
    expect(item.data()!['supplier'], 'Balaji');
  });
}
