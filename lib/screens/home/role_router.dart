import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/daily_transaction_service.dart';
import '../../services/item_service.dart';
import '../../services/order_service.dart';
import '../../services/notification_service.dart';
import '../owner/owner_dashboard.dart';
import '../supervisor/supervisor_dashboard.dart';
import '../orders/operations_dashboard.dart';

class RoleRouter extends StatelessWidget {
  const RoleRouter({super.key, required this.user, required this.auth});

  final AppUser user;
  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    NotificationService.instance.configureFor(user).ignore();
    final db = FirebaseFirestore.instance;
    if (user.role.toLowerCase() == 'owner') {
      return OwnerDashboard(
        user: user,
        auth: auth,
        itemService: ItemService(db),
      );
    }
    if (user.role.toLowerCase() == 'sv') {
      return SupervisorDashboard(
        user: user,
        auth: auth,
        itemService: ItemService(db),
        orderService: OrderService(db),
        dailyTransactionService: DailyTransactionService(db),
      );
    }
    if (user.role == 'PM' || user.role == 'Driver') {
      return OperationsDashboard(user: user, auth: auth);
    }
    return Scaffold(
      appBar: AppBar(title: Text(user.role)),
      body: const Center(
        child: Text('Your account needs an assigned role. Contact admin.'),
      ),
    );
  }
}
