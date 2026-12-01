import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/page_restore_observer.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/home/page_restorer.dart';
import 'package:thaqwa_hive/screens/orders/monthly_review_screen.dart';
import 'package:thaqwa_hive/screens/supervisor/daily_transaction_history_screen.dart';

void main() {
  const pm = AppUser(
    uid: 'pm1',
    email: 'p@example.test',
    name: 'PM',
    role: 'PM',
    branchId: '',
    driverCode: '',
  );
  const sv = AppUser(
    uid: 'sv1',
    email: 's@example.test',
    name: 'SV',
    role: 'SV',
    branchId: 'b1',
    driverCode: '',
  );
  final store = <String, String>{};
  PageRestoreObserver observer() => PageRestoreObserver(
    read: (key) => store[key],
    write: (key, value) => store[key] = value,
    clear: store.remove,
  );
  setUp(store.clear);

  testWidgets('report restores filters and reruns the last search per user', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final db = FakeFirebaseFirestore();
    final now = DateTime.now();
    final day = '${now.year}-${now.month.toString().padLeft(2, '0')}-05';
    await db.collection('branches').doc('b1').set({'name': 'Branch 1'});
    await db.collection('branch_orders').doc('o1').set({
      'branch_id': 'b1',
      'date': day,
      'status': 'completed',
    });
    await db.collection('order_items').doc('i1').set({
      'branch_order_id': 'o1',
      'supplier': 'Pasar',
      'item_name': 'Onion',
      'unit_type': 'kg',
      'delivered_qty': 2,
    });
    Widget report(String user) => MaterialApp(
      home: MonthlyReviewScreen(
        database: db,
        userId: user,
        readSession: (key) => store[key],
        writeSession: (key, value) => store[key] = value,
      ),
    );
    await tester.pumpWidget(report('pm1'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Search'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pasar'));
    await tester.pumpAndSettle();
    expect(find.text('Onion'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await db.collection('order_items').doc('i1').update({'delivered_qty': 4});
    await tester.pumpWidget(report('pm1'));
    await tester.pumpAndSettle();
    expect(find.text('Onion'), findsOneWidget);
    expect(find.text('4 kg'), findsWidgets);
    expect(
      tester
          .widget<SegmentedButton<String>>(
            find.byType(SegmentedButton<String>).last,
          )
          .selected,
      {'Pasar'},
    );
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(report('another'));
    await tester.pumpAndSettle();
    expect(find.text('Choose filters and search.'), findsOneWidget);
  });

  testWidgets('PM report is restored after a refresh and back returns home', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final first = observer();
    Widget app(PageRestoreObserver nav) => MaterialApp(
      navigatorObservers: [nav],
      home: PageRestorer(
        user: pm,
        database: db,
        observer: nav,
        child: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  settings: rememberedPage('pm_history_report'),
                  builder: (_) => MonthlyReviewScreen(database: db),
                ),
              ),
              child: const Text('Open report'),
            ),
          ),
        ),
      ),
    );
    await tester.pumpWidget(app(first));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open report'));
    await tester.pumpAndSettle();
    expect(find.text('Order History Report'), findsOneWidget);
    final saved = Map<String, String>.from(store);
    await tester.pumpWidget(const SizedBox());
    store.addAll(saved);
    await tester.pumpWidget(app(observer()));
    await tester.pumpAndSettle();
    expect(find.text('Order History Report'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Open report'), findsOneWidget);
    expect(observer().activate(pm.uid, pm.role), isEmpty);
  });

  testWidgets('SV history restores without using another account pages', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    final pmObserver = observer();
    pmObserver.activate(pm.uid, pm.role);
    final pmRoute = MaterialPageRoute<void>(
      settings: rememberedPage('pm_history_report'),
      builder: (_) => const SizedBox(),
    );
    pmObserver.didPush(pmRoute, null);
    final svObserver = observer();
    svObserver.activate(sv.uid, sv.role);
    final svRoute = MaterialPageRoute<void>(
      settings: rememberedPage('sv_daily_history'),
      builder: (_) => const SizedBox(),
    );
    svObserver.didPush(svRoute, null);
    final nav = observer();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [nav],
        home: PageRestorer(
          user: sv,
          database: db,
          observer: nav,
          child: const Scaffold(body: Text('SV home')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DailyTransactionHistoryScreen), findsOneWidget);
    expect(find.text('Order History Report'), findsNothing);
  });
  testWidgets('SV daily review restores its saved document and back stack', (
    tester,
  ) async {
    final db = FakeFirebaseFirestore();
    await db.collection('daily_transactions').doc('daily1').set({
      'branch_id': 'b1',
      'date': '2026-12-01',
      'total_sales': 42,
    });
    final prior = observer();
    prior.activate(sv.uid, sv.role);
    prior.didPush(
      MaterialPageRoute<void>(
        settings: rememberedPage('sv_daily_history'),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    prior.didPush(
      MaterialPageRoute<void>(
        settings: rememberedPage('sv_daily_review', {'id': 'daily1'}),
        builder: (_) => const SizedBox(),
      ),
      null,
    );
    final nav = observer();
    await tester.pumpWidget(
      MaterialApp(
        navigatorObservers: [nav],
        home: PageRestorer(
          user: sv,
          database: db,
          observer: nav,
          child: const Scaffold(body: Text('SV home')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Daily Review'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(DailyTransactionHistoryScreen), findsOneWidget);
  });
}
