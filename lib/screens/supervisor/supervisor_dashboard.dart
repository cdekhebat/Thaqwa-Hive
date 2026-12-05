import 'package:lucide_icons/lucide_icons.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';

import '../../models/app_user.dart';
import '../../models/branch_order.dart';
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
    this.database,
  });

  final AppUser user;
  final AuthService auth;
  final ItemService itemService;
  final OrderService orderService;
  final DailyTransactionService dailyTransactionService;
  final FirebaseFirestore? database;

  @override
  State<SupervisorDashboard> createState() => _SupervisorDashboardState();
}

class _SupervisorDashboardState extends State<SupervisorDashboard> {
  final dismissedVerifiedOrders = <String>{};
  StreamSubscription<String>? branchSubscription;
  String? branchLabel;
  late final Stream<List<BranchOrder>> verifiedOrders;

  @override
  void initState() {
    super.initState();
    verifiedOrders = widget.orderService.verifiedBranchOrders(
      widget.user.branchId,
    );
    branchSubscription = widget.itemService
        .branchLabel(widget.user.branchId)
        .listen((label) {
          if (mounted) setState(() => branchLabel = label);
        }, onError: (_) {});
  }

  @override
  void dispose() {
    branchSubscription?.cancel();
    super.dispose();
  }

  void _dismissVerified(Iterable<String> orderIds) {
    setState(() => dismissedVerifiedOrders.addAll(orderIds));
  }

  @override
  Widget build(BuildContext context) {
    return AppShell(
      title: 'Supervisor',
      subtitle: branchLabel ?? widget.user.branchId,
      onLogout: widget.auth.logout,
      actions: [NotificationBell(user: widget.user, database: widget.database)],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StreamBuilder(
            stream: verifiedOrders,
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
                          settings: rememberedPage('sv_orders'),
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
                          const Icon(LucideIcons.bellRing),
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
                            icon: const Icon(LucideIcons.x),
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
          Text('Orders', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 10),
          ElevatedButton.icon(
            icon: const Icon(LucideIcons.shoppingCart),
            label: const Text('Create Branch Order'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  settings: rememberedPage('sv_new_order'),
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
            icon: const Icon(LucideIcons.receipt),
            label: const Text('Order History'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  settings: rememberedPage('sv_orders'),
                  builder: (_) => OrderHistoryScreen(
                    user: widget.user,
                    orderService: widget.orderService,
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Text(
            'Daily transactions',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            icon: const Icon(LucideIcons.banknote),
            label: const Text('Daily Sales Form'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  settings: rememberedPage('sv_daily_form'),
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
            icon: const Icon(LucideIcons.clipboardCheck),
            label: const Text('Daily Transaction History'),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  settings: rememberedPage('sv_daily_history'),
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
