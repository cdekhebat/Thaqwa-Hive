import 'package:cloud_firestore/cloud_firestore.dart';
import '../models/app_user.dart';

class DemoService {
  DemoService(this.db);
  final FirebaseFirestore db;
  Future<void> create(AppUser admin) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final pending = db.collection('branch_orders').doc('demo_pending');
    final verified = db.collection('branch_orders').doc('demo_verified');
    final report = db.collection('daily_transactions').doc('demo_daily');
    await db.runTransaction((tx) async {
      final p = await tx.get(pending),
          v = await tx.get(verified),
          r = await tx.get(report);
      for (final pair in [
        (pending, p.exists, 'pending'),
        (verified, v.exists, 'verified'),
      ]) {
        if (pair.$2) continue;
        tx.set(pair.$1, {
          'demo': true,
          'branch_id': 'DEMO_BRANCH',
          'date': today,
          'status': pair.$3,
          'revision': 0,
          'supervisor_id': admin.uid,
          'supervisor_name': 'Demo supervisor',
          'created_at': FieldValue.serverTimestamp(),
        });
        for (final entry in [
          ('carrot', 'Carrot', 'Pasar', 'Vegetables', 3),
          ('rice', 'Rice', 'Admin Store', 'Dry goods', 2),
        ]) {
          tx.set(
            db.collection('order_items').doc('${pair.$1.id}_${entry.$1}'),
            {
              'demo': true,
              'branch_order_id': pair.$1.id,
              'branch_id': 'DEMO_BRANCH',
              'item_id': 'demo_${entry.$1}',
              'item_name': entry.$2,
              'supplier': entry.$3,
              'category': entry.$4,
              'unit_type': 'KG',
              'requested_qty': entry.$5,
              'approved_qty': pair.$3 == 'verified' ? entry.$5 : 0,
              'collected_qty': 0,
              'delivered_qty': 0,
              'purchase_confirmed': false,
              'delivery_confirmed': false,
              'status': 'pending',
            },
          );
        }
      }
      if (!r.exists) {
        tx.set(report, {
          'demo': true,
          'branch_id': 'DEMO_BRANCH',
          'supervisor_id': admin.uid,
          'date': today,
          'shift': 'Morning',
          'total_sales': 100.0,
          'sales_exclusive_tax': 100.0,
          'service_tax': 0.0,
          'purchase': 20.0,
          'cash_in_hand': 80.0,
          'denominations': {'rm_20': 4},
          'notes': 'DEMO - sample figures only',
          'filled_at': FieldValue.serverTimestamp(),
        });
      }
    });
  }
}
