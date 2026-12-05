import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../core/page_restore_observer.dart';
import '../../core/order_label.dart';
import '../../core/history_errors.dart';

import '../../models/app_user.dart';
import '../../models/branch_order.dart';
import '../../services/order_service.dart';
import '../../widgets/order_components.dart';
import 'order_detail_screen.dart';

class OrderHistoryScreen extends StatefulWidget {
  const OrderHistoryScreen({
    super.key,
    required this.user,
    required this.orderService,
  });

  final AppUser user;
  final OrderService orderService;

  @override
  State<OrderHistoryScreen> createState() => _OrderHistoryScreenState();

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
}

class _OrderHistoryScreenState extends State<OrderHistoryScreen> {
  final orders = <BranchOrder>[];
  DocumentSnapshot<Map<String, dynamic>>? cursor;
  bool loading = false, hasMore = false, legacy = false;
  DateTime? selectedDate = DateUtils.dateOnly(DateTime.now());
  Object? error;
  int generation = 0;
  late final Stream<List<BranchOrder>> legacyOrders;

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      selectedDate = DateUtils.dateOnly(picked);
      legacy = false;
    });
    await _load(reset: true);
  }

  void _setAllDates(bool value) {
    setState(() {
      selectedDate = value ? null : DateUtils.dateOnly(DateTime.now());
      legacy = false;
    });
    _load(reset: true);
  }

  @override
  void initState() {
    super.initState();
    legacyOrders = widget.orderService.branchOrders(widget.user.branchId);
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (loading && !reset) return;
    if (reset) generation++;
    final request = generation;
    setState(() {
      loading = true;
      error = null;
      if (reset) {
        orders.clear();
        cursor = null;
        hasMore = false;
      }
    });
    try {
      final page = await widget.orderService.branchOrderPage(
        widget.user.branchId,
        after: cursor,
        date: selectedDate == null ? null : _dateKey(selectedDate!),
      );
      if (!mounted || request != generation) return;
      setState(() {
        orders.addAll(page.items);
        cursor = page.cursor;
        hasMore = page.hasMore;
      });
    } catch (e) {
      if (mounted && request == generation) {
        if (orders.isEmpty) {
          setState(() => error = e);
        } else {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(historyErrorMessage(e))));
        }
      }
    } finally {
      if (mounted && request == generation) setState(() => loading = false);
    }
  }

  Future<void> _refreshOrder(String id) async {
    if (legacy) return;
    try {
      final latest = await widget.orderService.branchOrder(
        widget.user.branchId,
        id,
      );
      if (!mounted) return;
      final index = orders.indexWhere((order) => order.id == id);
      if (index < 0) return;
      setState(() {
        if (latest == null ||
            latest.date.isEmpty ||
            (selectedDate != null && latest.date != _dateKey(selectedDate!))) {
          orders.removeAt(index);
        } else {
          orders[index] = latest;
          orders.sort((a, b) {
            final byDate = b.date.compareTo(a.date);
            return byDate != 0 ? byDate : b.id.compareTo(a.id);
          });
        }
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not refresh this order. Use Refresh to try again.',
            ),
          ),
        );
      }
    }
  }

  Widget _lists(List<BranchOrder> loaded) => Column(
    children: [
      if (!legacy)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            hasMore
                ? 'Status filters cover loaded orders.'
                : selectedDate == null
                ? 'All dated orders.'
                : 'Orders for ${_dateKey(selectedDate!)}.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      if (legacy)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Text(
            'All records, including undated orders. This view may be slower.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
      Expanded(
        child: TabBarView(
          children: [
            for (final filter in OrderHistoryScreen.filters)
              _OrderList(
                orders: filter.status == null
                    ? loaded
                    : loaded
                          .where(
                            (order) => filter.status == 'adjusted'
                                ? order.adjusted
                                : order.status == filter.status,
                          )
                          .toList(),
                emptyText: filter.status == null
                    ? (legacy
                          ? 'No branch orders yet.'
                          : 'No dated orders found.')
                    : 'No ${filter.label.toLowerCase()} orders${hasMore && !legacy ? ' in loaded records' : ''}.',
                user: widget.user,
                orderService: widget.orderService,
                showMore: !legacy && hasMore,
                loadingMore: loading,
                onMore: _load,
                onReturn: _refreshOrder,
                dateSelected: selectedDate != null,
              ),
          ],
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: OrderHistoryScreen.filters.length,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('Order History'),
          actions: [
            if (!legacy)
              IconButton(
                tooltip: 'Refresh',
                onPressed: () => _load(reset: true),
                icon: const Icon(LucideIcons.refreshCw),
              ),
            PopupMenuButton<String>(
              tooltip: 'History options',
              onSelected: (value) {
                setState(() {
                  legacy = value == 'legacy';
                  selectedDate = null;
                });
                if (!legacy) _load(reset: true);
              },
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: 'recent',
                  child: Text('Recent orders'),
                ),
                const PopupMenuItem(
                  value: 'legacy',
                  child: Text('All records, including undated'),
                ),
              ],
            ),
          ],
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(110),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(LucideIcons.calendarDays),
                          label: Text(
                            selectedDate == null
                                ? 'Choose date'
                                : (DateUtils.isSameDay(
                                        selectedDate,
                                        DateTime.now(),
                                      )
                                      ? 'Today · ${_dateKey(selectedDate!)}'
                                      : _dateKey(selectedDate!)),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('All dates'),
                        selected: selectedDate == null,
                        onSelected: _setAllDates,
                      ),
                    ],
                  ),
                ),
                TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  tabs: [
                    for (final filter in OrderHistoryScreen.filters)
                      Tab(text: filter.label),
                  ],
                ),
              ],
            ),
          ),
        ),
        body: legacy
            ? StreamBuilder<List<BranchOrder>>(
                stream: legacyOrders,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _MessageBox(
                      text: 'Unable to load orders: ${snapshot.error}',
                    );
                  }
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  return _lists(snapshot.data ?? []);
                },
              )
            : error != null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24),
                      child: Text(
                        historyErrorMessage(error),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: () => _load(reset: true),
                      child: const Text('Retry'),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        legacy = true;
                        selectedDate = null;
                      }),
                      child: const Text('Open all records'),
                    ),
                  ],
                ),
              )
            : loading && orders.isEmpty
            ? const Center(child: CircularProgressIndicator())
            : _lists(orders),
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
    required this.showMore,
    required this.loadingMore,
    required this.onMore,
    required this.onReturn,
    required this.dateSelected,
  });

  final List<BranchOrder> orders;
  final String emptyText;
  final AppUser user;
  final OrderService orderService;
  final bool showMore;
  final bool loadingMore;
  final VoidCallback onMore;
  final Future<void> Function(String) onReturn;
  final bool dateSelected;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty && !showMore) return _MessageBox(text: emptyText);
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: orders.length + (showMore ? 1 : 0),
      itemBuilder: (context, index) => index == orders.length
          ? Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                children: [
                  if (orders.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(emptyText),
                    ),
                  OutlinedButton(
                    onPressed: loadingMore ? null : onMore,
                    child: Text(
                      loadingMore
                          ? 'Loading...'
                          : dateSelected
                          ? 'Load more orders'
                          : 'Load older orders',
                    ),
                  ),
                ],
              ),
            )
          : _OrderRow(
              order: orders[index],
              onTap: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(
                    settings: rememberedPage('order', {'id': orders[index].id}),
                    builder: (_) => OrderDetailScreen(
                      user: user,
                      order: orders[index],
                      orderService: orderService,
                    ),
                  ),
                );
                await onReturn(orders[index].id);
              },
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
