import 'package:lucide_icons/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../core/page_restore_observer.dart';

import '../models/app_notification.dart';
import '../models/app_user.dart';
import '../screens/notifications/notification_center_screen.dart';
import '../services/app_notification_service.dart';

class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.user, this.database});

  final AppUser user;
  final FirebaseFirestore? database;

  @override
  Widget build(BuildContext context) {
    final db = database ?? FirebaseFirestore.instance;
    return StreamBuilder<List<AppNotification>>(
      stream: AppNotificationService(db).watch(user),
      builder: (context, snapshot) {
        final unread =
            snapshot.data
                ?.where((notification) => !notification.isRead)
                .length ??
            0;
        return IconButton(
          tooltip: unread == 0
              ? 'Notifications'
              : '$unread unread notifications',
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute(
              settings: rememberedPage('notifications'),
              builder: (_) =>
                  NotificationCenterScreen(user: user, database: db),
            ),
          ),
          icon: Badge(
            isLabelVisible: unread > 0,
            label: Text(unread > 99 ? '99+' : '$unread'),
            child: const Icon(LucideIcons.bell),
          ),
        );
      },
    );
  }
}
