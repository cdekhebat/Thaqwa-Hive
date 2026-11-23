import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/branch_order.dart';
import '../models/cart_line.dart';
import '../models/order_item_line.dart';
import 'workflow_service.dart';

class OrderService {
  OrderService(this._db);

  final FirebaseFirestore _db;
  String newOrderId() => _db.collection('branch_orders').doc().id;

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
        lines.any((line) => line.qty <= 0)) {
      throw StateError(
        'Choose between 1 and 200 items with positive quantities.',
      );
    }
    final orderRef = _db.collection('branch_orders').doc(requestId);
    final date = DateTime.now().toIso8601String().substring(0, 10);
    await _db.runTransaction((batch) async {
      if ((await batch.get(orderRef)).exists) return;
      for (final line in lines) {
        final item = await batch.get(_db.collection('items').doc(line.item.id));
        if (item.data()?['active'] != true) {
          throw StateError(
            '${line.item.name} is no longer active. Remove it from the cart.',
          );
        }
      }
      batch.set(orderRef, {
        'branch_id': user.branchId,
        'supervisor_id': user.uid,
        'supervisor_name': user.name,
        'status': 'pending',
        'revision': 0,
        'date': date,
        'created_at': FieldValue.serverTimestamp(),
      });
      for (final line in lines) {
        final item = line.item;
        batch.set(_db.collection('order_items').doc(), {
          'branch_order_id': orderRef.id,
          'branch_id': user.branchId,
          'item_id': item.id,
          'item_name': item.name,
          'category': item.category,
          'unit_type': item.unit,
          'supplier': item.supplier,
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
    return orderRef.id;
  }
}
