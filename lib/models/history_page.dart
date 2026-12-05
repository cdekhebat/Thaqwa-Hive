import 'package:cloud_firestore/cloud_firestore.dart';

class HistoryPage<T> {
  const HistoryPage({
    required this.items,
    required this.cursor,
    required this.hasMore,
  });
  final List<T> items;
  final DocumentSnapshot<Map<String, dynamic>>? cursor;
  final bool hasMore;
}
