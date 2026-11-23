import 'package:cloud_firestore/cloud_firestore.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.title,
    required this.body,
    required this.orderId,
    required this.type,
    required this.createdAt,
    required this.isRead,
  });

  final String id;
  final String title;
  final String body;
  final String orderId;
  final String type;
  final DateTime? createdAt;
  final bool isRead;

  factory AppNotification.fromDocument(
    DocumentSnapshot<Map<String, dynamic>> document,
  ) {
    final data = document.data() ?? const <String, dynamic>{};
    return AppNotification(
      id: document.id,
      title: '${data['title'] ?? 'Thaqwa Hive'}',
      body: '${data['body'] ?? ''}',
      orderId: '${data['order_id'] ?? ''}',
      type: '${data['type'] ?? 'update'}',
      createdAt: (data['created_at'] as Timestamp?)?.toDate(),
      isRead: data['read_at'] != null,
    );
  }
}
