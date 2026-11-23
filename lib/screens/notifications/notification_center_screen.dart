import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../models/app_notification.dart';
import '../../models/app_user.dart';
import '../../services/app_notification_service.dart';
import '../orders/order_workspace_screen.dart';

class NotificationCenterScreen extends StatelessWidget {
  const NotificationCenterScreen({
    super.key,
    required this.user,
    this.database,
  });

  final AppUser user;
  final FirebaseFirestore? database;

  @override
  Widget build(BuildContext context) {
    final db = database ?? FirebaseFirestore.instance;
    final service = AppNotificationService(db);
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: StreamBuilder<List<AppNotification>>(
        stream: service.watch(user),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('Notifications are temporarily unavailable.'),
              ),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final notifications = snapshot.data!;
          if (notifications.isEmpty) {
            return const Center(child: Text('No notifications yet.'));
          }
          return Column(
            children: [
              if (notifications.any((notification) => !notification.isRead))
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () => service.markAllRead(user, notifications),
                    icon: const Icon(Icons.done_all),
                    label: const Text('Mark all read'),
                  ),
                ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: notifications.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final notification = notifications[index];
                    return Material(
                      color: notification.isRead
                          ? Colors.white
                          : AppColors.paleGreen,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: AppColors.line),
                      ),
                      child: ListTile(
                        leading: Icon(
                          notification.isRead
                              ? Icons.notifications_none
                              : Icons.notifications_active_outlined,
                          color: AppColors.green,
                        ),
                        title: Text(
                          notification.title,
                          style: TextStyle(
                            fontWeight: notification.isRead
                                ? FontWeight.w600
                                : FontWeight.w900,
                          ),
                        ),
                        subtitle: Text(notification.body),
                        trailing: notification.orderId.isEmpty
                            ? null
                            : const Icon(Icons.chevron_right),
                        onTap: () async {
                          await service.markRead(user, notification.id);
                          if (!context.mounted ||
                              notification.orderId.isEmpty) {
                            return;
                          }
                          await Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => OrderWorkspaceScreen(
                                user: user,
                                orderId: notification.orderId,
                                database: db,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
