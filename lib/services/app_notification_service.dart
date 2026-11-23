import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';

class AppNotificationService {
  AppNotificationService(this.db);

  final FirebaseFirestore db;

  Stream<List<AppNotification>> watch(AppUser user) {
    return db
        .collection('notifications')
        .where('recipient_uid', isEqualTo: user.uid)
        .snapshots()
        .map((snapshot) {
          final notifications = snapshot.docs
              .map(AppNotification.fromDocument)
              .toList();
          notifications.sort((a, b) {
            final aTime = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            final bTime = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
            return bTime.compareTo(aTime);
          });
          return notifications;
        });
  }

  Future<void> markRead(AppUser user, String notificationId) async {
    final reference = db.collection('notifications').doc(notificationId);
    final notification = await reference.get();
    if (!notification.exists ||
        notification.data()?['recipient_uid'] != user.uid) {
      throw StateError('This notification is no longer available.');
    }
    if (notification.data()?['read_at'] == null) {
      await reference.update({'read_at': FieldValue.serverTimestamp()});
    }
  }

  Future<void> markAllRead(
    AppUser user,
    Iterable<AppNotification> notifications,
  ) async {
    final unread = notifications.where((notification) => !notification.isRead);
    if (unread.isEmpty) return;
    final batch = db.batch();
    for (final notification in unread) {
      batch.update(db.collection('notifications').doc(notification.id), {
        'read_at': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }
}
