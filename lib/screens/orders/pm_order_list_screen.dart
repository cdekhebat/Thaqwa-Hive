import 'package:lucide_icons/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';
import '../../core/order_label.dart';
import '../../core/branch_label.dart';

import '../../core/responsive.dart';
import '../../models/app_user.dart';
import '../../models/branch_order.dart';
import '../../services/order_service.dart';
import '../../widgets/order_components.dart';
import 'order_workspace_screen.dart';

class PmOrderListScreen extends StatefulWidget {
  const PmOrderListScreen({super.key, required this.user, this.database});
  final AppUser user;
  final FirebaseFirestore? database;

  @override
  State<PmOrderListScreen> createState() => _PmOrderListScreenState();
}

class _PmOrderListScreenState extends State<PmOrderListScreen> {
  late final Stream<List<BranchOrder>> orders;
  DateTime? selectedDate;
  String status = 'all';
  String query = '';
  Map<String, String> branchNames = {};

  @override
  void initState() {
    super.initState();
    orders = OrderService(
      widget.database ?? FirebaseFirestore.instance,
    ).allBranchOrders();
    (widget.database ?? FirebaseFirestore.instance)
        .collection('branches')
        .get()
        .then((snapshot) {
          if (mounted) {
            setState(
              () => branchNames = {
                for (final doc in snapshot.docs)
                  doc.id: '${doc.data()['name'] ?? ''}',
              },
            );
          }
        })
        .catchError((Object _) {});
  }

  String dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> pickDate() async {
    final now = DateTime.now();
    final selected = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (selected != null && mounted) setState(() => selectedDate = selected);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Order list')),
    body: ResponsiveContent(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: pickDate,
                    icon: const Icon(LucideIcons.calendarDays),
                    label: Text(
                      selectedDate == null
                          ? 'Choose date'
                          : dateKey(selectedDate!),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: const Text('All dates'),
                  selected: selectedDate == null,
                  onSelected: (value) => setState(
                    () => selectedDate = value
                        ? null
                        : DateUtils.dateOnly(DateTime.now()),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(LucideIcons.search),
                hintText: 'Search branch, date or order',
              ),
              onChanged: (value) =>
                  setState(() => query = value.trim().toLowerCase()),
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
            child: Row(
              children: [
                for (final value in [
                  'all',
                  'pending',
                  'verified',
                  'assigned',
                  'collected',
                  'completed',
                  'rejected',
                  'cancelled',
                  'adjusted',
                ])
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: ChoiceChip(
                      label: Text(value.toUpperCase()),
                      selected: status == value,
                      selectedColor: Theme.of(
                        context,
                      ).colorScheme.secondaryContainer,
                      labelStyle: TextStyle(
                        color: status == value
                            ? Theme.of(context).colorScheme.onSecondaryContainer
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                      onSelected: (_) => setState(() => status = value),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<BranchOrder>>(
              stream: orders,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Text('Could not load orders: ${snapshot.error}'),
                  );
                }
                if (!snapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final visible =
                    snapshot.data!
                        .where(
                          (order) =>
                              (selectedDate == null ||
                                  order.date == dateKey(selectedDate!)) &&
                              (status == 'all' ||
                                  (status == 'adjusted'
                                      ? order.adjusted
                                      : order.status == status)) &&
                              '${branchNameOnly(order.branchId, branchNames[order.branchId])} ${order.branchId} ${order.date} ${order.id} ${order.destination}'
                                  .toLowerCase()
                                  .contains(query),
                        )
                        .toList()
                      ..sort((a, b) {
                        final branch = a.branchId.compareTo(b.branchId);
                        return branch != 0 ? branch : b.date.compareTo(a.date);
                      });
                if (visible.isEmpty) {
                  return const Center(
                    child: Text('No orders match the selected filters.'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  itemCount: visible.length,
                  itemBuilder: (context, index) {
                    final order = visible[index];
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (index == 0 ||
                            visible[index - 1].branchId != order.branchId)
                          OrderSectionLabel(
                            branchNameOnly(
                              order.branchId,
                              branchNames[order.branchId],
                            ),
                          ),
                        OrderListRow(
                          key: Key('order-row-${order.id}'),
                          title: branchNameOnly(
                            order.branchId,
                            branchNames[order.branchId],
                          ),
                          subtitle: orderDetails([
                            order.date,
                            order.destination,
                            order.createdAtText,
                          ]),
                          status: order.status,
                          adjusted: order.adjusted,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              settings: rememberedPage('order', {
                                'id': order.id,
                              }),
                              builder: (_) => OrderWorkspaceScreen(
                                user: widget.user,
                                orderId: order.id,
                                database: widget.database,
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}
