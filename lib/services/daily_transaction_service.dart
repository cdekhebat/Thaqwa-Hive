import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/daily_transaction.dart';

class DailyTransactionService {
  DailyTransactionService(this._db);

  final FirebaseFirestore _db;

  Future<String> save(AppUser user, Map<String, dynamic> data) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final date = '${data['date'] ?? today}';
    final ref = _db
        .collection('daily_transactions')
        .doc('${user.branchId}_$date');
    await _db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) {
        throw StateError(
          'A daily report already exists for this branch and date. Open history to review it.',
        );
      }
      tx.set(ref, {
        ...data,
        'branch_id': user.branchId,
        'supervisor_id': user.uid,
        'date': data['date'] ?? today,
        'filled_at': FieldValue.serverTimestamp(),
      });
    });
    return ref.id;
  }

  Stream<List<DailyTransaction>> branchTransactions(String branchId) {
    return _db
        .collection('daily_transactions')
        .where('branch_id', isEqualTo: branchId)
        .snapshots()
        .map((snapshot) {
          final transactions = snapshot.docs
              .map((doc) => DailyTransaction.fromMap(doc.id, doc.data()))
              .toList();
          transactions.sort((a, b) => b.date.compareTo(a.date));
          return transactions;
        });
  }
}
