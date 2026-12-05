import 'package:lucide_icons/lucide_icons.dart';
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
import 'package:thaqwa_hive/services/auth_service.dart';
import 'package:thaqwa_hive/services/order_service.dart';
import 'package:thaqwa_hive/services/order_issue_service.dart';
import 'package:thaqwa_hive/services/item_service.dart';
import 'package:thaqwa_hive/services/workflow_service.dart';
import 'package:thaqwa_hive/services/daily_transaction_service.dart';
import 'package:thaqwa_hive/modules/excel_export/workbook_export.dart';
import 'package:thaqwa_hive/screens/orders/operations_dashboard.dart';
import 'package:thaqwa_hive/screens/orders/order_workspace_screen.dart';
import 'package:thaqwa_hive/screens/orders/monthly_review_screen.dart';
import 'package:thaqwa_hive/screens/orders/pasar_purchase_review_screen.dart';
import 'package:thaqwa_hive/screens/orders/pasar_day_table.dart';
import 'package:thaqwa_hive/data/pasar_suppliers.dart';
import 'package:thaqwa_hive/data/balaji_register.dart';
import 'package:thaqwa_hive/core/measurement_units.dart';
import 'package:thaqwa_hive/screens/driver/driver_operations_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/order_history_screen.dart';
import 'package:thaqwa_hive/screens/owner/owner_reports_screen.dart';
import 'package:thaqwa_hive/screens/owner/owner_dashboard.dart';
import 'package:thaqwa_hive/screens/owner/owner_orders_screen.dart';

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
const owner = AppUser(
  uid: 'owner',
  email: 'owner@example.test',
  role: 'Owner',
  name: 'Owner',
  branchId: '',
  driverCode: '',
);

class _StubAuth implements AuthService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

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
  testWidgets('PM drawer labels actions and shows unread notifications', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await db.collection('notifications').doc('n1').set({
      'recipient_uid': 'pm',
      'title': 'Order received',
      'read_at': null,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open menu, 1 unread notifications'));
    await tester.pumpAndSettle();
    for (final label in [
      'Notifications',
      'Manage Pasar suppliers',
      'Orders',
      'Purchase totals',
      'Log out',
    ]) {
      expect(
        find.descendant(of: find.byType(Drawer), matching: find.text(label)),
        findsOneWidget,
      );
    }
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Orders')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Order list'), findsOneWidget);
    expect(find.text('History report'), findsOneWidget);
    await tester.tap(find.text('History report'));
    await tester.pumpAndSettle();
    expect(find.text('Order History Report'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('PM import menu exposes all four template destinations', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    expect(find.text('Import Balaji register'), findsNothing);
    await tester.tap(find.text('Import'));
    await tester.pumpAndSettle();
    expect(find.text('Balaji items'), findsOneWidget);
    expect(find.text('Pasar items'), findsOneWidget);
    await tester.tap(find.text('Admin Store items'));
    await tester.pumpAndSettle();
    expect(find.text('Thaqwa Store'), findsOneWidget);
    expect(find.text('Inji Store'), findsOneWidget);
    await tester.ensureVisible(find.text('Inji Store'));
    await tester.tap(find.text('Inji Store'));
    await tester.pumpAndSettle();
    expect(find.text('Import Inji Store items'), findsOneWidget);
    expect(find.text('Download template'), findsOneWidget);
    expect(find.text('Choose Excel file'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('PM order list shows all branches and opens order review', (
    tester,
  ) async {
    await db.collection('branches').doc('b2').set({'name': 'Balakong'});
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await db.collection('branch_orders').doc('o1').update({
      'date': '2026-11-28',
      'status': 'pending',
      'destination': 'Pasar',
    });
    await db.collection('branch_orders').doc('o2').set({
      'date': '2026-11-27',
      'status': 'verified',
      'branch_id': 'b2',
      'destination': 'Balaji',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Orders')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Order list'));
    await tester.pumpAndSettle();
    expect(find.text('Order list'), findsOneWidget);
    expect(find.byKey(const Key('order-row-o1')), findsOneWidget);
    expect(find.byKey(const Key('order-row-o2')), findsOneWidget);
    expect(find.text('Balakong'), findsWidgets);
    expect(find.textContaining('Order o1'), findsNothing);
    await tester.tap(
      find.descendant(
        of: find.byType(ChoiceChip),
        matching: find.text('VERIFIED'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('order-row-o1')), findsNothing);
    await tester.tap(find.byKey(const Key('order-row-o2')));
    await tester.pumpAndSettle();
    expect(find.text('Order Review'), findsOneWidget);
    expect(find.text('Balakong'), findsOneWidget);
    expect(find.text('Assign driver'), findsOneWidget);
  });
  testWidgets('Admin Store tab shows only its items in an older mixed order', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.collection('branch_orders').doc('o1').update({'date': date});
    await db.collection('order_items').doc('i2').set({
      'branch_order_id': 'o1',
      'branch_id': 'b1',
      'item_name': 'Rice',
      'supplier': 'Admin Store',
      'unit_type': 'bag',
      'requested_qty': 2,
      'approved_qty': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Admin Store'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('order-row-o1')));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('Carrot'), findsNothing);
    expect(find.text('Verify order'), findsNothing);
    expect(find.text('Open complete order'), findsOneWidget);
    await tester.tap(find.text('Open complete order'));
    await tester.pumpAndSettle();
    expect(find.text('Carrot'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
  });
  testWidgets('Balaji detail hides other shop items', (tester) async {
    await db.collection('order_items').doc('balaji-line').set({
      'branch_order_id': 'o1',
      'branch_id': 'b1',
      'item_name': 'Tea',
      'supplier': 'Balaji',
      'unit_type': 'box',
      'requested_qty': 1,
      'approved_qty': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderWorkspaceScreen(
          user: pm,
          orderId: 'o1',
          database: db,
          supplierFilter: 'Balaji',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tea'), findsOneWidget);
    expect(find.text('Carrot'), findsNothing);
    expect(find.text('Open complete order'), findsOneWidget);
  });
  testWidgets('Editing a scoped mixed order does not change other shops', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await db.collection('branch_orders').doc('o1').update({
      'status': 'verified',
    });
    await db.collection('order_items').doc('i1').update({
      'approved_qty': 4,
      'unit_type': 'kg',
    });
    await db.collection('order_items').doc('i2').set({
      'branch_order_id': 'o1',
      'branch_id': 'b1',
      'item_name': 'Rice',
      'supplier': 'Admin Store',
      'unit_type': 'bag',
      'requested_qty': 2,
      'approved_qty': 2,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OrderWorkspaceScreen(
          user: pm,
          orderId: 'o1',
          database: db,
          supplierFilter: 'Admin Store',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Carrot'), findsNothing);
    expect(find.text('Assign driver'), findsNothing);
    await tester.tap(find.byTooltip('Edit order'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('quantity-editor-i2')), '3');
    await tester.ensureVisible(find.text('Save PM changes'));
    await tester.tap(find.text('Save PM changes'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, 'Corrected amount');
    await tester.tap(find.text('Save reason'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(
      (await db.collection('order_items').doc('i1').get())
          .data()!['approved_qty'],
      4,
    );
    expect(
      (await db.collection('order_items').doc('i2').get())
          .data()!['approved_qty'],
      3,
    );
  });
  testWidgets('PM drawer is disabled during Pasar edits', (tester) async {
    final now = DateTime.now();
    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.collection('branch_orders').doc('o1').update({
      'date': day,
      'destination': 'Pasar',
    });
    await db.collection('order_items').doc('i1').update({
      'unit_type': 'kg',
      'pasar_supplier': 'CTG',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final menuFinder = find.ancestor(
      of: find.byTooltip('Open menu'),
      matching: find.byType(IconButton),
    );
    final menu = tester.widget<IconButton>(menuFinder);
    expect(menu.onPressed, isNull);
    await tester.tap(find.text('Cancel edit'));
    await tester.pumpAndSettle();
    expect(tester.widget<IconButton>(menuFinder).onPressed, isNotNull);
  });
  testWidgets(
    'PM dashboard filters today, allows dates and keeps pending alerts actionable',
    (tester) async {
      final today = DateUtils.dateOnly(DateTime.now());
      final yesterday = today.subtract(const Duration(days: 1));
      String key(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      await db.collection('branch_orders').doc('today-one').set({
        'branch_id': 'b1',
        'status': 'verified',
        'date': key(today),
        'destination': 'Balaji',
      });
      await db.collection('branch_orders').doc('today-two').set({
        'branch_id': 'b2',
        'status': 'verified',
        'date': key(today),
        'destination': 'Balaji',
      });
      await db.collection('branch_orders').doc('older').set({
        'branch_id': 'b1',
        'status': 'pending',
        'date': key(yesterday),
        'destination': 'Balaji',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Balaji'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Today ·'), findsOneWidget);
      expect(find.byKey(const Key('order-row-today-one')), findsOneWidget);
      expect(find.byKey(const Key('order-row-today-two')), findsOneWidget);
      expect(find.byKey(const Key('order-row-older')), findsNothing);
      await tester.tap(find.textContaining('Today ·'));
      await tester.pumpAndSettle();
      expect(find.text('Select order date'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All dates'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-older')), findsOneWidget);
      await tester.tap(find.textContaining('new branch orders are waiting'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-older')), findsOneWidget);
      expect(find.byKey(const Key('order-row-today-one')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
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
        changeReason: 'Adjusted after review',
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
  test('Owner cannot assign a driver', () async {
    await workflow.save(
      user: pm,
      orderId: 'o1',
      revision: 0,
      action: 'verify',
      quantities: {'i1': 4},
    );
    await expectLater(
      workflow.save(
        user: owner,
        orderId: 'o1',
        revision: 1,
        action: 'assign',
        quantities: {},
        driverId: 'driver',
      ),
      throwsStateError,
    );
    expect(
      (await db.collection('branch_orders').doc('o1').get()).data()!['status'],
      'verified',
    );
  });
  testWidgets('Owner dashboard separates reports, management and tools', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1100);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OwnerDashboard(
          user: owner,
          auth: _StubAuth(),
          itemService: ItemService(db),
          database: db,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    expect(find.text('Reports'), findsOneWidget);
    expect(find.text('Management'), findsOneWidget);
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Order history report'), findsOneWidget);
  });
  testWidgets('Owner order oversight is read-only', (tester) async {
    final now = DateTime.now();
    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.collection('branch_orders').doc('o1').update({
      'status': 'verified',
      'date': day,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OwnerOrdersScreen(database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Assign driver'), findsNothing);
    await tester.tap(find.byKey(const Key('order-row-o1')));
    await tester.pumpAndSettle();
    expect(find.text('Carrot'), findsOneWidget);
    expect(find.text('Assign driver'), findsNothing);
    expect(find.text('Edit'), findsNothing);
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
      changeReason: 'Branch stock checked',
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
          'supplier': 'Admin Store',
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
        changeReason: 'Supplier packaging changed',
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
        changeReason: 'Extra delivery',
      );
      final delivered = await db.collection('order_items').doc('onion1').get();
      expect(delivered.data()!['delivered_qty'], 3);
      expect(delivered.data()!['delivered_unit'], 'box');
    },
  );
  testWidgets(
    'Driver confirms each shop independently, including mixed orders',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await db.collection('branch_orders').doc('o1').update({
        'driver_id': 'driver',
        'status': 'assigned',
        'date': '2026-09-21',
      });
      await db.collection('order_items').doc('i1').update({
        'approved_qty': 4,
        'unit_type': 'kg',
      });
      await db.collection('order_items').doc('mixed-admin').set({
        'branch_order_id': 'o1',
        'branch_id': 'b1',
        'item_name': 'Rice',
        'supplier': 'Admin Store',
        'unit_type': 'bag',
        'approved_qty': 2,
        'collected_qty': 0,
        'delivered_qty': 0,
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
      await tester.tap(find.text('All correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Pasar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm').last);
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        (await db.collection('branch_orders').doc('o1').get())
            .data()!['status'],
        'assigned',
      );
      expect(
        (await db.collection('order_items').doc('i1').get())
            .data()!['purchase_confirmed'],
        isTrue,
      );
      expect(
        (await db.collection('order_items').doc('mixed-admin').get())
            .data()!['purchase_confirmed'],
        isNull,
      );
      await tester.pumpWidget(const SizedBox.shrink());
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
      expect(find.text('Pasar confirmed'), findsOneWidget);
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const ValueKey('pasar-check-Carrot-kg-b1')),
            )
            .value,
        isTrue,
      );
      await tester.tap(find.text('Admin Store'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All correct'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm Admin Store'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm').last);
      await tester.pumpAndSettle();
      expect(
        (await db.collection('branch_orders').doc('o1').get())
            .data()!['status'],
        'collected',
      );
      expect(
        (await db.collection('order_items').doc('mixed-admin').get())
            .data()!['purchase_confirmed'],
        isTrue,
      );
      await tester.tap(find.text('Pasar'));
      await tester.pumpAndSettle();
      expect(find.text('Pasar confirmed'), findsOneWidget);
      expect(
        tester
            .widget<Checkbox>(
              find.byKey(const ValueKey('pasar-check-Carrot-kg-b1')),
            )
            .value,
        isTrue,
      );
    },
  );

  test(
    'PM changes reopen a previously checked item in an assigned mixed order',
    () async {
      await db.collection('branch_orders').doc('o1').update({
        'status': 'assigned',
        'driver_id': 'driver',
      });
      await db.collection('order_items').doc('i1').update({
        'approved_qty': 4,
        'unit_type': 'kg',
        'purchase_confirmed': true,
      });
      await workflow.save(
        user: pm,
        orderId: 'o1',
        revision: 0,
        action: 'manager_edit',
        quantities: {'i1': 5},
        units: {'i1': 'kg'},
        changeReason: 'Supplier quantity changed',
      );
      expect(
        (await db.collection('order_items').doc('i1').get())
            .data()!['purchase_confirmed'],
        isFalse,
      );
    },
  );

  test('Pasar checklist rejects quantity or unit changes', () async {
    await db.collection('branch_orders').doc('o1').update({
      'driver_id': 'driver',
      'status': 'assigned',
      'date': '2026-09-21',
    });
    await db.collection('order_items').doc('i1').update({
      'approved_qty': 4,
      'unit_type': 'kg',
    });
    final service = DriverWorkflowService(db);
    var docs = await db
        .collection('branch_orders')
        .where('driver_id', isEqualTo: 'driver')
        .get();
    var manifest = await service.loadManifest(docs.docs);
    Future<void> purchase(double quantity, String unit) =>
        service.confirmPurchases(
          user: driver,
          orders: manifest.assignments,
          allocations: {'i1': quantity},
          units: {'i1': unit},
        );
    await expectLater(purchase(5, 'kg'), throwsStateError);
    await expectLater(purchase(4, 'g'), throwsStateError);
    await purchase(4, 'kg');
    docs = await db
        .collection('branch_orders')
        .where('driver_id', isEqualTo: 'driver')
        .get();
    manifest = await service.loadManifest(docs.docs);
    Future<void> deliver(double quantity, String unit) =>
        service.confirmDelivery(
          user: driver,
          order: manifest.assignments.single,
          quantities: {'i1': quantity},
          units: {'i1': unit},
        );
    await expectLater(deliver(5, 'kg'), throwsStateError);
    await expectLater(deliver(4, 'g'), throwsStateError);
    await deliver(4, 'kg');
  });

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

    await tester.tap(find.text('All dates'));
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

    expect(find.text('Onion'), findsOneWidget);
    expect(find.text('01'), findsOneWidget);
    expect(find.text('02'), findsOneWidget);
    expect(find.text('03'), findsOneWidget);
    final total = find.byKey(const ValueKey('pasar-total-Onion-KG'));
    expect(tester.widget<Checkbox>(total).value, isFalse);
    for (var index = 1; index <= 3; index++) {
      final check = find.byKey(ValueKey('pasar-check-Onion-KG-branch_$index'));
      await tester.ensureVisible(check);
      await tester.tap(check);
      await tester.pumpAndSettle();
      expect(tester.widget<Checkbox>(total).value, index == 3);
    }
    expect(find.byTooltip('Adjust purchased quantity and unit'), findsNothing);
    expect(tester.widget<Checkbox>(total).value, isTrue);
    expect(find.text('Confirm Pasar'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('Confirm Pasar')).dy,
      lessThanOrEqualTo(900),
    );
    expect(find.textContaining('combined'), findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('Owner daily report groups filtered records without statistics', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final day =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('b1').set({'name': 'Branch One'});
    await db.collection('daily_transactions').doc('d1').set({
      'branch_id': 'b1',
      'date': day,
      'total_sales': 100,
      'purchase': 20,
      'shifts': {
        'Morning': {'total_sales': 60, 'purchase': 10},
        'Night': {'total_sales': 40, 'purchase': 10},
      },
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OwnerReportsScreen(database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Choose filters and search.'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('100.00'), findsOneWidget);
    expect(find.byIcon(Icons.bar_chart), findsNothing);
    expect(find.text('Statistic'), findsNothing);
    await tester.tap(find.text('Date').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Shift').last);
    await tester.pumpAndSettle();
    expect(find.text('Morning'), findsOneWidget);
    expect(find.text('60.00'), findsOneWidget);
    expect(find.text('40.00'), findsOneWidget);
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
    await db.collection('order_items').doc('monthly-onion-adjusted').set({
      'branch_order_id': 'monthly',
      'supplier': 'Pasar',
      'item_name': 'Onion',
      'unit_type': 'g',
      'delivered_unit': 'g',
      'delivered_qty': 520,
      'approved_qty': 1000,
      'post_delivery_edited': true,
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MonthlyReviewScreen(database: db),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Choose filters and search.'), findsOneWidget);
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect(find.text('Onion'), findsOneWidget);
    expect(find.text('Rice'), findsOneWidget);
    expect(find.text('3 kg'), findsOneWidget);
    expect(find.text('+0.48 kg'), findsOneWidget);
    expect(find.byIcon(Icons.bar_chart), findsNothing);
    expect(find.byTooltip('Download'), findsOneWidget);
    expect(find.text('Download'), findsNothing);
    await tester.tap(find.byTooltip('Download'));
    await tester.pumpAndSettle();
    expect(find.text('Download Excel'), findsOneWidget);
    expect(find.text('Download PDF'), findsOneWidget);
    Navigator.of(tester.element(find.text('Download PDF'))).pop();
    await tester.pumpAndSettle();
    DataTable table() => tester.widget<DataTable>(find.byType(DataTable));
    expect((table().columns.first.label as Text).data, 'Branch');
    await tester.tap(find.byType(DropdownButtonFormField<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Branch 1').last);
    await tester.pumpAndSettle();
    expect((table().columns.first.label as Text).data, 'Branch');
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    expect((table().columns.first.label as Text).data, 'Item');
    expect(find.text('Branch 1'), findsNWidgets(2));
    await tester.tap(find.text('Pasar'));
    await tester.pumpAndSettle();
    expect(find.text('Rice'), findsNothing);
    await tester.ensureVisible(find.byTooltip('Order details'));
    await tester.tap(find.byTooltip('Order details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Order\nDelivered'), findsNWidgets(2));
    Navigator.of(
      tester.element(find.textContaining('Order\nDelivered').first),
    ).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Balaji'));
    await tester.pumpAndSettle();
    expect(find.text('No delivered items for this selection.'), findsOneWidget);
    await tester.tap(find.text('Admin Store'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Order details'));
    await tester.tap(find.byTooltip('Order details'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Rice'), findsNWidgets(2));
    expect(tester.takeException(), isNull);
  });
  test('order report Excel contains summary and individual order details', () {
    final bytes = WorkbookExport.reportBytes(
      period: '2026-10-01 to 2026-12-31',
      supplier: 'All',
      view: 'Item',
      totals: [
        {
          'branch': 'Branch 1',
          'item': 'Onion',
          'delivered': '3 kg',
          'adjustment': '+0.5 kg',
          'final': '3.5 kg',
          'notes': 'Older data needs review',
        },
      ],
      details: [
        {
          'date': '2026-10-10',
          'branch': 'Branch 1',
          'supplier': 'Pasar',
          'item': 'Onion',
          'order': 'order-1',
          'delivered': '3 kg',
          'final': '3.5 kg',
        },
      ],
    );
    final book = Excel.decodeBytes(bytes);
    expect(book.tables.keys, containsAll(['Totals', 'Order Details']));
    expect(book['Totals'].rows[2][0]!.value.toString(), 'Branch');
    expect(book['Totals'].rows[3][4]!.value.toString(), '3.5 kg');
    expect(
      book['Totals'].rows[3][5]!.value.toString(),
      'Older data needs review',
    );
    expect(
      book['Order Details'].rows[0].map((cell) => cell?.value.toString()),
      isNot(contains('Order ID')),
    );
    expect(book['Order Details'].rows[1][4]!.value.toString(), '3 kg');
    expect(book['Order Details'].rows[1][5]!.value.toString(), '3.5 kg');
    final singleBranch = Excel.decodeBytes(
      WorkbookExport.reportBytes(
        period: '2026',
        supplier: 'All',
        view: 'Date',
        branchName: 'Branch 1',
        totals: [
          {
            'date': '2026-10-10',
            'branch': 'Branch 1',
            'item': 'Onion',
            'final': '3.5 kg',
          },
        ],
        details: [
          {'date': '2026-10-10', 'branch': 'Branch 1', 'item': 'Onion'},
        ],
      ),
    );
    expect(
      singleBranch['Totals'].rows[1][3]!.value.toString(),
      'Branch: Branch 1',
    );
    expect(singleBranch['Totals'].rows[2][0]!.value.toString(), 'Date');
    expect(singleBranch['Totals'].rows[2][1]!.value.toString(), 'Item');
    expect(
      singleBranch['Order Details'].rows[1][1]!.value.toString(),
      'Branch 1',
    );
  });
  testWidgets(
    'order report table fits a narrow phone and scrolls horizontally',
    (tester) async {
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final date = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';
      await db.collection('branches').doc('long').set({
        'name': 'A Branch With An Exceptionally Long Name',
      });
      await db.collection('branch_orders').doc('mobile-order').set({
        'branch_id': 'long',
        'date': date,
        'status': 'completed',
      });
      await db.collection('order_items').doc('mobile-item').set({
        'branch_order_id': 'mobile-order',
        'supplier': 'Pasar',
        'item_name': 'An Exceptionally Long Inventory Item Name',
        'delivered_qty': 2,
        'unit_type': 'kg',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: MonthlyReviewScreen(database: db),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Search'));
      await tester.pumpAndSettle();
      expect(find.byType(DataTable), findsOneWidget);
      expect(
        find.text('An Exceptionally Long Inventory Item Name'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('report month and year selectors use whole periods', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: MonthlyReviewScreen(database: db),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Choose period'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Month range'));
    await tester.pumpAndSettle();
    expect(find.text('From month'), findsOneWidget);
    expect(find.text('To month'), findsOneWidget);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final start = DateTime(now.year, now.month - 2, 1);
    final end = DateTime(now.year, now.month + 1, 0);
    String date(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    expect(find.text('${date(start)} to ${date(end)}'), findsOneWidget);
    await tester.tap(find.byTooltip('Choose period'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Year range'));
    await tester.pumpAndSettle();
    expect(find.text('From month'), findsNothing);
    await tester.tap(find.text('Apply'));
    await tester.pumpAndSettle();
    expect(
      find.text('${start.year}-01-01 to ${end.year}-12-31'),
      findsOneWidget,
    );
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
          'supplier': 'Admin Store',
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
        } else {
          await tester.tap(find.text('Admin Store'));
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
                    (delivery
                        ? tester
                                  .widget<CheckboxListTile>(
                                    find.byType(CheckboxListTile),
                                  )
                                  .value ==
                              true
                        : tester
                                  .widget<CheckboxListTile>(
                                    find.byType(CheckboxListTile),
                                  )
                                  .value ==
                              true)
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
    expect(find.byIcon(LucideIcons.plusCircle), findsNothing);
    expect(find.byIcon(LucideIcons.minusCircle), findsNothing);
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
    await showFor(owner);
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
    expect(find.text('Add item'), findsNothing);
    expect(find.byKey(const Key('quantity-editor-i1')), findsNothing);
    expect(find.byIcon(LucideIcons.plusCircle), findsNothing);
    await tester.tap(find.byTooltip('Edit order'));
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
      changeReason: 'Corrected quantity',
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
  test(
    'large interrupted submissions stay unpublished and retry safely',
    () async {
      final lines = <CartLine>[];
      for (var i = 0; i < 25; i++) {
        final id = 'item${i.toString().padLeft(2, '0')}';
        final item = Item(
          id: id,
          name: id,
          category: 'Food',
          unit: 'kg',
          supplier: 'Pasar',
        );
        lines.add(CartLine(item: item, qty: 1));
        await db.collection('items').doc(id).set({
          'active': i != 20,
          'supplier': 'Pasar',
          'pasar_supplier': 'CTG',
        });
      }
      final service = OrderService(db);
      await expectLater(
        service.submitSupervisorOrder(sv, lines, requestId: 'large'),
        throwsStateError,
      );
      expect(
        (await db.collection('branch_orders').doc('large').get()).exists,
        isFalse,
      );
      await db.collection('items').doc('item20').update({'active': true});
      await service.submitSupervisorOrder(sv, lines, requestId: 'large');
      await service.submitSupervisorOrder(sv, lines, requestId: 'large');
      expect(
        (await db.collection('branch_orders').doc('large').get())
            .data()?['status'],
        'pending',
      );
      expect(
        (await db
                .collection('order_items')
                .where('branch_order_id', isEqualTo: 'large')
                .get())
            .docs
            .length,
        25,
      );
    },
  );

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
    await db.collection('items').doc('carrot').set({
      'active': true,
      'supplier': 'Pasar',
      'pasar_supplier': 'CTG',
    });
    await service.submitSupervisorOrder(sv, lines, requestId: 'retry');
    await service.submitSupervisorOrder(sv, lines, requestId: 'retry');
    final docs = await db
        .collection('order_items')
        .where('branch_order_id', isEqualTo: 'retry')
        .get();
    expect(docs.docs.length, 1);
    expect(docs.docs.single.data()['approved_qty'], 0);
    expect(docs.docs.single.data()['pasar_supplier'], 'CTG');
    await db.collection('items').doc('carrot').update({
      'pasar_supplier': 'Ayisha',
    });
    final unchanged = await db
        .collection('order_items')
        .where('branch_order_id', isEqualTo: 'retry')
        .get();
    expect(unchanged.docs.single.data()['pasar_supplier'], 'CTG');
  });
  test(
    'mixed cart creates separate destination orders without duplicates',
    () async {
      const pasar = Item(
        id: 'sawi',
        name: 'Sawi',
        category: 'Vegetables',
        unit: 'kg',
        supplier: 'Pasar',
      );
      const admin = Item(
        id: 'rice',
        name: 'Rice',
        category: 'Dry Goods',
        unit: 'bag',
        supplier: 'Admin Store',
      );
      await db.collection('items').doc('sawi').set({
        'active': true,
        'supplier': 'Pasar',
        'pasar_supplier': 'Outside Supplier',
      });
      await db.collection('items').doc('rice').set({
        'active': true,
        'supplier': 'Admin Store',
        'admin_store_section': 'Inji Store',
      });
      final service = OrderService(db);
      final lines = [
        CartLine(item: pasar, qty: 2),
        CartLine(item: admin, qty: 3),
      ];
      await service.submitSupervisorOrder(sv, lines, requestId: 'mixed');
      await service.submitSupervisorOrder(sv, lines, requestId: 'mixed');
      final orders = await db
          .collection('branch_orders')
          .where('submission_id', isEqualTo: 'mixed')
          .get();
      expect(orders.docs.length, 2);
      expect(orders.docs.map((d) => d.data()['destination']).toSet(), {
        'Pasar',
        'Admin Store',
      });
      for (final order in orders.docs) {
        final items = await db
            .collection('order_items')
            .where('branch_order_id', isEqualTo: order.id)
            .get();
        expect(items.docs.length, 1);
        expect(
          items.docs.single.data()['supplier'],
          order.data()['destination'],
        );
        if (order.data()['destination'] == 'Admin Store') {
          expect(items.docs.single.data()['admin_store_section'], 'Inji Store');
        }
      }
      await expectLater(
        workflow.addItem(pm, 'mixed', 0, admin),
        throwsStateError,
      );
    },
  );
  testWidgets('PM Pasar table edits the latest SV received correction', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('branch_01').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('corrected').set({
      'date': date,
      'status': 'completed',
      'destination': 'Pasar',
      'branch_id': 'branch_01',
      'supervisor_id': 'sv',
      'revision': 0,
    });
    await db.collection('order_items').doc('corrected-line').set({
      'branch_order_id': 'corrected',
      'branch_id': 'branch_01',
      'item_name': 'Sawi',
      'supplier': 'Pasar',
      'pasar_supplier': 'Outside Supplier',
      'unit_type': 'kg',
      'approved_qty': 10,
      'delivered_qty': 10,
      'delivered_unit': 'kg',
      'sv_received_qty': 8,
      'sv_received_unit': 'kg',
      'final_source': 'sv',
      'rejection_reason': '',
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PasarDayTable(user: pm, database: db, date: today),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Collected / Completed'));
    await tester.pumpAndSettle();
    expect(find.text('8'), findsWidgets);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    final quantityField = find.byType(TextField).first;
    expect(tester.widget<TextField>(quantityField).controller!.text, '8.0');
    await tester.enterText(quantityField, '10');
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Recounted');
    await tester.tap(find.text('Save reason'));
    await tester.pumpAndSettle();
    final item =
        (await db.collection('order_items').doc('corrected-line').get())
            .data()!;
    expect(item['delivered_qty'], 10);
    expect(item['final_source'], 'pm');
    expect(item['approved_qty'], 10);
  });

  testWidgets('phone can scroll vertically from inside a long Pasar table', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('branch_01').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('long').set({
      'date': date,
      'status': 'pending',
      'destination': 'Pasar',
      'branch_id': 'branch_01',
      'revision': 0,
    });
    for (var i = 0; i < 24; i++) {
      await db.collection('order_items').doc('long$i').set({
        'branch_order_id': 'long',
        'branch_id': 'branch_01',
        'item_name': 'Item ${i.toString().padLeft(2, '0')}',
        'supplier': 'Pasar',
        'pasar_supplier': 'Outside Supplier',
        'unit_type': 'kg',
        'requested_qty': 1,
        'approved_qty': 0,
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PasarDayTable(user: pm, database: db, date: today),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final item = find.text('Item 03');
    final before = tester.getTopLeft(item).dy;
    await tester.dragFrom(tester.getCenter(item), const Offset(0, -220));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(item).dy, lessThan(before - 100));
    expect(tester.takeException(), isNull);
  });

  testWidgets('PM dashboard leaves room for Pasar table on a small phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('branch_01').set({
      'name': 'Branch 1',
      'active': true,
    });
    await db.collection('branch_orders').doc('small-phone').set({
      'date': date,
      'status': 'pending',
      'destination': 'Pasar',
      'branch_id': 'branch_01',
      'revision': 0,
    });
    await db.collection('order_items').doc('small-phone-item').set({
      'branch_order_id': 'small-phone',
      'branch_id': 'branch_01',
      'item_name': 'Sawi',
      'supplier': 'Pasar',
      'pasar_supplier': 'Outside Supplier',
      'unit_type': 'kg',
      'requested_qty': 2,
      'approved_qty': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('to verify'), findsOneWidget);
    expect(find.text('Sawi'), findsOneWidget);
    expect(find.text('Confirm'), findsOneWidget);
    expect(tester.getSize(find.byType(ListView).last).height, greaterThan(180));
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone Pasar tables hide branches without items per supplier', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    for (var i = 1; i <= 3; i++) {
      await db.collection('branches').doc('branch_0$i').set({
        'name': 'Branch $i',
        'active': true,
      });
    }
    for (var i = 1; i <= 2; i++) {
      final branch = 'branch_0$i';
      await db.collection('branch_orders').doc('phone$i').set({
        'date': date,
        'status': 'pending',
        'destination': 'Pasar',
        'branch_id': branch,
        'supervisor_id': 'sv',
        'revision': 0,
      });
      await db.collection('order_items').doc('line$i').set({
        'branch_order_id': 'phone$i',
        'branch_id': branch,
        'item_name': i == 1 ? 'Sawi' : 'Orange',
        'supplier': 'Pasar',
        'pasar_supplier': i == 1 ? 'Outside Supplier' : 'Melon-Fruits',
        'unit_type': 'kg',
        'requested_qty': i,
        'approved_qty': 0,
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PasarDayTable(user: pm, database: db, date: today),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final outside = find.byKey(const ValueKey('pasar-table-Outside Supplier'));
    expect(
      find.descendant(of: outside, matching: find.text('01')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: outside, matching: find.text('02')),
      findsNothing,
    );
    expect(find.text('03'), findsNothing);
    await tester.drag(find.byType(ListView).last, const Offset(0, -400));
    await tester.pumpAndSettle();
    final melon = find.byKey(const ValueKey('pasar-table-Melon-Fruits'));
    expect(
      find.descendant(of: melon, matching: find.text('02')),
      findsOneWidget,
    );
    expect(find.descendant(of: melon, matching: find.text('01')), findsNothing);
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(outside);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(of: outside, matching: find.byType(TextButton)).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Edit individual orders'), findsOneWidget);
    expect(find.byKey(const ValueKey('pasar-unit-line1')), findsOneWidget);
    await tester.enterText(
      find
          .descendant(
            of: find.byType(AlertDialog),
            matching: find.byType(TextField),
          )
          .first,
      '4',
    );
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: outside, matching: find.text('4')),
      findsWidgets,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Pasar table combines branch orders then confirms and assigns them',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final today = DateUtils.dateOnly(DateTime.now());
      final date =
          '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
      for (var i = 1; i <= 3; i++) {
        final branch = i == 3 ? 'b2' : 'b1';
        await db.collection('branches').doc(branch).set({
          'name': branch == 'b1' ? 'Branch 1' : 'Branch 2',
          'active': true,
        });
        await db.collection('branch_orders').doc('p$i').set({
          'date': date,
          'status': 'pending',
          'destination': 'Pasar',
          'branch_id': branch,
          'supervisor_id': 'sv',
          'revision': 0,
        });
        await db.collection('order_items').doc('pi$i').set({
          'branch_order_id': 'p$i',
          'branch_id': branch,
          'item_id': 'sawi',
          'item_name': 'Sawi',
          'supplier': 'Pasar',
          'pasar_supplier': 'Outside Supplier',
          'unit_type': 'kg',
          'requested_qty': i,
          'approved_qty': 0,
          'rejection_reason': '',
        });
      }
      await db.collection('branch_orders').doc('legacy-mixed').set({
        'date': date,
        'status': 'pending',
        'branch_id': 'b1',
        'revision': 0,
      });
      await db.collection('order_items').doc('legacy-p').set({
        'branch_order_id': 'legacy-mixed',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'supplier': 'Pasar',
        'requested_qty': 8,
        'unit_type': 'kg',
      });
      await db.collection('order_items').doc('legacy-a').set({
        'branch_order_id': 'legacy-mixed',
        'branch_id': 'b1',
        'item_name': 'Rice',
        'supplier': 'Admin Store',
        'requested_qty': 1,
        'unit_type': 'bag',
      });
      await db.collection('branch_orders').doc('rejected-pasar').set({
        'date': date,
        'status': 'rejected',
        'destination': 'Pasar',
        'branch_id': 'b1',
        'revision': 1,
      });
      await db.collection('order_items').doc('rejected-line').set({
        'branch_order_id': 'rejected-pasar',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'supplier': 'Pasar',
        'unit_type': 'kg',
        'approved_qty': 0,
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: PasarDayTable(user: pm, database: db, date: today),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Outside Supplier'), findsOneWidget);
      expect(find.text('6'), findsOneWidget);
      expect(find.text('01'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      expect(find.text('Earlier mixed orders'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 (2)'));
      await tester.pumpAndSettle();
      expect(find.text('Edit individual orders'), findsOneWidget);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        '4',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.text('9'), findsOneWidget);
      await tester.tap(find.text('Cancel edit'));
      await tester.pumpAndSettle();
      expect(find.text('6'), findsOneWidget);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3 (2)'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        '4',
      );
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), 'Quantity correction');
      await tester.tap(find.text('Save reason'));
      await tester.pumpAndSettle();
      expect(
        (await db.collection('order_items').doc('pi1').get())
            .data()!['approved_qty'],
        4,
      );
      expect(
        (await db.collection('branch_orders').doc('p1').get())
            .data()!['status'],
        'verified',
      );
      expect(
        (await db.collection('branch_orders').doc('legacy-mixed').get())
            .data()!['status'],
        'pending',
      );
      await tester.tap(find.text('Assign Driver'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('driver'));
      await tester.pumpAndSettle();
      for (var i = 1; i <= 3; i++) {
        final order = (await db.collection('branch_orders').doc('p$i').get())
            .data()!;
        expect(order['status'], 'assigned');
        expect(order['driver_id'], 'driver');
      }
      await tester.ensureVisible(find.text('Rejected / Cancelled'));
      await tester.tap(find.text('Rejected / Cancelled'));
      await tester.pumpAndSettle();
      expect(find.text('Individual orders (1)'), findsOneWidget);
      await tester.tap(find.text('Individual orders (1)'));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('pasar-order-rejected-pasar')),
        findsOneWidget,
      );
      expect(find.textContaining('rejected-pasar'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('PM changes a Pasar branch unit without converting quantity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final today = DateUtils.dateOnly(DateTime.now());
    final date =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('b1').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('units-order').set({
      'date': date,
      'status': 'verified',
      'destination': 'Pasar',
      'branch_id': 'b1',
      'revision': 0,
    });
    await db.collection('order_items').doc('units-line').set({
      'branch_order_id': 'units-order',
      'branch_id': 'b1',
      'item_name': 'Sawi',
      'supplier': 'Pasar',
      'unit_type': 'kg',
      'requested_qty': 2,
      'approved_qty': 2,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: PasarDayTable(user: pm, database: db, date: today),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pasar-unit-units-line')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('g').last);
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '2',
    );
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), 'Unit correction');
    await tester.tap(find.text('Save reason'));
    await tester.pumpAndSettle();
    final item = (await db.collection('order_items').doc('units-line').get())
        .data()!;
    expect(item['unit_type'], 'g');
    expect(item['approved_qty'], 2);
    expect(
      (await db.collection('branch_orders').doc('units-order').get())
          .data()!['pm_change_reason'],
      'Unit correction',
    );
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove item from this branch'));
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save reason'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a reason.'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), 'Not needed');
    await tester.tap(find.text('Save reason'));
    await tester.pumpAndSettle();
    final removed = (await db.collection('order_items').doc('units-line').get())
        .data()!;
    expect(removed['approved_qty'], 0);
    expect(removed['rejection_reason'], 'Not needed');
  });

  testWidgets('Pasar dashboard remains usable on a narrow phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final now = DateTime.now();
    final date =
        '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    await db.collection('branches').doc('b1').set({
      'name': 'Long branch name',
      'active': true,
    });
    await db.collection('branch_orders').doc('mobile-pasar').set({
      'date': date,
      'status': 'pending',
      'destination': 'Pasar',
      'branch_id': 'b1',
      'supervisor_id': 'sv',
      'revision': 0,
    });
    await db.collection('order_items').doc('mobile-pasar-line').set({
      'branch_order_id': 'mobile-pasar',
      'branch_id': 'b1',
      'item_name': 'Sawi',
      'supplier': 'Pasar',
      'pasar_supplier': 'Outside Supplier',
      'unit_type': 'kg',
      'requested_qty': 2,
      'approved_qty': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pasar'), findsOneWidget);
    expect(find.text('Balaji'), findsOneWidget);
    expect(find.text('Admin Store'), findsOneWidget);
    expect(find.text('Outside Supplier'), findsOneWidget);
    expect(
      tester
          .widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>))
          .selected,
      {'Pasar'},
    );
    await tester.tap(find.text('Admin Store'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>))
          .selected,
      {'Admin Store'},
    );
    expect(tester.takeException(), isNull);
  });
  testWidgets(
    'PM destination tabs isolate new orders and retain older mixed orders',
    (tester) async {
      tester.view.physicalSize = const Size(1000, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await db.collection('branch_orders').doc('balaji-only').set({
        'date': date,
        'status': 'pending',
        'branch_id': 'b1',
        'destination': 'Balaji',
      });
      await db.collection('branch_orders').doc('admin-only').set({
        'date': date,
        'status': 'pending',
        'branch_id': 'b1',
        'destination': 'Admin Store',
      });
      await db.collection('branch_orders').doc('legacy-combined').set({
        'date': date,
        'status': 'pending',
        'branch_id': 'b1',
      });
      await db.collection('order_items').doc('legacy-balaji').set({
        'branch_order_id': 'legacy-combined',
        'supplier': 'Balaji',
      });
      await db.collection('order_items').doc('legacy-admin').set({
        'branch_order_id': 'legacy-combined',
        'supplier': 'Admin Store',
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: OperationsDashboard(user: pm, auth: _StubAuth(), database: db),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Balaji'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-balaji-only')), findsOneWidget);
      expect(find.byKey(const Key('order-row-admin-only')), findsNothing);
      expect(
        find.byKey(const Key('order-row-legacy-combined')),
        findsOneWidget,
      );
      await tester.tap(find.text('Admin Store'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-admin-only')), findsOneWidget);
      expect(find.byKey(const Key('order-row-balaji-only')), findsNothing);
      expect(
        find.byKey(const Key('order-row-legacy-combined')),
        findsOneWidget,
      );
    },
  );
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
      await expectLater(
        service.confirmShift(sv, '2026-09-19', 1, {}),
        throwsStateError,
      );
      for (var i = 0; i < 3; i++) {
        final name = ['Morning', 'Afternoon', 'Night'][i];
        await service.confirmShift(
          sv,
          '2026-09-19',
          i,
          (payload['shifts'] as Map<String, dynamic>)[name]
              as Map<String, dynamic>,
        );
        final draft = await service.loadDraft(sv, '2026-09-19');
        expect(draft!['stage'], i + 1);
      }
      final id = await service.save(sv, payload);
      expect(id, 'b1_2026-09-19');
      expect(
        (await service.loadDraft(sv, '2026-09-19'))!['status'],
        'submitted',
      );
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
      expect(book.tables.keys.toList(), [
        'All Items',
        'Pasar',
        'Balaji',
        'Admin Store',
      ]);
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
    expect(items.where((item) => item.supplier == 'Pasar').length, 90);
    expect(
      items.singleWhere((item) => item.name == 'Kaya').supplier,
      'Admin Store',
    );
  });
  test('Pasar supplier catalog matches all PDF names and units', () {
    final items = ItemService.starterItems()
        .where((item) => item.supplier == 'Pasar')
        .toList();
    final expected = pasarSupplierItems.values.expand((names) => names).toSet();
    expect(items.map((item) => item.name).toSet(), expected);
    expect(items.length, expected.length);
    expect(
      items.every(
        (item) => item.pasarSupplier == pasarSupplierForName(item.name),
      ),
      isTrue,
    );
    expect(items.singleWhere((item) => item.name == 'Daun Kunyit').unit, 'g');
    expect(
      items.singleWhere((item) => item.name == 'Orange - Biji').unit,
      'biji',
    );
    expect(
      items.singleWhere((item) => item.name == 'Orange - Kotak').unit,
      'kotak',
    );
  });
  test(
    'Pasar sync refuses to overwrite an item belonging to another supplier',
    () async {
      await db.collection('items').doc('item_pasar_sawi').set({
        'name': 'Other item',
        'supplier': 'Balaji',
        'active': true,
      });
      await expectLater(ItemService(db).syncPasarCatalog(), throwsStateError);
      expect(
        (await db.collection('items').doc('item_pasar_sawi').get())
            .data()!['supplier'],
        'Balaji',
      );
      expect((await db.collection('items').get()).docs.length, 1);
    },
  );
  test(
    'Pasar sync deactivates extras without changing other suppliers or orders',
    () async {
      await db.collection('items').doc('extra-yam').set({
        'name': 'Yam',
        'unit_type': 'kg',
        'supplier': 'Pasar',
        'active': true,
      });
      await db.collection('items').doc('other').set({
        'name': 'Yam',
        'unit_type': 'box',
        'supplier': 'Admin Store',
        'active': true,
      });
      await db.collection('items').doc('custom-sawi').set({
        'name': 'Sawi',
        'unit_type': 'kg',
        'supplier': 'Pasar',
        'active': true,
      });
      await db.collection('order_items').doc('past').set({
        'item_name': 'Yam',
        'supplier': 'Pasar',
        'unit_type': 'kg',
      });
      final service = ItemService(db);
      final removed = await service.syncPasarCatalog();
      expect(removed, contains((name: 'Yam', unit: 'kg')));
      expect(
        (await db.collection('items').doc('extra-yam').get()).data()!['active'],
        false,
      );
      expect(
        (await db.collection('items').doc('other').get()).data()!['active'],
        true,
      );
      expect(
        (await db.collection('order_items').doc('past').get())
            .data()!['item_name'],
        'Yam',
      );
      expect(
        (await db.collection('items').doc('custom-sawi').get())
            .data()!['pasar_supplier'],
        'Outside Supplier',
      );
      await db.collection('items').doc('custom-sawi').update({
        'pasar_supplier': 'CTG',
      });
      expect(await service.syncPasarCatalog(), isEmpty);
      expect(
        (await db.collection('items').doc('custom-sawi').get())
            .data()!['pasar_supplier'],
        'CTG',
      );
    },
  );
  testWidgets(
    'PM supplier review uses assigned driver branch quantities and edits an order',
    (tester) async {
      tester.view.physicalSize = const Size(800, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      for (var i = 1; i <= 2; i++) {
        await db.collection('branches').doc('branch$i').set({
          'name': 'Branch $i',
        });
        await db.collection('branch_orders').doc('assigned$i').set({
          'date': date,
          'status': 'assigned',
          'driver_id': 'driver',
          'branch_id': 'branch$i',
          'revision': 0,
          'note': 'Keep note',
        });
        await db.collection('order_items').doc('line$i').set({
          'branch_order_id': 'assigned$i',
          'branch_id': 'branch$i',
          'item_name': 'Sawi',
          'supplier': 'Pasar',
          'pasar_supplier': 'Outside Supplier',
          'unit_type': 'kg',
          'approved_qty': i,
        });
      }
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: PasarPurchaseReviewScreen(database: db, user: pm),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Outside Supplier'), findsOneWidget);
      expect(find.text('3 kg'), findsOneWidget);
      expect(find.text('Branch 1'), findsOneWidget);
      expect(find.text('Branch 2'), findsOneWidget);
      await tester.tap(find.byTooltip('Edit quantity').first);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Enter a valid quantity and a reason.'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, 'Stock adjustment');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        (await db.collection('order_items').doc('line1').get())
            .data()!['approved_qty'],
        4,
      );
      expect(
        (await db.collection('branch_orders').doc('assigned1').get())
            .data()!['note'],
        'Keep note',
      );
      final adjusted =
          (await db.collection('branch_orders').doc('assigned1').get()).data()!;
      expect(adjusted['pm_change_reason'], 'Stock adjustment');
      expect(adjusted['pm_adjusted_at'], isNotNull);
      final audit = await db
          .collection('branch_orders')
          .doc('assigned1')
          .collection('events')
          .get();
      expect(audit.docs.single.data()['change_reason'], 'Stock adjustment');
      expect(audit.docs.single.data()['at'], isNotNull);
      await tester.pumpAndSettle();
      expect(find.text('6 kg'), findsOneWidget);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: DriverOperationsScreen(
            user: driver,
            onLogout: () async {},
            database: db,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Outside Supplier'), findsOneWidget);
      expect(find.text('6 kg'), findsOneWidget);
      expect(find.text('01'), findsOneWidget);
      expect(find.text('02'), findsOneWidget);
      tester.view.physicalSize = const Size(320, 800);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'Balaji register imports 107 items idempotently without touching other shops',
    () async {
      expect(balajiRegister, hasLength(107));
      expect(balajiRegister.map((i) => i.code).toSet(), hasLength(107));
      expect(
        balajiRegister.every((i) => MeasurementUnits.values.contains(i.unit)),
        isTrue,
      );
      await db.collection('items').doc('other').set({
        'name': balajiRegister.first.name,
        'supplier': 'Admin Store',
        'unit_type': 'box',
        'active': true,
      });
      final service = ItemService(db);
      final first = await service.importBalajiRegister();
      expect(first.created, 107);
      expect(first.matched, 0);
      final entry =
          (await db
                  .collection('items')
                  .doc('balaji_register_${balajiRegister.first.code}')
                  .get())
              .data()!;
      expect(entry['item_code'], balajiRegister.first.code);
      expect(entry['unit_type'], balajiRegister.first.unit);
      expect(entry['supplier'], 'Balaji');
      expect(
        (await db.collection('items').doc('other').get()).data()!['supplier'],
        'Admin Store',
      );
      final second = await service.importBalajiRegister();
      expect(second.created, 0);
      expect(second.matched, 107);
      await service.seedMasterData();
      expect(
        (await db
                .collection('items')
                .doc('balaji_register_${balajiRegister.first.code}')
                .get())
            .data()!['supplier'],
        'Balaji',
      );
    },
  );
  test(
    'Balaji register aborts conflicting matches without partial writes',
    () async {
      final item = balajiRegister.last;
      await db.collection('items').doc('conflict').set({
        'supplier': 'Balaji',
        'name': item.name,
        'unit_type': 'wrong',
        'category': item.category,
        'active': true,
      });
      await expectLater(
        ItemService(db).importBalajiRegister(),
        throwsStateError,
      );
      expect((await db.collection('items').get()).docs, hasLength(1));
    },
  );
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
