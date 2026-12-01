import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import 'workflow_service.dart';

class PasarDayOrder {
  const PasarDayOrder(this.id, this.data, this.items, {required this.mixed});
  final String id;
  final Map<String, dynamic> data;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> items;
  final bool mixed;
}

class PasarDayService {
  PasarDayService(this.db);
  final FirebaseFirestore db;

  Future<List<PasarDayOrder>> load(String date) async {
    final snapshot = await db
        .collection('branch_orders')
        .where('date', isEqualTo: date)
        .get();
    final selected = snapshot.docs
        .where(
          (d) =>
              d.data()['destination'] == null ||
              d.data()['destination'] == '' ||
              d.data()['destination'] == 'Pasar',
        )
        .toList();
    final items = <String, List<QueryDocumentSnapshot<Map<String, dynamic>>>>{};
    for (var i = 0; i < selected.length; i += 30) {
      final ids = selected.skip(i).take(30).map((d) => d.id).toList();
      final batch = await db
          .collection('order_items')
          .where('branch_order_id', whereIn: ids)
          .get();
      for (final item in batch.docs) {
        items
            .putIfAbsent('${item.data()['branch_order_id']}', () => [])
            .add(item);
      }
    }
    final result = <PasarDayOrder>[];
    for (final order in selected) {
      final all = items[order.id] ?? [];
      final pasar = all.where((d) => d.data()['supplier'] == 'Pasar').toList();
      if (pasar.isEmpty) continue;
      result.add(
        PasarDayOrder(
          order.id,
          order.data(),
          pasar,
          mixed: all.any((d) => d.data()['supplier'] != 'Pasar'),
        ),
      );
    }
    return result;
  }

  Future<void> saveOrder(
    AppUser user,
    PasarDayOrder order,
    Map<String, double> quantities, {
    Map<String, String> units = const {},
    String changeReason = '',
  }) async {
    if (order.mixed) {
      throw StateError('Review older mixed orders individually.');
    }
    final status = '${order.data['status'] ?? ''}';
    if (![
      'pending',
      'verified',
      'assigned',
      'collected',
      'completed',
    ].contains(status)) {
      throw StateError('This order cannot be edited from the table.');
    }
    await WorkflowService(db).save(
      user: user,
      orderId: order.id,
      revision: (order.data['revision'] as num? ?? 0).toInt(),
      action: status == 'pending' ? 'verify' : 'manager_edit',
      quantities: quantities,
      units: units,
      changeReason: changeReason,
      rejectionReasons: {
        for (final item in order.items)
          if (quantities.containsKey(item.id))
            item.id: quantities[item.id] == 0 && changeReason.isNotEmpty
                ? changeReason
                : '${item.data()['rejection_reason'] ?? ''}',
      },
      note: '${order.data['note'] ?? ''}',
    );
  }

  Future<void> assign(
    AppUser user,
    PasarDayOrder order,
    String driverId,
  ) async {
    if (order.mixed || order.data['status'] != 'verified') {
      throw StateError('Only confirmed Pasar orders can be assigned.');
    }
    await WorkflowService(db).save(
      user: user,
      orderId: order.id,
      revision: (order.data['revision'] as num? ?? 0).toInt(),
      action: 'assign',
      quantities: const {},
      driverId: driverId,
      note: '${order.data['note'] ?? ''}',
    );
  }
}
