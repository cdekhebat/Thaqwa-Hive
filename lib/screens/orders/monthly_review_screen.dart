import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../widgets/order_components.dart';

class MonthlyReviewScreen extends StatefulWidget {
  const MonthlyReviewScreen({super.key, this.database});

  final FirebaseFirestore? database;

  @override
  State<MonthlyReviewScreen> createState() => _MonthlyReviewScreenState();
}

class _MonthlyReviewScreenState extends State<MonthlyReviewScreen> {
  static const suppliers = ['Pasar', 'Balaji', 'Admin Store'];

  late final FirebaseFirestore db;
  late Future<_MonthlyReviewData> report;
  late String month;
  String? branchId;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    month = _monthKey(DateTime.now());
    report = _load();
  }

  void _refresh() => setState(() => report = _load());

  Future<_MonthlyReviewData> _load() async {
    final branchSnapshot = await db.collection('branches').get();
    final branches =
        branchSnapshot.docs
            .map(
              (doc) => _BranchOption(doc.id, '${doc.data()['name'] ?? doc.id}'),
            )
            .toList()
          ..sort((a, b) => a.name.compareTo(b.name));
    final ordersSnapshot = await db.collection('branch_orders').get();
    final monthOrders = ordersSnapshot.docs
        .where((doc) => '${doc.data()['date'] ?? ''}'.startsWith(month))
        .toList();
    final availableIds = monthOrders
        .map((doc) => '${doc.data()['branch_id'] ?? ''}')
        .toSet();
    final visibleBranches = branches
        .where((branch) => availableIds.contains(branch.id))
        .toList();
    final choices = visibleBranches.isNotEmpty ? visibleBranches : branches;
    final selected = choices.any((branch) => branch.id == branchId)
        ? branchId!
        : choices.isEmpty
        ? ''
        : choices.first.id;
    branchId = selected;

    final result = {
      for (final supplier in suppliers) supplier: <_MonthlyOrder>[],
    };
    for (final orderDoc in monthOrders.where(
      (doc) => '${doc.data()['branch_id'] ?? ''}' == selected,
    )) {
      final itemSnapshot = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: orderDoc.id)
          .get();
      for (final supplier in suppliers) {
        final lines =
            itemSnapshot.docs
                .where((doc) => '${doc.data()['supplier']}' == supplier)
                .map((doc) => _MonthlyLine(doc.id, doc.data()))
                .toList()
              ..sort((a, b) => a.name.compareTo(b.name));
        if (lines.isNotEmpty) {
          result[supplier]!.add(
            _MonthlyOrder(orderDoc.id, orderDoc.data(), lines),
          );
        }
      }
    }
    for (final orders in result.values) {
      orders.sort((a, b) => b.date.compareTo(a.date));
    }
    return _MonthlyReviewData(choices, selected, result);
  }

  Future<void> _selectMonth() async {
    final parts = month.split('-').map(int.parse).toList();
    final selected = await showDatePicker(
      context: context,
      initialDate: DateTime(parts[0], parts[1]),
      firstDate: DateTime(2024),
      lastDate: DateTime(DateTime.now().year + 2, 12, 31),
      helpText: 'Select review month',
    );
    if (selected == null) return;
    month = _monthKey(selected);
    branchId = null;
    _refresh();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: suppliers.length,
    child: Scaffold(
      appBar: AppBar(title: const Text('Monthly Branch Review')),
      body: ResponsiveContent(
        child: FutureBuilder<_MonthlyReviewData>(
          future: report,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return Center(
                child: TextButton.icon(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh),
                  label: Text('Could not load review: ${snapshot.error}'),
                ),
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _selectMonth,
                          icon: const Icon(Icons.calendar_month),
                          label: Text(month),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: data.selectedBranch.isEmpty
                              ? null
                              : data.selectedBranch,
                          decoration: const InputDecoration(
                            labelText: 'Branch',
                          ),
                          items: [
                            for (final branch in data.branches)
                              DropdownMenuItem(
                                value: branch.id,
                                child: Text(
                                  branch.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (value) {
                            branchId = value;
                            _refresh();
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const Material(
                  color: Colors.white,
                  child: TabBar(
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: [
                      Tab(text: 'Pasar'),
                      Tab(text: 'Balaji'),
                      Tab(text: 'Admin Store'),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      for (final supplier in suppliers)
                        _SupplierMonthList(
                          supplier: supplier,
                          orders: data.orders[supplier]!,
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  static String _monthKey(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}';
}

class _SupplierMonthList extends StatelessWidget {
  const _SupplierMonthList({required this.supplier, required this.orders});

  final String supplier;
  final List<_MonthlyOrder> orders;

  @override
  Widget build(BuildContext context) {
    if (orders.isEmpty) {
      return Center(
        child: Text('No $supplier orders for this branch and month.'),
      );
    }
    final totals = <String, _MonthlyItemTotal>{};
    for (final order in orders) {
      for (final line in order.lines) {
        final key = '${line.id}/${line.unit}';
        totals.update(
          key,
          (total) => total.add(line),
          ifAbsent: () => _MonthlyItemTotal.fromLine(line),
        );
      }
    }
    final itemTotals = totals.values.toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        const OrderSectionLabel('Monthly item totals'),
        for (final total in itemTotals)
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            title: Text(
              total.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              'Requested ${_quantity(total.requested)} | '
              'Delivered ${_quantity(total.delivered)}',
            ),
            trailing: Text(
              '${_quantity(total.approved)} ${total.unit}',
              style: const TextStyle(
                color: AppColors.green,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        const OrderSectionLabel('Individual orders'),
        for (final order in orders)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ExpansionTile(
              shape: const Border(),
              collapsedShape: const Border(),
              title: Text(
                order.date,
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text('Order ${order.id}'),
              trailing: OrderStatusChip(status: order.status),
              children: [
                for (final line in order.lines)
                  ListTile(
                    dense: true,
                    title: Text(line.name),
                    subtitle: Text(
                      'Requested ${_quantity(line.requested)} | '
                      'Delivered ${_quantity(line.delivered)}',
                    ),
                    trailing: Text(
                      '${_quantity(line.approved)} ${line.unit}',
                      style: const TextStyle(
                        color: AppColors.green,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MonthlyReviewData {
  const _MonthlyReviewData(this.branches, this.selectedBranch, this.orders);

  final List<_BranchOption> branches;
  final String selectedBranch;
  final Map<String, List<_MonthlyOrder>> orders;
}

class _BranchOption {
  const _BranchOption(this.id, this.name);
  final String id;
  final String name;
}

class _MonthlyOrder {
  _MonthlyOrder(this.id, Map<String, dynamic> data, this.lines)
    : date = '${data['date'] ?? ''}',
      status = '${data['status'] ?? 'pending'}';

  final String id;
  final String date;
  final String status;
  final List<_MonthlyLine> lines;
}

class _MonthlyLine {
  _MonthlyLine(this.id, Map<String, dynamic> data)
    : name = '${data['item_name'] ?? 'Item'}',
      unit = '${data['unit_type'] ?? 'unit'}',
      requested = (data['requested_qty'] as num? ?? 0).toDouble(),
      approved = (data['approved_qty'] as num? ?? 0).toDouble(),
      delivered = (data['delivered_qty'] as num? ?? 0).toDouble();

  final String id;
  final String name;
  final String unit;
  final double requested;
  final double approved;
  final double delivered;
}

class _MonthlyItemTotal {
  const _MonthlyItemTotal({
    required this.name,
    required this.unit,
    required this.requested,
    required this.approved,
    required this.delivered,
  });

  factory _MonthlyItemTotal.fromLine(_MonthlyLine line) => _MonthlyItemTotal(
    name: line.name,
    unit: line.unit,
    requested: line.requested,
    approved: line.approved,
    delivered: line.delivered,
  );

  final String name;
  final String unit;
  final double requested;
  final double approved;
  final double delivered;

  _MonthlyItemTotal add(_MonthlyLine line) => _MonthlyItemTotal(
    name: name,
    unit: unit,
    requested: requested + line.requested,
    approved: approved + line.approved,
    delivered: delivered + line.delivered,
  );
}

String _quantity(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value.toStringAsFixed(2);
