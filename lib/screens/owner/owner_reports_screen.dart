import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/daily_transaction.dart';
import '../supervisor/daily_transaction_submitted_screen.dart';

class OwnerReportsScreen extends StatefulWidget {
  const OwnerReportsScreen({super.key});
  @override
  State<OwnerReportsScreen> createState() => _OwnerReportsScreenState();
}

class _OwnerReportsScreenState extends State<OwnerReportsScreen> {
  DateTime date = DateTime.now();
  @override
  Widget build(BuildContext context) {
    final day = date.toIso8601String().substring(0, 10);
    return Scaffold(
      appBar: AppBar(title: const Text('Daily Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListTile(
            title: Text(day),
            trailing: const Icon(Icons.calendar_month),
            onTap: () async {
              final d = await showDatePicker(
                context: context,
                initialDate: date,
                firstDate: DateTime(2020),
                lastDate: DateTime(2100),
              );
              if (d != null) setState(() => date = d);
            },
          ),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('daily_transactions')
                .where('date', isEqualTo: day)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('Unable to load sales.');
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final docs = snapshot.data!.docs;
              final sales = docs.fold<double>(
                0,
                (total, d) =>
                    total +
                    (d.data()['demo'] == true
                        ? 0
                        : d.data()['total_sales'] as num? ?? 0),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Sales: RM ${sales.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text('${docs.length} reports submitted'),
                  for (final d in docs)
                    ListTile(
                      title: Text(
                        '${d.data()['branch_id']} / ${d.data()['shift'] ?? 'Daily'}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      subtitle: Text('RM ${d.data()['total_sales']}'),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => DailyTransactionSubmittedScreen(
                            transaction: DailyTransaction.fromMap(
                              d.id,
                              d.data(),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
          const Divider(height: 32),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: FirebaseFirestore.instance
                .collection('branch_orders')
                .where('date', isEqualTo: day)
                .snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Unable to load purchases.');
              }
              if (!snapshot.hasData) return const LinearProgressIndicator();
              final docs = snapshot.data!.docs;
              final spent = docs.fold<double>(
                0,
                (total, d) =>
                    total +
                    (d.data()['demo'] == true
                        ? 0
                        : d.data()['payment'] as num? ?? 0),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Driver payments: RM ${spent.toStringAsFixed(2)}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    '${docs.where((d) => d.data()['status'] == 'completed').length} completed / ${docs.length} orders',
                  ),
                  for (final d in docs)
                    ListTile(
                      title: Text('${d.data()['branch_id']}'),
                      subtitle: Text('${d.data()['status']}'),
                      trailing: Text('RM ${d.data()['payment'] ?? 0}'),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
