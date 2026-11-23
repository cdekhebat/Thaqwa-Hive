import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/measurement_units.dart';
import '../models/app_user.dart';
import '../models/item.dart';

class WorkflowService {
  WorkflowService(this.db);
  final FirebaseFirestore db;

  Future<void> addItem(
    AppUser user,
    String orderId,
    int revision,
    Item item,
  ) async {
    final ref = db.collection('branch_orders').doc(orderId);
    final line = db.collection('order_items').doc();
    final event = ref.collection('events').doc();
    await db.runTransaction((tx) async {
      final order = (await tx.get(ref)).data();
      final manager = user.role == 'PM' || user.role == 'Owner';
      final supervisor =
          user.role == 'SV' &&
          order?['branch_id'] == user.branchId &&
          order?['status'] == 'pending';
      if (order == null ||
          (!manager && !supervisor) ||
          (order['revision'] ?? 0) != revision) {
        throw StateError(
          'Order changed or is no longer editable. Refresh it first.',
        );
      }
      final catalog = (await tx.get(
        db.collection('items').doc(item.id),
      )).data();
      if (catalog == null || catalog['active'] != true) {
        throw StateError('This item is no longer active.');
      }
      tx.set(line, {
        'branch_order_id': orderId,
        'branch_id': order['branch_id'],
        'item_id': item.id,
        'item_name': catalog['name'],
        'category': catalog['category'],
        'unit_type': catalog['unit_type'],
        'supplier': catalog['supplier'],
        'requested_qty': 1,
        'approved_qty': manager ? 1 : 0,
        'collected_qty': 0,
        'delivered_qty': 0,
        'purchase_confirmed': false,
        'delivery_confirmed': false,
        'status': 'pending',
      });
      tx.update(ref, {
        'revision': revision + 1,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
        if (manager) ...{
          'pm_edited': true,
          'pm_edited_by': user.uid,
          'pm_edited_at': FieldValue.serverTimestamp(),
          'pm_edit_count': (order['pm_edit_count'] as num? ?? 0).toInt() + 1,
        },
      });
      tx.set(event, {
        'actor': user.uid,
        'name': user.name,
        'action': 'add item',
        'note': item.name,
        'revision': revision + 1,
        'at': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> orders(AppUser user) {
    Query<Map<String, dynamic>> query = db.collection('branch_orders');
    if (user.role == 'SV') {
      query = query.where('branch_id', isEqualTo: user.branchId);
    }
    if (user.role == 'Driver') {
      query = query.where('driver_id', isEqualTo: user.uid);
    }
    return query.snapshots();
  }

  Future<void> save({
    required AppUser user,
    required String orderId,
    required int revision,
    required String action,
    required Map<String, double> quantities,
    Map<String, String> rejectionReasons = const {},
    Map<String, String> units = const {},
    String note = '',
    String driverId = '',
    double payment = 0,
  }) async {
    final ref = db.collection('branch_orders').doc(orderId);
    late Map<String, dynamic> auditData;
    await db.runTransaction((tx) async {
      final order = (await tx.get(ref)).data();
      if (order == null) throw StateError('Order no longer exists.');
      if ((order['revision'] ?? 0) != revision) {
        throw StateError(
          'This order changed. Reopen it and review the latest quantities.',
        );
      }
      final status = order['status'];
      final manager = user.role == 'PM' || user.role == 'Owner';
      final sv = user.role == 'SV' && order['branch_id'] == user.branchId;
      final driver = user.role == 'Driver' && order['driver_id'] == user.uid;
      final allowed = switch (action) {
        'edit' || 'cancel' => sv && status == 'pending',
        'verify' => manager && status == 'pending',
        'reject' => manager && status == 'pending',
        'assign' => manager && status == 'verified' && driverId.isNotEmpty,
        'manager_edit' => manager,
        'collect' => driver && status == 'assigned',
        'deliver' => driver && status == 'collected',
        _ => false,
      };
      if (!allowed) throw StateError('This action is no longer available.');
      if (action == 'reject' && note.trim().isEmpty) {
        throw StateError(
          'Enter a rejection reason before rejecting the order.',
        );
      }
      if (action == 'assign') {
        final assigned = (await tx.get(
          db.collection('users').doc(driverId),
        )).data();
        if (assigned == null ||
            assigned['role'] != 'Driver' ||
            assigned['active'] != true) {
          throw StateError('Choose an active driver.');
        }
      }
      final items = <String, Map<String, dynamic>>{};
      for (final id in quantities.keys) {
        final data = (await tx.get(
          db.collection('order_items').doc(id),
        )).data();
        if (data == null || data['branch_order_id'] != orderId) {
          throw StateError('An item changed. Reopen this order.');
        }
        items[id] = data;
      }
      if (['verify', 'collect', 'deliver'].contains(action) &&
          quantities.isEmpty) {
        throw StateError('No items to process.');
      }
      if (action == 'verify' && !quantities.values.any((q) => q > 0)) {
        throw StateError(
          'Approve at least one item or leave the order pending.',
        );
      }
      for (final entry in quantities.entries) {
        final q = entry.value;
        if (!q.isFinite || q < 0) {
          throw StateError('Enter a valid non-negative quantity.');
        }
        if (['verify', 'manager_edit'].contains(action) &&
            q == 0 &&
            (rejectionReasons[entry.key] ?? '').trim().isEmpty) {
          throw StateError(
            'Enter a rejection reason for every item with zero approved quantity.',
          );
        }
        final item = items[entry.key]!;
        final field = switch (action) {
          'edit' => 'requested_qty',
          'verify' => 'approved_qty',
          'manager_edit' => 'approved_qty',
          'collect' => 'collected_qty',
          'deliver' => 'delivered_qty',
          _ => '',
        };
        if (field.isNotEmpty) {
          final unit =
              units[entry.key] ?? MeasurementUnits.normalize(item['unit_type']);
          if (['verify', 'manager_edit'].contains(action) &&
              !MeasurementUnits.values.contains(unit)) {
            throw StateError('Choose a valid unit for every item.');
          }
          tx.update(db.collection('order_items').doc(entry.key), {
            field: q,
            if (['verify', 'manager_edit'].contains(action)) 'unit_type': unit,
            if (['verify', 'manager_edit'].contains(action))
              'rejection_reason': q == 0
                  ? rejectionReasons[entry.key]!.trim()
                  : '',
            'updated_by': user.uid,
            'updated_at': FieldValue.serverTimestamp(),
          });
        }
      }
      if (!payment.isFinite || payment < 0) {
        throw StateError('Enter a valid payment.');
      }
      final next = switch (action) {
        'cancel' => 'cancelled',
        'verify' => 'verified',
        'reject' => 'rejected',
        'assign' => 'assigned',
        'collect' => 'collected',
        'deliver' => 'completed',
        'manager_edit' => '$status',
        _ => 'pending',
      };
      tx.update(ref, {
        'status': next,
        'revision': revision + 1,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
        'note': note,
        if (action == 'reject') 'rejection_reason': note.trim(),
        if (action == 'assign') 'driver_id': driverId,
        if (action == 'collect') 'payment': payment,
        if (action == 'manager_edit') ...{
          'pm_edited': true,
          'pm_edited_by': user.uid,
          'pm_edited_at': FieldValue.serverTimestamp(),
          'pm_edit_count': (order['pm_edit_count'] as num? ?? 0).toInt() + 1,
        },
      });
      auditData = {
        'actor': user.uid,
        'name': user.name,
        'action': action,
        'revision': revision + 1,
        'note': note,
        if (rejectionReasons.isNotEmpty) 'rejection_reasons': rejectionReasons,
        'quantities': quantities,
        if (units.isNotEmpty) 'units': units,
        'at': FieldValue.serverTimestamp(),
      };
    });

    // History must never roll back a valid operational update. Older deployed
    // rules may reject the audit document even though the order is writable.
    try {
      await ref.collection('events').add(auditData);
    } on FirebaseException {
      // The order and quantities are already committed. A later refresh still
      // shows the authoritative state, so do not invite a duplicate retry.
    }
  }
}
