import 'package:cloud_firestore/cloud_firestore.dart';
import '../core/measurement_units.dart';
import '../core/order_quantities.dart';
import '../models/app_user.dart';
import '../models/item.dart';

class WorkflowService {
  WorkflowService(this.db);
  final FirebaseFirestore db;

  Future<void> correctReceived({
    required AppUser user,
    required String orderId,
    required int revision,
    required Map<String, double> quantities,
    required String reason,
  }) async {
    if (quantities.isEmpty) {
      throw StateError('There are no items to confirm.');
    }
    final orderRef = db.collection('branch_orders').doc(orderId);
    final eventRef = orderRef.collection('events').doc();
    final alertRef = db.collection('manager_alerts').doc();
    await db.runTransaction((tx) async {
      final order = (await tx.get(orderRef)).data();
      if (order == null ||
          user.role != 'SV' ||
          order['branch_id'] != user.branchId ||
          order['status'] != 'collected' ||
          (order['revision'] ?? 0) != revision) {
        throw StateError(
          'This delivery changed or cannot be corrected. Refresh it first.',
        );
      }
      final changes = <Map<String, dynamic>>[];
      final updates =
          <DocumentReference<Map<String, dynamic>>, Map<String, dynamic>>{};
      for (final entry in quantities.entries) {
        if (!entry.value.isFinite || entry.value < 0) {
          throw StateError('Enter a valid non-negative quantity.');
        }
        final ref = db.collection('order_items').doc(entry.key);
        final item = (await tx.get(ref)).data();
        if (item == null || item['branch_order_id'] != orderId) {
          throw StateError('An item changed. Refresh the order.');
        }
        final status = '${order['status']}';
        final before = receivedQuantityForStatus(item, status);
        if (before == entry.value) continue;
        final unit = receivedUnitForStatus(item, status);
        changes.add({
          'item': '${item['item_name'] ?? 'Item'}',
          'before': before,
          'after': entry.value,
          'unit': unit,
        });
        updates[ref] = {
          'sv_received_qty': entry.value,
          'sv_received_unit': unit,
          'final_source': 'sv',
          'updated_by': user.uid,
          'updated_at': FieldValue.serverTimestamp(),
        };
      }
      if (changes.isNotEmpty && reason.trim().isEmpty) {
        throw StateError('Enter a reason for the changed quantities.');
      }
      if (changes.isEmpty && order['sv_receipt_confirmed'] == true) {
        throw StateError(
          'Receipt is already confirmed. Change a quantity to update it.',
        );
      }
      for (final entry in updates.entries) {
        tx.update(entry.key, entry.value);
      }
      tx.update(orderRef, {
        'revision': revision + 1,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
        'sv_receipt_confirmed': true,
        'sv_receipt_confirmed_by': user.uid,
        'sv_receipt_confirmed_at': FieldValue.serverTimestamp(),
        if (changes.isNotEmpty) 'quantity_adjusted': true,
        if (changes.isNotEmpty)
          'sv_adjustment_count':
              (order['sv_adjustment_count'] as num? ?? 0).toInt() + 1,
        if (changes.isNotEmpty) 'sv_adjustment_reason': reason.trim(),
      });
      tx.set(eventRef, {
        'actor': user.uid,
        'name': user.name,
        'role': user.role,
        'action': changes.isEmpty ? 'confirm receipt' : 'received correction',
        'change_reason': changes.isEmpty
            ? 'Quantities confirmed as received'
            : reason.trim(),
        'changes': changes,
        'revision': revision + 1,
        'at': FieldValue.serverTimestamp(),
      });
      if (changes.isNotEmpty) {
        tx.set(alertRef, {
          'order_id': orderId,
          'branch_id': user.branchId,
          'actor': user.uid,
          'revision': revision + 1,
          'reason': reason.trim(),
          'created_at': FieldValue.serverTimestamp(),
          'read_by': <String, dynamic>{},
        });
      }
    });
  }

  Future<void> addItem(
    AppUser user,
    String orderId,
    int revision,
    Item item, {
    String changeReason = '',
  }) async {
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
      if (manager && changeReason.trim().isEmpty) {
        throw StateError('Enter a reason for adding this item.');
      }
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
      final destination = order['destination'];
      if (destination is String &&
          destination.isNotEmpty &&
          catalog['supplier'] != destination) {
        throw StateError('Add only $destination items to this order.');
      }
      if (catalog['supplier'] == 'Pasar' &&
          (catalog['pasar_supplier'] is! String ||
              (catalog['pasar_supplier'] as String).trim().isEmpty)) {
        throw StateError(
          'This item needs a Pasar supplier. Ask the admin to update the catalogue.',
        );
      }
      tx.set(line, {
        'branch_order_id': orderId,
        'branch_id': order['branch_id'],
        'item_id': item.id,
        'item_name': catalog['name'],
        'category': catalog['category'],
        'unit_type': catalog['unit_type'],
        'supplier': catalog['supplier'],
        if (catalog['supplier'] == 'Pasar' && catalog['pasar_supplier'] != null)
          'pasar_supplier': catalog['pasar_supplier'],
        if (catalog['admin_store_section'] != null)
          'admin_store_section': catalog['admin_store_section'],
        'requested_qty': 1,
        'approved_qty': manager ? 1 : 0,
        'collected_qty': 0,
        'delivered_qty': 0,
        'purchase_confirmed': false,
        'delivery_confirmed': false,
        if (manager && order['status'] == 'completed')
          'post_delivery_edited': true,
        'status': 'pending',
      });
      tx.update(ref, {
        'revision': revision + 1,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
        'quantity_adjusted': true,
        if (manager) ...{
          'pm_edited': true,
          'pm_edited_by': user.uid,
          'pm_edited_at': FieldValue.serverTimestamp(),
          'pm_edit_count': (order['pm_edit_count'] as num? ?? 0).toInt() + 1,
          'pm_change_reason': changeReason.trim(),
          'pm_adjusted_at': FieldValue.serverTimestamp(),
          'pm_adjusted_by': user.uid,
        },
      });
      tx.set(event, {
        'actor': user.uid,
        'name': user.name,
        'role': user.role,
        'action': 'add item',
        'note': item.name,
        'change_reason': changeReason.trim().isEmpty
            ? 'No reason entered'
            : changeReason.trim(),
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
    String changeReason = '',
    String driverId = '',
    double payment = 0,
  }) async {
    final ref = db.collection('branch_orders').doc(orderId);
    final event = ref.collection('events').doc();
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
        'assign' =>
          user.role == 'PM' && status == 'verified' && driverId.isNotEmpty,
        'manager_edit' => manager,
        'collect' => driver && status == 'assigned',
        'deliver' => driver && status == 'collected',
        _ => false,
      };
      if (!allowed) throw StateError('This action is no longer available.');
      if (action == 'manager_edit' && changeReason.trim().isEmpty) {
        throw StateError('Enter a reason for the PM changes.');
      }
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
      final changes = <Map<String, dynamic>>[];
      for (final entry in quantities.entries) {
        final q = entry.value;
        if (!q.isFinite || q < 0) {
          throw StateError('Enter a valid non-negative quantity.');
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
          final finalEdit = action == 'manager_edit' && status == 'completed';
          final unit =
              units[entry.key] ??
              (finalEdit
                  ? finalReceivedUnit(item)
                  : MeasurementUnits.normalize(item['unit_type']));
          final before = finalEdit
              ? finalReceivedQuantity(item)
              : action == 'verify'
              ? (item['requested_qty'] as num? ?? 0).toDouble()
              : (item[field] as num? ?? 0).toDouble();
          final beforeUnit = finalEdit
              ? finalReceivedUnit(item)
              : MeasurementUnits.normalize(item['unit_type']);
          if (finalEdit && q == before && unit == beforeUnit) continue;
          if (['verify', 'manager_edit'].contains(action) &&
              q == 0 &&
              (rejectionReasons[entry.key] ?? '').trim().isEmpty) {
            throw StateError(
              'Enter a rejection reason for every item with zero approved quantity.',
            );
          }
          if (before != q ||
              (['verify', 'manager_edit'].contains(action) &&
                  unit != beforeUnit)) {
            changes.add({
              'item': '${item['item_name'] ?? 'Item'}',
              'before': before,
              'after': q,
              'unit': unit,
              if (beforeUnit != unit) 'previous_unit': beforeUnit,
            });
          }
          if (['verify', 'manager_edit'].contains(action) &&
              !MeasurementUnits.values.contains(unit)) {
            throw StateError('Choose a valid unit for every item.');
          }
          tx.update(db.collection('order_items').doc(entry.key), {
            field: q,
            if (finalEdit) 'post_delivery_edited': true,
            if (finalEdit) 'final_source': 'pm',
            if (action == 'manager_edit' &&
                status == 'assigned' &&
                item['purchase_confirmed'] == true &&
                (q != (item['approved_qty'] as num? ?? 0).toDouble() ||
                    unit != MeasurementUnits.normalize(item['unit_type'])))
              'purchase_confirmed': false,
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
      if (manager &&
          action == 'verify' &&
          changes.isNotEmpty &&
          changeReason.trim().isEmpty) {
        throw StateError('Enter a reason for the changed quantities or units.');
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
        if (changes.isNotEmpty) 'quantity_adjusted': true,
        if (changeReason.trim().isNotEmpty &&
            manager &&
            ['verify', 'manager_edit'].contains(action))
          'pm_change_reason': changeReason.trim(),
        if (manager &&
            (action == 'manager_edit' ||
                (action == 'verify' && changes.isNotEmpty))) ...{
          'pm_adjusted_at': FieldValue.serverTimestamp(),
          'pm_adjusted_by': user.uid,
        },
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
      tx.set(event, {
        'actor': user.uid,
        'name': user.name,
        'role': user.role,
        'action': action,
        'revision': revision + 1,
        'note': note,
        'change_reason': changeReason.trim().isNotEmpty
            ? changeReason.trim()
            : (note.trim().isNotEmpty &&
                      (['reject', 'cancel'].contains(action) ||
                          note.trim() != '${order['note'] ?? ''}'.trim())
                  ? note.trim()
                  : 'Routine workflow (no reason entered)'),
        if (rejectionReasons.isNotEmpty) 'rejection_reasons': rejectionReasons,
        'quantities': quantities,
        if (units.isNotEmpty) 'units': units,
        if (changes.isNotEmpty) 'changes': changes,
        'at': FieldValue.serverTimestamp(),
      });
    });
  }
}
