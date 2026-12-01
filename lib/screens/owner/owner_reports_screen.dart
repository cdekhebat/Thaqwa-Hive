import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../models/daily_transaction.dart';
import '../supervisor/daily_transaction_submitted_screen.dart';

class OwnerReportsScreen extends StatefulWidget {
  const OwnerReportsScreen({super.key, this.database});
  final FirebaseFirestore? database;
  @override
  State<OwnerReportsScreen> createState() => _OwnerReportsScreenState();
}

class _OwnerReportsScreenState extends State<OwnerReportsScreen> {
  late final FirebaseFirestore db;
  late final Future<QuerySnapshot<Map<String, dynamic>>> branches;
  late DateTimeRange period;
  String branch = '';
  String group = 'Date';
  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>>? result;
  String searchedPeriod = '';
  static const metrics = {
    'Sales': 'total_sales',
    'Purchases': 'purchase',
    'Cash in hand': 'cash_in_hand',
    'Sales excluding tax': 'sales_exclusive_tax',
    'Service tax': 'service_tax',
  };

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    branches = db.collection('branches').get();
    final now = DateTime.now();
    period = DateTimeRange(
      start: DateTime(now.year, now.month, 1),
      end: DateTime(now.year, now.month, now.day),
    );
  }

  String date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  double number(dynamic n) =>
      n is num ? n.toDouble() : double.tryParse('$n') ?? 0;

  Future<void> pickRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
      initialDateRange: period,
    );
    if (picked != null && mounted) setState(() => period = picked);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Daily Transaction Report')),
    body: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
      future: branches,
      builder: (context, branchSnapshot) {
        if (branchSnapshot.hasError) {
          return Center(
            child: Text('Could not load branches: ${branchSnapshot.error}'),
          );
        }
        if (!branchSnapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final names = {
          for (final b in branchSnapshot.data!.docs)
            b.id: '${b.data()['name'] ?? b.id}',
        };
        final ids = names.keys.toList()
          ..sort((a, b) => names[a]!.compareTo(names[b]!));
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: branch,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Branch'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All branches'),
                      ),
                      for (final id in ids)
                        DropdownMenuItem(
                          value: id,
                          child: Text(
                            names[id]!,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => branch = v ?? ''),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: pickRange,
                          icon: const Icon(Icons.date_range),
                          label: Text(
                            '${date(period.start)} to ${date(period.end)}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          final from = date(period.start),
                              to = date(period.end),
                              selected = branch;
                          setState(() {
                            searchedPeriod = '$from to $to';
                            result = db
                                .collection('daily_transactions')
                                .where('date', isGreaterThanOrEqualTo: from)
                                .where('date', isLessThanOrEqualTo: to)
                                .get()
                                .then(
                                  (snapshot) => snapshot.docs
                                      .where(
                                        (d) =>
                                            d.data()['demo'] != true &&
                                            (selected.isEmpty ||
                                                d.data()['branch_id'] ==
                                                    selected),
                                      )
                                      .toList(),
                                );
                          });
                        },
                        icon: const Icon(Icons.search),
                        label: const Text('Search'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: group,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Group by',
                          ),
                          items: [
                            for (final v in ['Date', 'Branch', 'Shift'])
                              DropdownMenuItem(value: v, child: Text(v)),
                          ],
                          onChanged: (v) => setState(() => group = v!),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (result == null)
              const Expanded(
                child: Center(child: Text('Choose filters and search.')),
              )
            else
              Expanded(
                child:
                    FutureBuilder<
                      List<QueryDocumentSnapshot<Map<String, dynamic>>>
                    >(
                      future: result,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Text(
                              'Could not load transactions: ${snapshot.error}',
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final docs = snapshot.data!;
                        final rows = <String, _DailyRow>{};
                        for (final doc in docs) {
                          final data = doc.data(),
                              branchId = '${doc.data()['branch_id'] ?? ''}',
                              branchName = names[branchId] ?? branchId,
                              day = '${doc.data()['date'] ?? ''}';
                          final shifts = data['shifts'] is Map
                              ? Map<String, dynamic>.from(data['shifts'] as Map)
                              : <String, dynamic>{};
                          if (group == 'Shift' && shifts.isNotEmpty) {
                            for (final entry in shifts.entries) {
                              if (entry.value is! Map) continue;
                              final key = '$branchId|${entry.key}';
                              final row = rows.putIfAbsent(
                                key,
                                () => _DailyRow(branchName, entry.key),
                              );
                              row.add(
                                Map<String, dynamic>.from(entry.value as Map),
                                doc,
                              );
                            }
                          } else {
                            final label = group == 'Branch'
                                ? 'Total'
                                : group == 'Shift'
                                ? 'Unspecified'
                                : day;
                            final key = '$branchId|$label';
                            rows
                                .putIfAbsent(
                                  key,
                                  () => _DailyRow(branchName, label),
                                )
                                .add(data, doc);
                          }
                        }
                        final ordered = rows.entries.toList()
                          ..sort((a, b) => a.key.compareTo(b.key));
                        return Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      searchedPeriod,
                                      style: const TextStyle(
                                        color: AppColors.muted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (ordered.isEmpty)
                              const Expanded(
                                child: Center(
                                  child: Text(
                                    'No transactions for this selection.',
                                  ),
                                ),
                              )
                            else
                              Expanded(
                                child: Scrollbar(
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    child: SingleChildScrollView(
                                      child: DataTable(
                                        headingRowColor:
                                            const WidgetStatePropertyAll(
                                              Color(0xFFE8F0EA),
                                            ),
                                        columnSpacing: 20,
                                        columns: [
                                          const DataColumn(
                                            label: Text('Branch'),
                                          ),
                                          DataColumn(label: Text(group)),
                                          for (final name in metrics.keys)
                                            DataColumn(
                                              label: Text(name),
                                              numeric: true,
                                            ),
                                          const DataColumn(
                                            label: Text('Reports'),
                                          ),
                                        ],
                                        rows: [
                                          for (final e in ordered)
                                            DataRow(
                                              cells: [
                                                DataCell(Text(e.value.branch)),
                                                DataCell(Text(e.value.label)),
                                                for (final name in metrics.keys)
                                                  DataCell(
                                                    Text(
                                                      (e.value.values[name] ??
                                                              0)
                                                          .toStringAsFixed(2),
                                                    ),
                                                  ),
                                                DataCell(
                                                  TextButton(
                                                    onPressed: () =>
                                                        _showReports(
                                                          context,
                                                          e.value.docs,
                                                        ),
                                                    child: Text(
                                                      '${e.value.docs.length}',
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
              ),
          ],
        );
      },
    ),
  );

  void _showReports(
    BuildContext context,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
  ) {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) => ListView(
        shrinkWrap: true,
        children: [
          for (final doc in docs)
            ListTile(
              title: Text('${doc.data()['date']}'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(context);
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => DailyTransactionSubmittedScreen(
                      transaction: DailyTransaction.fromMap(doc.id, doc.data()),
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

class _DailyRow {
  _DailyRow(this.branch, this.label);
  final String branch, label;
  final values = <String, double>{};
  final docs = <QueryDocumentSnapshot<Map<String, dynamic>>>[];
  void add(
    Map<String, dynamic> data,
    QueryDocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    for (final entry in _OwnerReportsScreenState.metrics.entries) {
      final value = data[entry.value];
      values[entry.key] =
          (values[entry.key] ?? 0) +
          (value is num ? value.toDouble() : double.tryParse('$value') ?? 0);
    }
    if (!docs.any((d) => d.id == doc.id)) docs.add(doc);
  }
}
