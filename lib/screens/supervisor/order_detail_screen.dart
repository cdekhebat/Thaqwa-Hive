import 'package:flutter/material.dart';
import '../../models/app_user.dart';
import '../../models/branch_order.dart';
import '../../services/order_service.dart';
import '../orders/order_workspace_screen.dart';

class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({
    super.key,
    required this.user,
    required this.order,
    required this.orderService,
  });
  final AppUser user;
  final BranchOrder order;
  final OrderService orderService;

  @override
  Widget build(BuildContext context) => OrderWorkspaceScreen(
    user: user,
    orderId: order.id,
    database: orderService.database,
  );
}
