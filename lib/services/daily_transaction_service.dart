import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_user.dart';
import '../models/daily_transaction.dart';
import '../models/history_page.dart';

class DailyTransactionService {
  DailyTransactionService(this._db);

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _draft(AppUser user, String date) =>
      _db.collection('daily_transaction_drafts').doc('${user.branchId}_$date');

  Future<Map<String, dynamic>?> loadDraft(AppUser user, String date) async {
    final draft = await _draft(user, date).get();
    if (draft.exists) return draft.data();
    final report = await _db
        .collection('daily_transactions')
        .doc(draft.id)
        .get();
    final data = report.data();
    if (data == null) return null;
    return {'stage': 3, 'status': 'submitted', 'shifts': data['shifts'] ?? {}};
  }

  Future<void> confirmShift(
    AppUser user,
    String date,
    int index,
    Map<String, dynamic> shift,
  ) async {
    const names = ['Morning', 'Afternoon', 'Night'];
    final draft = _draft(user, date);
    final report = _db.collection('daily_transactions').doc(draft.id);
    await _db.runTransaction((tx) async {
      final existingReport = await tx.get(report);
      final snapshot = await tx.get(draft);
      if (existingReport.exists) {
        throw StateError('This daily report has already been submitted.');
      }
      final data = snapshot.data();
      if ((data?['stage'] ?? 0) != index || data?['status'] == 'submitted') {
        throw StateError(
          'The report has changed. Reload it before continuing.',
        );
      }
      final savedShifts = Map<String, dynamic>.from(data?['shifts'] ?? {});
      savedShifts[names[index]] = shift;
      tx.set(draft, {
        'branch_id': user.branchId,
        'date': date,
        'stage': index + 1,
        'status': 'open',
        'shifts': savedShifts,
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<HistoryPage<DailyTransaction>> branchTransactionPage(
    String branchId, {
    DocumentSnapshot<Map<String, dynamic>>? after,
    int pageSize = 50,
  }) async {
    Query<Map<String, dynamic>> query = _db
        .collection('daily_transactions')
        .where('branch_id', isEqualTo: branchId)
        .orderBy('date', descending: true);
    if (after != null) query = query.startAfterDocument(after);
    final docs = (await query.limit(pageSize + 1).get()).docs;
    final page = docs.take(pageSize).toList();
    return HistoryPage(
      items: page
          .map((doc) => DailyTransaction.fromMap(doc.id, doc.data()))
          .toList(),
      cursor: page.isEmpty ? after : page.last,
      hasMore: docs.length > pageSize,
    );
  }

  Future<String> save(AppUser user, Map<String, dynamic> data) async {
    final today = DateTime.now().toIso8601String().substring(0, 10);
    final date = '${data['date'] ?? today}';
    final ref = _db
        .collection('daily_transactions')
        .doc('${user.branchId}_$date');
    final draft = _draft(user, date);
    await _db.runTransaction((tx) async {
      if ((await tx.get(ref)).exists) {
        throw StateError(
          'A daily report already exists for this branch and date. Open history to review it.',
        );
      }
      final draftData = (await tx.get(draft)).data();
      if (draftData == null ||
          draftData['stage'] != 3 ||
          draftData['status'] != 'open') {
        throw StateError('Confirm all three shifts before submitting.');
      }
      tx.set(ref, {
        ...data,
        'shifts': draftData['shifts'],
        'branch_id': user.branchId,
        'supervisor_id': user.uid,
        'date': data['date'] ?? today,
        'filled_at': FieldValue.serverTimestamp(),
      });
      tx.update(draft, {
        'status': 'submitted',
        'updated_by': user.uid,
        'updated_at': FieldValue.serverTimestamp(),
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
