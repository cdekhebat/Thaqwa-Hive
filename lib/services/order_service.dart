import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/branch_order.dart';
import '../models/history_page.dart';
import '../models/cart_line.dart';
import '../models/order_item_line.dart';
import 'workflow_service.dart';

class OrderService {
  OrderService(this._db);

  final FirebaseFirestore _db;
  FirebaseFirestore get database => _db;
  String newOrderId() => _db.collection('branch_orders').doc().id;

  Future<BranchOrder?> branchOrder(String branchId, String orderId) async {
    final doc = await _db.collection('branch_orders').doc(orderId).get();
    final data = doc.data();
    if (data == null || data['branch_id'] != branchId) return null;
    return BranchOrder.fromMap(doc.id, data);
  }

  Stream<List<BranchOrder>> verifiedBranchOrders(String branchId) => _db
      .collection('branch_orders')
      .where('branch_id', isEqualTo: branchId)
      .where('status', isEqualTo: 'verified')
      .snapshots()
      .map(
        (snapshot) => snapshot.docs
            .map((doc) => BranchOrder.fromMap(doc.id, doc.data()))
            .toList(),
      );

  Future<HistoryPage<BranchOrder>> branchOrderPage(
    String branchId, {
    DocumentSnapshot<Map<String, dynamic>>? after,
    int pageSize = 50,
    String? date,
  }) async {
    Query<Map<String, dynamic>> query = _db
        .collection('branch_orders')
        .where('branch_id', isEqualTo: branchId);
    if (date != null) query = query.where('date', isEqualTo: date);
    query = query.orderBy('date', descending: true);
    if (after != null) query = query.startAfterDocument(after);
    final docs = (await query.limit(pageSize + 1).get()).docs;
    final page = docs.take(pageSize).toList();
    return HistoryPage(
      items: page
          .map((doc) => BranchOrder.fromMap(doc.id, doc.data()))
          .toList(),
      cursor: page.isEmpty ? after : page.last,
      hasMore: docs.length > pageSize,
    );
  }

  Stream<List<BranchOrder>> branchOrders(String branchId) {
    return _db
        .collection('branch_orders')
        .where('branch_id', isEqualTo: branchId)
        .snapshots()
        .map((snapshot) {
          final orders = snapshot.docs
              .map((doc) => BranchOrder.fromMap(doc.id, doc.data()))
              .toList();
          orders.sort((a, b) => b.date.compareTo(a.date));
          return orders;
        });
  }

  Stream<List<BranchOrder>> allBranchOrders() {
    return _db.collection('branch_orders').snapshots().map((snapshot) {
      final orders = snapshot.docs
          .map((doc) => BranchOrder.fromMap(doc.id, doc.data()))
          .toList();
      orders.sort((a, b) {
        final byDate = b.date.compareTo(a.date);
        return byDate != 0 ? byDate : a.branchId.compareTo(b.branchId);
      });
      return orders;
    });
  }

  Stream<List<OrderItemLine>> orderItems({
    required String orderId,
    required String branchId,
  }) {
    return _db
        .collection('order_items')
        .where('branch_order_id', isEqualTo: orderId)
        .where('branch_id', isEqualTo: branchId)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => OrderItemLine.fromMap(doc.id, doc.data()))
              .toList();
          items.sort((a, b) {
            final bySupplier = a.supplier.compareTo(b.supplier);
            if (bySupplier != 0) return bySupplier;
            final byCategory = a.category.compareTo(b.category);
            if (byCategory != 0) return byCategory;
            return a.itemName.compareTo(b.itemName);
          });
          return items;
        });
  }

  Future<void> updatePendingOrderItemQty({
    required AppUser user,
    required BranchOrder order,
    required OrderItemLine item,
    required double qty,
  }) {
    if (order.status.toLowerCase() != 'pending') {
      throw StateError('This order has already been verified.');
    }
    if (order.branchId != user.branchId) {
      throw StateError('This order belongs to another branch.');
    }
    if (!qty.isFinite || qty < 0) {
      throw ArgumentError('Quantity must be zero or greater.');
    }
    return _updateWithRevision(user, order, item, qty);
  }

  Future<void> _updateWithRevision(
    AppUser user,
    BranchOrder order,
    OrderItemLine item,
    double qty,
  ) async {
    final current = await _db
        .collection('branch_orders')
        .doc(order.id)
        .get(const GetOptions(source: Source.server));
    await WorkflowService(_db).save(
      user: user,
      orderId: order.id,
      revision: (current.data()?['revision'] as num? ?? 0).toInt(),
      action: 'edit',
      quantities: {item.id: qty},
    );
  }

  Future<String> submitSupervisorOrder(
    AppUser user,
    List<CartLine> lines, {
    String? requestId,
  }) async {
    if (lines.isEmpty ||
        lines.length > 200 ||
        lines.any((line) => !line.qty.isFinite || line.qty <= 0)) {
      throw StateError(
        'Choose between 1 and 200 items with positive quantities.',
      );
    }
    final orderRef = _db.collection('branch_orders').doc(requestId);
    final destinations = <String, List<CartLine>>{};
    for (final line in lines) {
      destinations.putIfAbsent(line.item.supplier, () => []).add(line);
    }
    const order = ['Pasar', 'Balaji', 'Admin Store'];
    final keys = destinations.keys.toList()
      ..sort((a, b) {
        final ia = order.indexOf(a), ib = order.indexOf(b);
        return (ia < 0 ? order.length : ia).compareTo(
          ib < 0 ? order.length : ib,
        );
      });
    final refs = <String, DocumentReference<Map<String, dynamic>>>{};
    for (var i = 0; i < keys.length; i++) {
      refs[keys[i]] = i == 0
          ? orderRef
          : _db
                .collection('branch_orders')
                .doc('${orderRef.id}__${keys[i].replaceAll(' ', '_')}');
    }
    final sortedLines = [...lines]
      ..sort((a, b) => a.item.id.compareTo(b.item.id));
    if (sortedLines.map((line) => line.item.id).toSet().length !=
        lines.length) {
      throw StateError('The cart contains a duplicate item.');
    }
    final fingerprint = jsonEncode([
      for (final line in sortedLines)
        [line.item.id, line.item.supplier, line.qty],
    ]);
    final submission = _db.collection('order_submissions').doc(orderRef.id);
    await _db.runTransaction((tx) async {
      final current = await tx.get(submission);
      if (current.exists) {
        if (current.data()?['fingerprint'] != fingerprint ||
            current.data()?['supervisor_id'] != user.uid) {
          throw StateError(
            'The cart changed after an interrupted submission. Start a new order.',
          );
        }
        return;
      }
      tx.set(submission, {
        'branch_id': user.branchId,
        'supervisor_id': user.uid,
        'status': 'preparing',
        'fingerprint': fingerprint,
        'root_destination': keys.first,
        'date': DateTime.now().toIso8601String().substring(0, 10),
        'created_at': FieldValue.serverTimestamp(),
      });
    });
    final currentSubmission = await submission.get();
    if (currentSubmission.data()?['status'] == 'submitted') return orderRef.id;
    // A rules evaluation may read at most 20 documents per atomic commit.
    for (var start = 0; start < sortedLines.length; start += 8) {
      final chunk = sortedLines.skip(start).take(8).toList();
      await _db.runTransaction((tx) async {
        final staged = <String, DocumentSnapshot<Map<String, dynamic>>>{};
        final catalog = <String, Map<String, dynamic>>{};
        for (final line in chunk) {
          final lineRef = _db
              .collection('order_items')
              .doc('${orderRef.id}__${line.item.id}');
          staged[line.item.id] = await tx.get(lineRef);
          final item = await tx.get(_db.collection('items').doc(line.item.id));
          if (item.data()?['active'] != true ||
              item.data()?['supplier'] != line.item.supplier) {
            throw StateError(
              '${line.item.name} is no longer available. Start a new order.',
            );
          }
          final data = item.data()!;
          if (data['supplier'] == 'Pasar' &&
              (data['pasar_supplier'] is! String ||
                  (data['pasar_supplier'] as String).trim().isEmpty)) {
            throw StateError('${line.item.name} needs a Pasar supplier.');
          }
          catalog[line.item.id] = data;
        }
        for (final line in chunk) {
          if (staged[line.item.id]!.exists) continue;
          final item = line.item;
          tx.set(staged[item.id]!.reference, {
            'submission_id': orderRef.id,
            'branch_order_id': refs[item.supplier]!.id,
            'branch_id': user.branchId,
            'item_id': item.id,
            'item_name': item.name,
            'category': item.category,
            'unit_type': item.unit,
            'supplier': item.supplier,
            if (item.supplier == 'Pasar')
              'pasar_supplier': catalog[item.id]!['pasar_supplier'],
            if (catalog[item.id]!['admin_store_section'] != null)
              'admin_store_section': catalog[item.id]!['admin_store_section'],
            'requested_qty': line.qty,
            'approved_qty': 0,
            'collected_qty': 0,
            'delivered_qty': 0,
            'purchase_confirmed': false,
            'delivery_confirmed': false,
            'status': 'pending',
          });
        }
      });
    }
    await _db.runTransaction((tx) async {
      final draft = await tx.get(submission);
      if (draft.data()?['status'] == 'submitted') return;
      if (draft.data()?['status'] != 'preparing' ||
          draft.data()?['fingerprint'] != fingerprint) {
        throw StateError('This submission is no longer available.');
      }
      for (final destination in keys) {
        tx.set(refs[destination]!, {
          'branch_id': user.branchId,
          'supervisor_id': user.uid,
          'supervisor_name': user.name,
          'status': 'pending',
          'revision': 0,
          'date': draft.data()!['date'],
          'destination': destination,
          'submission_id': orderRef.id,
          'created_at': FieldValue.serverTimestamp(),
        });
        tx.set(refs[destination]!.collection('events').doc(), {
          'actor': user.uid,
          'name': user.name,
          'role': user.role,
          'action': 'submit order',
          'change_reason': 'Routine submission (no reason entered)',
          'revision': 0,
          'note': 'Order submitted',
          'at': FieldValue.serverTimestamp(),
        });
      }
      tx.update(submission, {'status': 'submitted'});
    });
    return orderRef.id;
  }
}
