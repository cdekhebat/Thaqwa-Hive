import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/page_restore_observer.dart';
import '../../models/app_user.dart';
import '../../models/cart_line.dart';
import '../../models/daily_transaction.dart';
import '../../models/item.dart';
import '../../modules/item_import/item_import_spreadsheet.dart';
import '../../services/daily_transaction_service.dart';
import '../../services/item_service.dart';
import '../../services/order_service.dart';
import '../notifications/notification_center_screen.dart';
import '../orders/item_import_screen.dart';
import '../orders/monthly_review_screen.dart';
import '../orders/order_workspace_screen.dart';
import '../orders/pasar_catalog_screen.dart';
import '../orders/pm_order_list_screen.dart';
import '../orders/purchase_summary_screen.dart';
import '../supervisor/daily_transaction_history_screen.dart';
import '../supervisor/daily_transaction_screen.dart';
import '../supervisor/daily_transaction_submitted_screen.dart';
import '../supervisor/order_history_screen.dart';
import '../supervisor/order_submitted_screen.dart';
import '../supervisor/supervisor_order_screen.dart';

class PageRestorer extends StatefulWidget {
  const PageRestorer({
    super.key,
    required this.user,
    required this.child,
    this.database,
    this.observer,
  });
  final AppUser user;
  final Widget child;
  final FirebaseFirestore? database;
  final PageRestoreObserver? observer;
  @override
  State<PageRestorer> createState() => _PageRestorerState();
}

class _PageRestorerState extends State<PageRestorer> {
  @override
  void initState() {
    super.initState();
    final role = widget.user.role;
    if (!['SV', 'PM'].contains(role)) return;
    final saved = (widget.observer ?? pageRestoreObserver).activate(
      widget.user.uid,
      role,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final navigator = Navigator.of(context);
      for (final entry in saved) {
        final page = _page(entry);
        if (page == null) break;
        final values = <String, String>{
          for (final e in entry.entries)
            if (e.key != 'page' && e.value is String) e.key: e.value as String,
        };
        navigator.push(
          MaterialPageRoute<void>(
            settings: rememberedPage(entry['page'] as String, values),
            builder: (_) => page,
          ),
        );
      }
    });
  }

  Widget? _page(Map<String, dynamic> entry) {
    final user = widget.user;
    final db = widget.database ?? FirebaseFirestore.instance;
    final page = entry['page'];
    if (page == 'notifications') {
      return NotificationCenterScreen(user: user, database: db);
    }
    if (page == 'order' &&
        entry['id'] is String &&
        (entry['id'] as String).isNotEmpty) {
      return OrderWorkspaceScreen(
        user: user,
        orderId: entry['id'] as String,
        database: db,
        supplierFilter: entry['supplier'] is String
            ? entry['supplier'] as String
            : null,
      );
    }
    if (user.role == 'SV') {
      switch (page) {
        case 'sv_orders':
          return OrderHistoryScreen(user: user, orderService: OrderService(db));
        case 'sv_new_order':
          return SupervisorOrderScreen(
            user: user,
            itemService: ItemService(db),
            orderService: OrderService(db),
          );
        case 'sv_daily_form':
          return DailyTransactionScreen(
            user: user,
            service: DailyTransactionService(db),
          );
        case 'sv_daily_history':
          return DailyTransactionHistoryScreen(
            user: user,
            service: DailyTransactionService(db),
          );
        case 'sv_daily_review':
          if (entry['id'] is String && (entry['id'] as String).isNotEmpty) {
            return _RestoredDaily(
              user: user,
              id: entry['id'] as String,
              db: db,
            );
          }
        case 'sv_submitted':
          if (entry['id'] is String && (entry['id'] as String).isNotEmpty) {
            return _RestoredSubmission(
              user: user,
              id: entry['id'] as String,
              db: db,
            );
          }
      }
    }
    if (user.role == 'PM') {
      switch (page) {
        case 'pm_history_report':
          return MonthlyReviewScreen(database: db, userId: user.uid);
        case 'pm_order_list':
          return PmOrderListScreen(user: user, database: db);
        case 'pm_pasar_catalog':
          return PasarCatalogScreen(database: db);
        case 'pm_purchase_totals':
          return const PurchaseSummaryScreen();
        case 'pm_import':
          final targets = ItemImportTarget.values.where(
            (target) => target.name == entry['target'],
          );
          if (targets.isNotEmpty) {
            return ItemImportScreen(target: targets.first, database: db);
          }
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _RestoredDaily extends StatelessWidget {
  const _RestoredDaily({
    required this.user,
    required this.id,
    required this.db,
  });
  final AppUser user;
  final String id;
  final FirebaseFirestore db;
  @override
  Widget build(BuildContext context) =>
      FutureBuilder<DocumentSnapshot<Map<String, dynamic>>>(
        future: db.collection('daily_transactions').doc(id).get(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const _RestoreMessage('Unable to load this daily report.');
          }
          if (!snapshot.hasData) {
            return const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          }
          final data = snapshot.data!.data();
          if (data == null || data['branch_id'] != user.branchId) {
            return const _RestoreMessage('This daily report is unavailable.');
          }
          return DailyTransactionSubmittedScreen(
            transaction: DailyTransaction.fromMap(id, data),
          );
        },
      );
}

class _RestoredSubmission extends StatelessWidget {
  const _RestoredSubmission({
    required this.user,
    required this.id,
    required this.db,
  });
  final AppUser user;
  final String id;
  final FirebaseFirestore db;
  @override
  Widget build(
    BuildContext context,
  ) => FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
    future: db
        .collection('order_items')
        .where('submission_id', isEqualTo: id)
        .where('branch_id', isEqualTo: user.branchId)
        .get(),
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return const _RestoreMessage('Unable to load this submitted order.');
      }
      if (!snapshot.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      final lines = snapshot.data!.docs.map((doc) {
        final data = doc.data();
        return CartLine(
          item: Item(
            id: '${data['item_id'] ?? doc.id}',
            name: '${data['item_name'] ?? 'Item'}',
            category: '${data['category'] ?? ''}',
            unit: '${data['unit_type'] ?? ''}',
            supplier: '${data['supplier'] ?? ''}',
          ),
          qty: (data['requested_qty'] as num? ?? 0).toDouble(),
        );
      }).toList();
      if (lines.isEmpty) {
        return const _RestoreMessage('This submitted order is unavailable.');
      }
      return OrderSubmittedScreen(orderId: id, lines: lines);
    },
  );
}

class _RestoreMessage extends StatelessWidget {
  const _RestoreMessage(this.message);
  final String message;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: Center(child: Text(message)),
  );
}
