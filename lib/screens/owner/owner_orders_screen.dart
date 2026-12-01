import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/order_label.dart';
import '../../core/branch_label.dart';
import '../../core/order_quantities.dart';

import '../../core/responsive.dart';
import '../../widgets/order_components.dart';

class OwnerOrdersScreen extends StatefulWidget {
  const OwnerOrdersScreen({super.key, this.database});
  final FirebaseFirestore? database;

  @override
  State<OwnerOrdersScreen> createState() => _OwnerOrdersScreenState();
}

class _OwnerOrdersScreenState extends State<OwnerOrdersScreen> {
  late final FirebaseFirestore db;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> orders;
  String status = 'all';
  String query = '';
  Map<String, String> branchNames = {};
  DateTime? date = DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    orders = db.collection('branch_orders').snapshots();
    db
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

  String dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> selectDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: date ?? DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
    );
    if (mounted && selected != null) setState(() => date = selected);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Orders and deliveries')),
    body: ResponsiveContent(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: selectDate,
                        icon: const Icon(Icons.calendar_today_outlined),
                        label: Text(
                          date == null ? 'All dates' : dateKey(date!),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilterChip(
                      label: const Text('All dates'),
                      selected: date == null,
                      onSelected: (value) => setState(
                        () => date = value
                            ? null
                            : DateUtils.dateOnly(DateTime.now()),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search branch, date or order',
                  ),
                  onChanged: (value) =>
                      setState(() => query = value.trim().toLowerCase()),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: status,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: [
                    for (final value in [
                      'all',
                      'pending',
                      'verified',
                      'assigned',
                      'collected',
                      'completed',
                      'rejected',
                      'cancelled',
                    ])
                      DropdownMenuItem(
                        value: value,
                        child: Text(
                          value == 'all'
                              ? 'All statuses'
                              : value[0].toUpperCase() + value.substring(1),
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => status = value ?? 'all'),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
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
                final docs =
                    snapshot.data!.docs.where((doc) {
                      final data = doc.data();
                      return (date == null || data['date'] == dateKey(date!)) &&
                          (status == 'all' || data['status'] == status) &&
                          '${branchNameOnly('${data['branch_id'] ?? ''}', branchNames['${data['branch_id'] ?? ''}'])} ${data['branch_id'] ?? ''} ${data['date'] ?? ''} ${doc.id}'
                              .toLowerCase()
                              .contains(query);
                    }).toList()..sort(
                      (a, b) => '${b.data()['date'] ?? ''}'.compareTo(
                        '${a.data()['date'] ?? ''}',
                      ),
                    );
                if (docs.isEmpty) {
                  return const Center(
                    child: Text('No orders match the selected filters.'),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  itemCount: docs.length,
                  itemBuilder: (context, index) {
                    final doc = docs[index], data = doc.data();
                    return OrderListRow(
                      key: Key('order-row-${doc.id}'),
                      title: branchNameOnly(
                        '${data['branch_id'] ?? ''}',
                        branchNames['${data['branch_id'] ?? ''}'],
                      ),
                      subtitle: orderDetails([
                        '${data['date'] ?? ''}',
                        '${data['destination'] ?? ''}',
                        orderTimeLabel(data['created_at']),
                      ]),
                      status: '${data['status'] ?? ''}',
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _OwnerOrderDetail(
                            database: db,
                            order: doc,
                            branchName: branchNameOnly(
                              '${data['branch_id'] ?? ''}',
                              branchNames['${data['branch_id'] ?? ''}'],
                            ),
                          ),
                        ),
                      ),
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

class _OwnerOrderDetail extends StatelessWidget {
  const _OwnerOrderDetail({
    required this.database,
    required this.order,
    required this.branchName,
  });
  final FirebaseFirestore database;
  final QueryDocumentSnapshot<Map<String, dynamic>> order;
  final String branchName;

  @override
  Widget build(BuildContext context) {
    final data = order.data();
    return Scaffold(
      appBar: AppBar(title: const Text('Order details')),
      body: ResponsiveContent(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: OrderHeaderPanel(
                title: branchName,
                subtitle: orderDetails([
                  '${data['date'] ?? ''}',
                  '${data['destination'] ?? ''}',
                  orderTimeLabel(data['created_at']),
                ]),
                status: '${data['status'] ?? ''}',
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: database
                    .collection('order_items')
                    .where('branch_order_id', isEqualTo: order.id)
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text('Could not load items: ${snapshot.error}'),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final items = snapshot.data!.docs.toList()
                    ..sort(
                      (a, b) => '${a.data()['item_name'] ?? ''}'.compareTo(
                        '${b.data()['item_name'] ?? ''}',
                      ),
                    );
                  if (items.isEmpty) {
                    return const Center(child: Text('No items in this order.'));
                  }
                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    itemCount: items.length,
                    itemBuilder: (context, index) {
                      final item = items[index].data();
                      final unit = '${item['unit_type'] ?? ''}';
                      return ListTile(
                        title: Text('${item['item_name'] ?? 'Item'}'),
                        subtitle: Text(
                          '${item['supplier'] ?? ''} | Approved: ${item['approved_qty'] ?? 0} $unit\nDriver delivered: ${item['delivered_qty'] ?? 0} ${item['delivered_unit'] ?? unit}\nFinal received: ${finalReceivedQuantity(item)} ${finalReceivedUnit(item)}',
                        ),
                        isThreeLine: true,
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
}
