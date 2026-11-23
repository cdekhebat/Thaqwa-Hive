import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/driver_manifest.dart';

class DriverWorkflowService {
  DriverWorkflowService(this.db);

  final FirebaseFirestore db;

  Stream<QuerySnapshot<Map<String, dynamic>>> orders(AppUser user) {
    return db
        .collection('branch_orders')
        .where('driver_id', isEqualTo: user.uid)
        .snapshots();
  }

  Future<DriverManifest> loadManifest(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> orderDocs,
  ) async {
    final branchNames = <String, String>{};
    final assignments = <DriverAssignment>[];
    final lines = <DriverManifestLine>[];

    for (final orderDoc in orderDocs) {
      final order = orderDoc.data();
      final branchId = '${order['branch_id'] ?? ''}';
      if (!branchNames.containsKey(branchId)) {
        final branch = await db.collection('branches').doc(branchId).get();
        branchNames[branchId] = branch.exists
            ? '${branch.data()?['name'] ?? branchId}'
            : branchId;
      }
      final assignment = DriverAssignment(
        id: orderDoc.id,
        branchId: branchId,
        branchName: branchNames[branchId]!,
        date: '${order['date'] ?? ''}',
        status: '${order['status'] ?? 'assigned'}',
        revision: (order['revision'] as num? ?? 0).toInt(),
      );
      assignments.add(assignment);

      final itemDocs = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: orderDoc.id)
          .get();
      for (final itemDoc in itemDocs.docs) {
        final item = itemDoc.data();
        lines.add(
          DriverManifestLine(
            id: itemDoc.id,
            orderId: orderDoc.id,
            branchId: branchId,
            branchName: assignment.branchName,
            date: assignment.date,
            orderStatus: assignment.status,
            itemId: '${item['item_id'] ?? itemDoc.id}',
            itemName: '${item['item_name'] ?? 'Item'}',
            category: '${item['category'] ?? 'Uncategorized'}',
            unit: '${item['unit_type'] ?? ''}',
            supplier: '${item['supplier'] ?? 'Admin Store'}',
            approvedQty: _number(item['approved_qty']),
            purchasedQty: _number(item['collected_qty']),
            purchasedUnit:
                '${item['collected_unit'] ?? item['unit_type'] ?? ''}',
            deliveredQty: _number(item['delivered_qty']),
            deliveredUnit:
                '${item['delivered_unit'] ?? item['collected_unit'] ?? item['unit_type'] ?? ''}',
          ),
        );
      }
    }
    return DriverManifest(assignments: assignments, lines: lines);
  }

  Future<void> confirmPurchases({
    required AppUser user,
    required List<DriverAssignment> orders,
    required Map<String, double> allocations,
    required Map<String, String> units,
  }) async {
    if (orders.isEmpty || allocations.isEmpty) {
      throw StateError('There is no purchase list to confirm.');
    }
    final batch = db.batch();
    for (final order in orders) {
      final orderRef = db.collection('branch_orders').doc(order.id);
      final freshOrder = (await orderRef.get()).data();
      if (freshOrder == null ||
          freshOrder['driver_id'] != user.uid ||
          freshOrder['status'] != 'assigned' ||
          (freshOrder['revision'] as num? ?? 0).toInt() != order.revision) {
        throw StateError('An assigned order changed. Refresh and try again.');
      }
      final itemDocs = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: order.id)
          .get();
      for (final itemDoc in itemDocs.docs) {
        final item = itemDoc.data();
        final approved = _number(item['approved_qty']);
        final purchased = allocations[itemDoc.id];
        if (approved > 0 && purchased == null) {
          throw StateError(
            'Confirm every item before completing the purchase.',
          );
        }
        final value = purchased ?? 0;
        if (!value.isFinite || value < 0) {
          throw StateError('Purchased quantities must be zero or greater.');
        }
        final unit = units[itemDoc.id];
        if (unit == null || unit.isEmpty) {
          throw StateError('Choose a unit for every purchased item.');
        }
        batch.update(itemDoc.reference, {
          'collected_qty': value,
          'collected_unit': unit,
          'purchase_confirmed': true,
          'updated_by': user.uid,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
      batch.update(orderRef, {
        'status': 'collected',
        'revision': order.revision + 1,
        'payment': (freshOrder['payment'] as num? ?? 0).toDouble(),
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
        'note': 'Purchase checklist confirmed',
      });
    }
    await batch.commit();
  }

  Future<void> confirmDelivery({
    required AppUser user,
    required DriverAssignment order,
    required Map<String, double> quantities,
    required Map<String, String> units,
  }) async {
    final orderRef = db.collection('branch_orders').doc(order.id);
    final freshOrder = (await orderRef.get()).data();
    if (freshOrder == null ||
        freshOrder['driver_id'] != user.uid ||
        freshOrder['status'] != 'collected' ||
        (freshOrder['revision'] as num? ?? 0).toInt() != order.revision) {
      throw StateError('This delivery changed. Refresh and try again.');
    }
    final itemDocs = await db
        .collection('order_items')
        .where('branch_order_id', isEqualTo: order.id)
        .get();
    final batch = db.batch();
    for (final itemDoc in itemDocs.docs) {
      final item = itemDoc.data();
      final purchased = _number(item['collected_qty']);
      final delivered = quantities[itemDoc.id];
      if (purchased > 0 && delivered == null) {
        throw StateError('Check every delivery item before submitting.');
      }
      final value = delivered ?? 0;
      if (!value.isFinite || value < 0) {
        throw StateError('Delivered quantities must be zero or greater.');
      }
      final unit = units[itemDoc.id];
      if (unit == null || unit.isEmpty) {
        throw StateError('Choose a unit for every delivered item.');
      }
      batch.update(itemDoc.reference, {
        'delivered_qty': value,
        'delivered_unit': unit,
        'delivery_confirmed': true,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
      });
    }
    batch.update(orderRef, {
      'status': 'completed',
      'revision': order.revision + 1,
      'updated_by': user.uid,
      'updated_at': FieldValue.serverTimestamp(),
      'note': 'Branch delivery checklist confirmed',
    });
    await batch.commit();
  }

  static double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}
