import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:thaqwa_hive/models/branch_order.dart';
import 'package:thaqwa_hive/models/history_page.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/supervisor/order_history_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/daily_transaction_history_screen.dart';
import 'package:thaqwa_hive/services/order_service.dart';
import 'package:thaqwa_hive/services/daily_transaction_service.dart';

const sv = AppUser(
  uid: 'sv',
  email: 'sv@example.test',
  name: 'SV',
  role: 'SV',
  branchId: 'b1',
  driverCode: '',
);

class _FailingSecondPage extends OrderService {
  _FailingSecondPage(super.db);
  bool fail = true;
  @override
  Future<HistoryPage<BranchOrder>> branchOrderPage(
    String branchId, {
    DocumentSnapshot<Map<String, dynamic>>? after,
    int pageSize = 50,
    String? date,
  }) {
    if (after != null && fail) {
      fail = false;
      throw FirebaseException(plugin: 'cloud_firestore', code: 'unavailable');
    }
    return super.branchOrderPage(
      branchId,
      after: after,
      pageSize: pageSize,
      date: date,
    );
  }
}

void main() {
  testWidgets(
    'order history defaults to today and changes date without hiding older matching orders',
    (tester) async {
      tester.view.physicalSize = const Size(320, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final db = FakeFirebaseFirestore();
      final now = DateTime.now();
      final chosen = DateTime(now.year, now.month, now.day == 1 ? 2 : 1);
      String key(DateTime d) =>
          '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
      await db.collection('branch_orders').doc('today').set({
        'branch_id': 'b1',
        'date': key(now),
        'status': 'pending',
      });
      for (var i = 0; i < 55; i++) {
        await db.collection('branch_orders').doc('older$i').set({
          'branch_id': 'b1',
          'date': key(chosen),
          'status': 'verified',
        });
      }
      await db.collection('branch_orders').doc('other').set({
        'branch_id': 'b2',
        'date': key(now),
        'status': 'pending',
      });
      await tester.pumpWidget(
        MaterialApp(
          home: OrderHistoryScreen(user: sv, orderService: OrderService(db)),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Today ·'), findsOneWidget);
      expect(find.byKey(const Key('order-row-today')), findsOneWidget);
      expect(find.byKey(const Key('order-row-other')), findsNothing);
      await tester.tap(find.textContaining('Today ·'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('${chosen.day}').last);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(find.text(key(chosen)).first, findsOneWidget);
      expect(find.byKey(const Key('order-row-today')), findsNothing);
      expect(
        find.textContaining('Status filters cover loaded orders'),
        findsOneWidget,
      );
      final vertical = find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;
      await tester.scrollUntilVisible(
        find.text('Load more orders'),
        500,
        scrollable: vertical,
      );
      await tester.tap(find.text('Load more orders'));
      await tester.pumpAndSettle();
      expect(find.text('Load more orders'), findsNothing);
      await tester.tap(find.text('All dates'));
      await tester.pumpAndSettle();
      expect(find.text('Choose date'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
  test(
    'history pages cover same-date records without duplicates or other branches',
    () async {
      final db = FakeFirebaseFirestore();
      for (var i = 0; i < 110; i++) {
        final id = i.toString().padLeft(3, '0');
        await db.collection('branch_orders').doc(id).set({
          'branch_id': 'b1',
          'date': '2026-10-01',
          'status': 'pending',
        });
        await db.collection('daily_transactions').doc(id).set({
          'branch_id': 'b1',
          'date': '2026-10-01',
        });
      }
      await db.collection('branch_orders').doc('other').set({
        'branch_id': 'b2',
        'date': '2026-10-02',
        'status': 'pending',
      });
      final orders = OrderService(db);
      final first = await orders.branchOrderPage('b1');
      final second = await orders.branchOrderPage('b1', after: first.cursor);
      final last = await orders.branchOrderPage('b1', after: second.cursor);
      expect(
        [first.items.length, second.items.length, last.items.length],
        [50, 50, 10],
      );
      expect(
        {
          for (final o in [...first.items, ...second.items, ...last.items])
            o.id,
        }.length,
        110,
      );
      expect(
        [first.hasMore, second.hasMore, last.hasMore],
        [true, true, false],
      );
      final daily = DailyTransactionService(db);
      final p1 = await daily.branchTransactionPage('b1');
      final p2 = await daily.branchTransactionPage('b1', after: p1.cursor);
      final p3 = await daily.branchTransactionPage('b1', after: p2.cursor);
      expect(
        {
          for (final d in [...p1.items, ...p2.items, ...p3.items]) d.id,
        }.length,
        110,
      );
      expect(p3.hasMore, isFalse);
    },
  );
  testWidgets('SV can load older orders and find undated legacy records', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < 51; i++) {
      await db.collection('branch_orders').doc('o$i').set({
        'branch_id': 'b1',
        'date': '2026-10-01',
        'status': 'pending',
      });
    }
    await db.collection('branch_orders').doc('undated').set({
      'branch_id': 'b1',
      'status': 'pending',
    });
    await tester.pumpWidget(
      MaterialApp(
        home: OrderHistoryScreen(user: sv, orderService: OrderService(db)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('All dates'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('Status filters cover loaded orders'),
      findsOneWidget,
    );
    final vertical = find
        .byWidgetPredicate(
          (widget) =>
              widget is Scrollable &&
              widget.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Load older orders'),
      500,
      scrollable: vertical,
    );
    await tester.ensureVisible(find.text('Load older orders'));
    await tester.tap(find.text('Load older orders'));
    await tester.pumpAndSettle();
    expect(find.text('Load older orders'), findsNothing);
    await tester.tap(find.byTooltip('History options'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('All records, including undated'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('No date'),
      500,
      scrollable: vertical,
    );
    expect(find.text('No date'), findsOneWidget);
  });
  testWidgets('SV can load older daily reports', (tester) async {
    tester.view.physicalSize = const Size(320, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < 51; i++) {
      await db.collection('daily_transactions').doc('d$i').set({
        'branch_id': 'b1',
        'date': '2026-10-01',
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        home: DailyTransactionHistoryScreen(
          user: sv,
          service: DailyTransactionService(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Load older reports'), 500);
    await tester.tap(find.text('Load older reports'));
    await tester.pumpAndSettle();
    expect(find.text('Load older reports'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed older page keeps the loaded orders and can retry', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    for (var i = 0; i < 51; i++) {
      await db.collection('branch_orders').doc('o$i').set({
        'branch_id': 'b1',
        'date': '2026-10-01',
        'status': 'pending',
      });
    }
    await tester.pumpWidget(
      MaterialApp(
        home: OrderHistoryScreen(
          user: sv,
          orderService: _FailingSecondPage(db),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('All dates'));
    await tester.pumpAndSettle();
    final vertical = find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first;
    await tester.scrollUntilVisible(
      find.text('Load older orders'),
      500,
      scrollable: vertical,
    );
    await tester.ensureVisible(find.text('Load older orders'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load older orders'));
    await tester.pumpAndSettle();
    expect(find.textContaining('temporarily unavailable'), findsOneWidget);
    expect(find.text('Load older orders'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Load older orders'));
    await tester.pumpAndSettle();
    expect(find.text('Load older orders'), findsNothing);
  });

  testWidgets(
    'returning from an order refreshes its status without reloading the list',
    (tester) async {
      final db = FakeFirebaseFirestore();
      await db.collection('branches').doc('b1').set({'name': 'Balakong'});
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'date': '2026-10-01',
        'status': 'pending',
        'revision': 0,
      });
      await tester.pumpWidget(
        MaterialApp(
          home: OrderHistoryScreen(user: sv, orderService: OrderService(db)),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('All dates'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('order-row-o')));
      await tester.pumpAndSettle();
      await db.collection('branch_orders').doc('o').update({
        'status': 'verified',
        'revision': 1,
      });
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Verified'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('order-row-o')), findsOneWidget);
    },
  );
}
