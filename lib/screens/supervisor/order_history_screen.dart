import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';
import '../../core/order_label.dart';

import '../../models/app_user.dart';
import '../../models/branch_order.dart';
import '../../services/order_service.dart';
import '../../widgets/order_components.dart';
import 'order_detail_screen.dart';

class OrderHistoryScreen extends StatelessWidget {
  const OrderHistoryScreen({
    super.key,
    required this.user,
    required this.orderService,
  });

  final AppUser user;
  final OrderService orderService;

  static const filters = <_OrderFilter>[
    _OrderFilter('All'),
    _OrderFilter('Submitted', 'pending'),
    _OrderFilter('Verified', 'verified'),
    _OrderFilter('Assigned', 'assigned'),
    _OrderFilter('Collected', 'collected'),
    _OrderFilter('Completed', 'completed'),
    _OrderFilter('Rejected', 'rejected'),
    _OrderFilter('Cancelled', 'cancelled'),
    _OrderFilter('Adjusted', 'adjusted'),
  ];

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: filters.length,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('Order History'),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final filter in filters) Tab(text: filter.label)],
          ),
        ),
        body: StreamBuilder<List<BranchOrder>>(
          stream: orderService.branchOrders(user.branchId),
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return _MessageBox(
                text: 'Unable to load orders: ${snapshot.error}',
              );
            }
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }
            final orders = snapshot.data ?? [];
            return TabBarView(
              children: [
                for (final filter in filters)
                  _OrderList(
                    orders: filter.status == null
                        ? orders
                        : orders
                              .where(
                                (order) => filter.status == 'adjusted'
                                    ? order.adjusted
                                    : order.status == filter.status,
                              )
                              .toList(),
                    emptyText: filter.status == null
                        ? 'No branch orders yet.'
                        : 'No ${filter.label.toLowerCase()} orders.',
                    user: user,
                    orderService: orderService,
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _OrderFilter {
  const _OrderFilter(this.label, [this.status]);

  final String label;
  final String? status;
}

class _OrderList extends StatelessWidget {
  const _OrderList({
    required this.orders,
    required this.emptyText,
    required this.user,
    required this.orderService,
  });

  final List<BranchOrder> orders;
  final String emptyText;
  final AppUser user;
  final OrderService orderService;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) return _MessageBox(text: emptyText);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length,
      itemBuilder: (context, index) => _OrderRow(
        order: orders[index],
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute(
            settings: rememberedPage('order', {'id': orders[index].id}),
            builder: (_) => OrderDetailScreen(
              user: user,
              order: orders[index],
              orderService: orderService,
            ),
          ),
        ),
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({required this.order, required this.onTap});

  final BranchOrder order;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OrderListRow(
      key: Key('order-row-${order.id}'),
      title: order.date.isEmpty ? 'No date' : order.date,
      subtitle: orderDetails([
        order.destination.isEmpty ? 'Branch order' : order.destination,
        order.createdAtText,
      ]),
      status: order.status,
      adjusted: order.adjusted,
      onTap: onTap,
    );
  }
}

class _MessageBox extends StatelessWidget {
  const _MessageBox({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(text, textAlign: TextAlign.center),
      ),
    );
  }
}
