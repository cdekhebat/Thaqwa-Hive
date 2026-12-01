import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';

class AppNotificationService {
  AppNotificationService(this.db);

  final FirebaseFirestore db;

  Stream<List<AppNotification>> watch(AppUser user) {
    final personal = db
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
    if (user.role != 'PM') return personal;
    final alerts = db
        .collection('manager_alerts')
        .snapshots()
        .map(
          (snapshot) => snapshot.docs
              .map((doc) => AppNotification.fromManagerAlert(doc, user.uid))
              .toList(),
        );
    return Stream<List<AppNotification>>.multi((controller) {
      var individual = <AppNotification>[], shared = <AppNotification>[];
      void publish() {
        final result = [...individual, ...shared]
          ..sort(
            (a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
                .compareTo(
                  a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0),
                ),
          );
        controller.add(result);
      }

      final subscriptions = <StreamSubscription>[
        personal.listen((items) {
          individual = items;
          publish();
        }, onError: controller.addError),
        alerts.listen((items) {
          shared = items;
          publish();
        }, onError: controller.addError),
      ];
      controller.onCancel = () async {
        for (final s in subscriptions) {
          await s.cancel();
        }
      };
    });
  }

  Future<void> markRead(AppUser user, String notificationId) async {
    if (notificationId.startsWith('manager:')) {
      if (user.role != 'PM') {
        throw StateError('This notification is not available.');
      }
      await db
          .collection('manager_alerts')
          .doc(notificationId.substring(8))
          .update({
            FieldPath(['read_by', user.uid]): FieldValue.serverTimestamp(),
          });
      return;
    }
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
      if (notification.id.startsWith('manager:') && user.role == 'PM') {
        batch.update(
          db.collection('manager_alerts').doc(notification.id.substring(8)),
          {
            FieldPath(['read_by', user.uid]): FieldValue.serverTimestamp(),
          },
        );
      } else {
        batch.update(db.collection('notifications').doc(notification.id), {
          'read_at': FieldValue.serverTimestamp(),
        });
      }
    }
    await batch.commit();
  }
}
