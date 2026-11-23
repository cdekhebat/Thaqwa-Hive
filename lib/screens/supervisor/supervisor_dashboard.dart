import 'package:flutter/material.dart';

import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/daily_transaction_service.dart';
import '../../services/item_service.dart';
import '../../services/order_service.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/notification_bell.dart';
import 'daily_transaction_history_screen.dart';
import 'daily_transaction_screen.dart';
import 'order_history_screen.dart';
import 'supervisor_order_screen.dart';

class SupervisorDashboard extends StatefulWidget {
  const SupervisorDashboard({
    super.key,
    required this.user,
    required this.auth,
    required this.itemService,
    required this.orderService,
    required this.dailyTransactionService,
  });

  final AppUser user;
  final AuthService auth;
  final ItemService itemService;
  final OrderService orderService;
  final DailyTransactionService dailyTransactionService;

  @override
  State<SupervisorDashboard> createState() => _SupervisorDashboardState();
}

class _SupervisorDashboardState extends State<SupervisorDashboard> {
  final dismissedVerifiedOrders = <String>{};

  void _dismissVerified(Iterable<String> orderIds) {
    setState(() => dismissedVerifiedOrders.addAll(orderIds));
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'Supervisor',
      subtitle: widget.user.branchId,
      onLogout: widget.auth.logout,
      actions: [NotificationBell(user: widget.user)],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StreamBuilder(
            stream: widget.orderService.branchOrders(widget.user.branchId),
            builder: (context, snapshot) {
              final verified =
                  snapshot.data
                      ?.where(
                        (order) =>
                            order.status == 'verified' &&
                            !dismissedVerifiedOrders.contains(order.id),
                      )
                      .toList() ??
                  const [];
              if (verified.isEmpty) return const SizedBox.shrink();
              final orderIds = verified.map((order) => order.id);
              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Material(
                  color: Theme.of(context).colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      _dismissVerified(orderIds);
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) => OrderHistoryScreen(
                            user: widget.user,
                            orderService: widget.orderService,
                          ),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.notifications_active_outlined),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              verified.length == 1
                                  ? '1 order was verified. Awaiting purchase and delivery.'
                                  : '${verified.length} orders were verified. Awaiting purchase and delivery.',
                            ),
                          ),
                          IconButton(
                            tooltip: 'Dismiss',
                            visualDensity: VisualDensity.compact,
                            icon: const Icon(Icons.close),
                            onPressed: () => _dismissVerified(orderIds),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          ElevatedButton.icon(
            icon: const Icon(Icons.add_shopping_cart),
            label: const Text('Create Branch Order'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => SupervisorOrderScreen(
                    user: widget.user,
                    itemService: widget.itemService,
                    orderService: widget.orderService,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.receipt_long),
            label: const Text('Order History'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => OrderHistoryScreen(
                    user: widget.user,
                    orderService: widget.orderService,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.payments),
            label: const Text('Daily Sales Form'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DailyTransactionScreen(
                    user: widget.user,
                    service: widget.dailyTransactionService,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            icon: const Icon(Icons.fact_check_outlined),
            label: const Text('Daily Transaction History'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => DailyTransactionHistoryScreen(
                    user: widget.user,
                    service: widget.dailyTransactionService,
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}
