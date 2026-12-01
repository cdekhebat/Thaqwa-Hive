import 'package:lucide_icons/lucide_icons.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../models/daily_transaction.dart';
import '../../modules/excel_export/workbook_export.dart';
import '../../widgets/export_menu.dart';

const _reviewShifts = ['Morning', 'Afternoon', 'Night'];

class DailyTransactionSubmittedScreen extends StatelessWidget {
  const DailyTransactionSubmittedScreen({super.key, required this.transaction});

  final DailyTransaction transaction;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            icon: const Icon(LucideIcons.arrowLeft),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          title: const Text('Daily Review'),
          actions: [
            ExportMenu(
              onSelected: (format) async {
                try {
                  await WorkbookExport.shareDaily(
                    transaction.raw,
                    format: format,
                  );
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Export failed: $error')),
                    );
                  }
                }
              },
            ),
          ],
          bottom: const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Morning'),
              Tab(text: 'Afternoon'),
              Tab(text: 'Night'),
              Tab(text: 'Total'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            for (final name in _reviewShifts) _shiftReview(name),
            _totalReview(),
          ],
        ),
      ),
    );
  }

  Widget _shiftReview(String name) {
    final shifts = Map<String, dynamic>.from(
      transaction.raw['shifts'] as Map? ?? {},
    );
    final data = Map<String, dynamic>.from(shifts[name] as Map? ?? {});
    final rows = <MapEntry<String, String>>[
      MapEntry('Purchase', _money(data['purchase'])),
      MapEntry('Cash in hand', _money(data['cash_in_hand'])),
      MapEntry('Sales inclusive tax', _money(data['sales_inclusive_tax'])),
      MapEntry('Sales exclusive tax', _money(data['sales_exclusive_tax'])),
      MapEntry('Service tax', _money(data['service_tax'])),
      MapEntry('Cigarette sales', _money(data['cigarettes_sold'])),
      MapEntry('Expenses', _money(data['expense_total'])),
      MapEntry(
        'Notes',
        '${data['notes'] ?? ''}'.trim().isEmpty ? '-' : '${data['notes']}',
      ),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _Header(
          title: '$name shift',
          subtitle: '${transaction.branchId} / ${transaction.date}',
        ),
        const SizedBox(height: 12),
        _ReviewTable(rows: rows),
        for (final expense in data['expenses'] as List? ?? [])
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: const Icon(LucideIcons.receipt),
            title: Text('${expense['description']}'),
            trailing: Text(_money(expense['amount'])),
          ),
      ],
    );
  }

  Widget _totalReview() {
    final rows = <MapEntry<String, String>>[
      MapEntry('Date', transaction.date),
      MapEntry('Purchase', _money(transaction.purchase)),
      MapEntry('Cash in hand', _money(transaction.cashInHand)),
      MapEntry('Sales inclusive tax', _money(transaction.totalSales)),
      MapEntry('Sales exclusive tax', _money(transaction.salesExclusiveTax)),
      MapEntry('Service tax', _money(transaction.serviceTax)),
      MapEntry('Cigarette sales', _money(transaction.cigarettesSold)),
      MapEntry('Denomination total', _money(transaction.denominationTotal)),
      MapEntry('Notes', transaction.notes.isEmpty ? '-' : transaction.notes),
    ];
    final denominations = Map<String, dynamic>.from(
      transaction.raw['denominations'] as Map? ?? {},
    );
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const _Header(
          title: 'Daily report submitted',
          subtitle: 'Morning, afternoon, and night are combined.',
        ),
        const SizedBox(height: 12),
        _ReviewTable(rows: rows),
        if (denominations.isNotEmpty) ...[
          const SizedBox(height: 16),
          const Text(
            'Closing cash denomination',
            style: TextStyle(fontWeight: FontWeight.w900),
          ),
          for (final entry in denominations.entries)
            ListTile(
              dense: true,
              title: Text(entry.key.replaceFirst('rm_', 'RM ')),
              trailing: Text('${entry.value} notes'),
            ),
        ],
      ],
    );
  }

  static String _money(Object? value) {
    final number = value is num
        ? value.toDouble()
        : double.tryParse('$value') ?? 0;
    return 'RM ${number.toStringAsFixed(2)}';
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.green,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.checkCircle, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 17,
                  ),
                ),
                Text(
                  subtitle,
                  style: const TextStyle(color: Color(0xFFF0DDD0)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReviewTable extends StatelessWidget {
  const _ReviewTable({required this.rows});

  final List<MapEntry<String, String>> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border.all(color: Theme.of(context).dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          for (var index = 0; index < rows.length; index++)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                border: index == rows.length - 1
                    ? null
                    : Border(
                        bottom: BorderSide(
                          color: Theme.of(context).dividerColor,
                        ),
                      ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      rows[index].key,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    child: Text(
                      rows[index].value,
                      textAlign: TextAlign.right,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
