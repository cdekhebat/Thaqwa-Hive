import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../modules/excel_export/workbook_export.dart';
import '../../widgets/order_components.dart';

class PurchaseSummaryScreen extends StatefulWidget {
  const PurchaseSummaryScreen({super.key});
  @override
  State<PurchaseSummaryScreen> createState() => _PurchaseSummaryScreenState();
}

class _PurchaseSummaryScreenState extends State<PurchaseSummaryScreen> {
  DateTime date = DateTime.now();
  List<Map<String, dynamic>> rows = [];
  bool loading = true;
  String? error;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final db = FirebaseFirestore.instance;
      final orders = await db
          .collection('branch_orders')
          .where('date', isEqualTo: date.toIso8601String().substring(0, 10))
          .get(const GetOptions(source: Source.server));
      final totals = <String, Map<String, dynamic>>{};
      for (final order in orders.docs.where(
        (d) =>
            d.data()['demo'] != true &&
            [
              'verified',
              'assigned',
              'collected',
              'completed',
            ].contains(d.data()['status']),
      )) {
        final lines = await db
            .collection('order_items')
            .where('branch_order_id', isEqualTo: order.id)
            .get(const GetOptions(source: Source.server));
        for (final line in lines.docs) {
          final d = line.data();
          final key = '${d['supplier']}/${d['item_id']}/${d['unit_type']}';
          final q = (d['approved_qty'] as num? ?? 0).toDouble();
          if (q <= 0) continue;
          totals.putIfAbsent(
            key,
            () => {...d, 'approved_qty': 0.0, 'requested_qty': 0.0},
          );
          totals[key]!['approved_qty'] =
              (totals[key]!['approved_qty'] as num) + q;
          totals[key]!['requested_qty'] =
              (totals[key]!['requested_qty'] as num) +
              (d['requested_qty'] as num? ?? 0);
        }
      }
      rows = totals.values.toList()
        ..sort(
          (a, b) => '${a['supplier']} ${a['item_name']}'.compareTo(
            '${b['supplier']} ${b['item_name']}',
          ),
        );
    } catch (e) {
      error = '$e';
    }
    if (mounted) setState(() => loading = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Purchase Totals'),
      actions: [
        IconButton(
          tooltip: 'Export Excel',
          icon: const Icon(Icons.download_outlined),
          onPressed: loading || rows.isEmpty
              ? null
              : () async {
                  try {
                    await WorkbookExport.shareOrder({
                      'date': date.toIso8601String().substring(0, 10),
                      'branch_id': 'All branches',
                      'status': 'approved totals',
                    }, rows);
                  } catch (e) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text('$e')));
                    }
                  }
                },
        ),
      ],
    ),
    body: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              side: const BorderSide(color: AppColors.line),
              borderRadius: BorderRadius.circular(8),
            ),
            child: ListTile(
              leading: const Icon(
                Icons.calendar_month_outlined,
                color: AppColors.green,
              ),
              title: const Text(
                'Purchase date',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(date.toIso8601String().substring(0, 10)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime(2100),
                );
                if (d != null) {
                  date = d;
                  await _load();
                }
              },
            ),
          ),
        ),
        Expanded(
          child: loading
              ? const Center(child: CircularProgressIndicator())
              : error != null
              ? Center(child: Text(error!))
              : rows.isEmpty
              ? const Center(child: Text('No verified orders for this date.'))
              : ListView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  children: [
                    for (var i = 0; i < rows.length; i++) ...[
                      if (i == 0 ||
                          rows[i - 1]['supplier'] != rows[i]['supplier'])
                        OrderSectionLabel('${rows[i]['supplier']}'),
                      OrderListRow(
                        title: '${rows[i]['item_name']}',
                        subtitle: '${rows[i]['category'] ?? ''}',
                        trailing: Padding(
                          padding: const EdgeInsets.only(left: 8),
                          child: Text(
                            '${rows[i]['approved_qty']} ${rows[i]['unit_type']}',
                            style: const TextStyle(
                              color: AppColors.green,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    ),
  );
}
