import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/order_label.dart';

import '../models/app_user.dart';
import '../models/driver_manifest.dart';
import '../data/pasar_suppliers.dart';
import '../core/branch_label.dart';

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
    final branchDocs = await db.collection('branches').get();
    final activeBranches = <String, String>{
      for (final doc in branchDocs.docs)
        if (doc.data()['active'] != false)
          doc.id: branchDisplayName(doc.data(), doc.id),
    };
    branchNames.addAll(activeBranches);
    final assignments = <DriverAssignment>[];
    final lines = <DriverManifestLine>[];

    for (final orderDoc in orderDocs) {
      final order = orderDoc.data();
      final branchId = '${order['branch_id'] ?? ''}';
      if (!branchNames.containsKey(branchId)) {
        final branch = await db.collection('branches').doc(branchId).get();
        branchNames[branchId] = branch.exists
            ? branchDisplayName(branch.data()!, branchId)
            : branchId;
      }
      final assignment = DriverAssignment(
        createdAtText: orderTimeLabel(order['created_at']),
        id: orderDoc.id,
        branchId: branchId,
        branchName: branchNames[branchId]!,
        date: '${order['date'] ?? ''}',
        status: '${order['status'] ?? 'assigned'}',
        revision: (order['revision'] as num? ?? 0).toInt(),
        adjusted:
            order['quantity_adjusted'] == true || order['pm_edited'] == true,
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
            pasarSupplier:
                item['pasar_supplier'] as String? ??
                pasarSupplierForName('${item['item_name'] ?? ''}'),
            approvedQty: _number(item['approved_qty']),
            purchasedQty: _number(item['collected_qty']),
            purchasedUnit:
                '${item['collected_unit'] ?? item['unit_type'] ?? ''}',
            deliveredQty: _number(item['delivered_qty']),
            deliveredUnit:
                '${item['delivered_unit'] ?? item['collected_unit'] ?? item['unit_type'] ?? ''}',
            purchaseConfirmed: item['purchase_confirmed'] == true,
          ),
        );
      }
    }
    return DriverManifest(
      assignments: assignments,
      lines: lines,
      branches: activeBranches,
    );
  }

  Future<void> confirmPurchases({
    required AppUser user,
    required List<DriverAssignment> orders,
    required Map<String, double> allocations,
    required Map<String, String> units,
    String changeReason = '',
  }) async {
    if (orders.isEmpty || allocations.isEmpty) {
      throw StateError('There is no purchase list to confirm.');
    }
    var confirmed = 0;
    try {
      for (final order in orders) {
        final batch = db.batch();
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
        final selectedItems = itemDocs.docs
            .where((item) => allocations.containsKey(item.id))
            .toList();
        if (selectedItems.isEmpty) {
          throw StateError('No selected items for this order.');
        }
        final selectedSuppliers = selectedItems
            .map((item) => item.data()['supplier'])
            .toSet();
        final adjusted = selectedItems.any(
          (item) =>
              allocations[item.id] != _number(item.data()['approved_qty']) ||
              units[item.id] != '${item.data()['unit_type'] ?? ''}',
        );
        if (adjusted && changeReason.trim().isEmpty) {
          throw StateError(
            'Enter a reason for the changed purchase quantities.',
          );
        }
        if (selectedSuppliers.length != 1 ||
            itemDocs.docs.any(
              (item) =>
                  selectedSuppliers.contains(item.data()['supplier']) &&
                  _number(item.data()['approved_qty']) > 0 &&
                  item.data()['purchase_confirmed'] != true &&
                  !allocations.containsKey(item.id),
            )) {
          throw StateError(
            'Check every remaining item for this shop before confirming.',
          );
        }
        for (final itemDoc in itemDocs.docs) {
          final item = itemDoc.data();
          final approved = _number(item['approved_qty']);
          final purchased = allocations[itemDoc.id];
          if (purchased == null) continue;
          if (approved <= 0 || item['purchase_confirmed'] == true) {
            throw StateError('An item changed. Refresh and try again.');
          }
          final value = purchased;
          if (!value.isFinite || value < 0) {
            throw StateError('Purchased quantities must be zero or greater.');
          }
          final unit =
              units[itemDoc.id] ??
              (approved == 0 ? '${item['unit_type'] ?? 'unit'}' : null);
          if (unit == null || unit.isEmpty) {
            throw StateError('Choose a unit for every purchased item.');
          }
          if (item['supplier'] == 'Pasar' &&
              (value != approved || unit != '${item['unit_type'] ?? ''}')) {
            throw StateError(
              'Pasar quantities and units can only be changed by the Purchase Manager.',
            );
          }
          batch.update(itemDoc.reference, {
            'collected_qty': value,
            'collected_unit': unit,
            'purchase_confirmed': true,
            'updated_by': user.uid,
            'updated_at': FieldValue.serverTimestamp(),
          });
        }
        final complete = itemDocs.docs.every(
          (item) =>
              _number(item.data()['approved_qty']) <= 0 ||
              item.data()['purchase_confirmed'] == true ||
              allocations.containsKey(item.id),
        );
        batch.update(orderRef, {
          'status': complete ? 'collected' : 'assigned',
          'revision': order.revision + 1,
          'payment': (freshOrder['payment'] as num? ?? 0).toDouble(),
          'updated_by': user.uid,
          'updated_at': FieldValue.serverTimestamp(),
          'note': 'Purchase checklist confirmed',
          if (adjusted) 'quantity_adjusted': true,
          if (adjusted) 'driver_change_reason': changeReason.trim(),
        });
        batch.set(orderRef.collection('events').doc(), {
          'actor': user.uid,
          'name': user.name,
          'role': user.role,
          'action': 'confirm purchases',
          'note': 'Purchase checklist confirmed',
          'change_reason': adjusted
              ? changeReason.trim()
              : 'Routine confirmation (no reason entered)',
          'revision': order.revision + 1,
          'at': FieldValue.serverTimestamp(),
          'changes': [
            for (final item in selectedItems)
              {
                'item': '${item.data()['item_name'] ?? 'Item'}',
                'before': _number(item.data()['approved_qty']),
                'after': allocations[item.id],
                'unit':
                    units[item.id] ?? '${item.data()['unit_type'] ?? 'unit'}',
              },
          ],
        });
        await batch.commit();
        confirmed++;
      }
    } catch (error) {
      if (confirmed == 0) rethrow;
      throw StateError(
        '$confirmed orders confirmed; remaining orders were not saved. Refresh before retrying. $error',
      );
    }
  }

  Future<void> confirmDelivery({
    required AppUser user,
    required DriverAssignment order,
    required Map<String, double> quantities,
    required Map<String, String> units,
    String changeReason = '',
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
    final adjusted = itemDocs.docs.any(
      (item) =>
          (quantities[item.id] ?? 0) != _number(item.data()['collected_qty']) ||
          (units[item.id] ??
                  '${item.data()['collected_unit'] ?? item.data()['unit_type'] ?? 'unit'}') !=
              '${item.data()['collected_unit'] ?? item.data()['unit_type'] ?? 'unit'}',
    );
    if (adjusted && changeReason.trim().isEmpty) {
      throw StateError('Enter a reason for the changed delivery quantities.');
    }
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
      final unit =
          units[itemDoc.id] ??
          (purchased == 0
              ? '${item['collected_unit'] ?? item['unit_type'] ?? 'unit'}'
              : null);
      if (unit == null || unit.isEmpty) {
        throw StateError('Choose a unit for every delivered item.');
      }
      if (item['supplier'] == 'Pasar' &&
          (value != purchased ||
              unit != '${item['collected_unit'] ?? item['unit_type'] ?? ''}')) {
        throw StateError(
          'Pasar quantities and units can only be changed by the Purchase Manager.',
        );
      }
      batch.update(itemDoc.reference, {
        'delivered_qty': value,
        'delivered_unit': unit,
        'delivery_confirmed': true,
        'post_delivery_edited': false,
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
      if (adjusted) 'quantity_adjusted': true,
      if (adjusted) 'driver_change_reason': changeReason.trim(),
    });
    batch.set(orderRef.collection('events').doc(), {
      'actor': user.uid,
      'name': user.name,
      'role': user.role,
      'action': 'confirm delivery',
      'note': 'Delivery checklist confirmed',
      'change_reason': adjusted
          ? changeReason.trim()
          : 'Routine confirmation (no reason entered)',
      'revision': order.revision + 1,
      'at': FieldValue.serverTimestamp(),
      'changes': [
        for (final item in itemDocs.docs)
          {
            'item': '${item.data()['item_name'] ?? 'Item'}',
            'before': _number(item.data()['collected_qty']),
            'after': quantities[item.id] ?? 0,
            'unit':
                units[item.id] ??
                '${item.data()['collected_unit'] ?? item.data()['unit_type'] ?? 'unit'}',
          },
      ],
    });
    await batch.commit();
  }

  static double _number(dynamic value) =>
      value is num ? value.toDouble() : double.tryParse('$value') ?? 0;
}
