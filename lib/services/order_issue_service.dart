import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';

class OrderIssueService {
  OrderIssueService(this.db);

  final FirebaseFirestore db;

  Future<void> report({
    required AppUser user,
    required String orderId,
    required String type,
    required String details,
    String itemId = '',
    double affectedQuantity = 0,
  }) async {
    if (![
      'Shortage',
      'Damaged',
      'Unavailable',
      'Delivery',
      'Other',
    ].contains(type)) {
      throw StateError('Choose a valid problem type.');
    }
    if (details.trim().isEmpty) {
      throw StateError('Describe the problem before submitting it.');
    }
    if (!affectedQuantity.isFinite || affectedQuantity < 0) {
      throw StateError('Affected quantity must be zero or greater.');
    }
    final orderRef = db.collection('branch_orders').doc(orderId);
    final issueRef = orderRef.collection('issues').doc();
    await db.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      if (order == null) throw StateError('Order no longer exists.');
      final allowed =
          user.role == 'Driver' &&
          order['driver_id'] == user.uid &&
          ['assigned', 'collected', 'completed'].contains(order['status']);
      if (!allowed) {
        throw StateError('You cannot report a problem for this order.');
      }
      Map<String, dynamic>? item;
      if (itemId.isNotEmpty) {
        item = (await tx.get(db.collection('order_items').doc(itemId))).data();
        if (item == null || item['branch_order_id'] != orderId) {
          throw StateError('The selected item is no longer on this order.');
        }
      }
      tx.set(issueRef, {
        'order_id': orderId,
        'branch_id': order['branch_id'],
        'reported_by': user.uid,
        'reporter_name': user.name,
        'type': type,
        'details': details.trim(),
        'item_id': itemId,
        'item_name': item?['item_name'] ?? '',
        'supplier': item?['supplier'] ?? '',
        'affected_quantity': affectedQuantity,
        'status': 'open',
        'created_at': FieldValue.serverTimestamp(),
      });
      tx.set(orderRef.collection('events').doc(), {
        'actor': user.uid,
        'name': user.name,
        'role': user.role,
        'action': 'report problem',
        'change_reason': details.trim(),
        'revision': (order['revision'] as num? ?? 0).toInt(),
        'at': FieldValue.serverTimestamp(),
      });
    });
  }
}
