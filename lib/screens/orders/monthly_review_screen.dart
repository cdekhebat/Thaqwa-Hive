import 'package:lucide_icons/lucide_icons.dart';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/order_label.dart';
import '../../core/order_quantities.dart';
import '../../core/page_session.dart';

import '../../core/responsive.dart';
import '../../modules/excel_export/workbook_export.dart';
import '../../widgets/export_menu.dart';

class MonthlyReviewScreen extends StatefulWidget {
  const MonthlyReviewScreen({
    super.key,
    this.database,
    this.userId,
    this.readSession,
    this.writeSession,
  });
  final FirebaseFirestore? database;
  final String? userId;
  final String? Function(String)? readSession;
  final void Function(String, String)? writeSession;

  @override
  State<MonthlyReviewScreen> createState() => _MonthlyReviewScreenState();
}

class _MonthlyReviewScreenState extends State<MonthlyReviewScreen> {
  static const suppliers = ['All', 'Pasar', 'Balaji', 'Admin Store'];
  late final FirebaseFirestore db;
  late final Future<QuerySnapshot<Map<String, dynamic>>> branches;
  late DateTime start;
  late DateTime end;
  String? branch;
  String supplier = 'All';
  String view = 'Item';
  Future<List<_Line>>? results;
  String searchedPeriod = '';
  String? searchedBranch;
  String? searchedFrom;
  String? searchedTo;
  String? get sessionKey =>
      widget.userId == null ? null : 'thaqwa.report.order.${widget.userId}';

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    branches = db.collection('branches').get();
    final now = DateTime.now();
    start = DateTime(now.year, now.month - 2, 1);
    end = DateTime(now.year, now.month + 1, 0);
    _restoreReport();
  }

  void _restoreReport() {
    final key = sessionKey;
    if (key == null) return;
    try {
      final data = jsonDecode(
        (widget.readSession ?? readPageSession)(key) ?? '{}',
      );
      if (data is! Map) return;
      final savedStart = DateTime.tryParse('${data['start']}');
      final savedEnd = DateTime.tryParse('${data['end']}');
      if (savedStart != null &&
          savedEnd != null &&
          !savedStart.isAfter(savedEnd)) {
        start = savedStart;
        end = savedEnd;
      }
      branch = data['branch'] is String ? data['branch'] as String : null;
      if (suppliers.contains(data['supplier'])) {
        supplier = data['supplier'] as String;
      }
      if (['Item', 'Date'].contains(data['view'])) {
        view = data['view'] as String;
      }
      final from = DateTime.tryParse('${data['searchedFrom']}');
      final to = DateTime.tryParse('${data['searchedTo']}');
      if (from != null && to != null && !from.isAfter(to)) {
        searchedFrom = date(from);
        searchedTo = date(to);
        searchedBranch = data['searchedBranch'] is String
            ? data['searchedBranch'] as String
            : null;
        searchedPeriod = '$searchedFrom to $searchedTo';
        results = load(searchedFrom!, searchedTo!, searchedBranch);
      }
    } catch (_) {}
  }

  void _saveReport() {
    final key = sessionKey;
    if (key == null) return;
    (widget.writeSession ?? writePageSession)(
      key,
      jsonEncode({
        'start': date(start),
        'end': date(end),
        'branch': branch,
        'supplier': supplier,
        'view': view,
        'searchedFrom': searchedFrom,
        'searchedTo': searchedTo,
        'searchedBranch': searchedBranch,
      }),
    );
  }

  static String date(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> selectRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 5, 12, 31),
      initialDateRange: DateTimeRange(start: start, end: end),
    );
    if (picked != null) {
      setState(() {
        start = picked.start;
        end = picked.end;
      });
      _saveReport();
    }
  }

  Future<void> selectPeriod(bool year) async {
    final selected = await showDialog<DateTimeRange>(
      context: context,
      builder: (_) => _PeriodDialog(start: start, end: end, yearsOnly: year),
    );
    if (selected != null && mounted) {
      setState(() {
        start = selected.start;
        end = selected.end;
      });
      _saveReport();
    }
  }

  Future<List<_Line>> load(
    String from,
    String to,
    String? selectedBranch,
  ) async {
    final orders = await db
        .collection('branch_orders')
        .where('date', isGreaterThanOrEqualTo: from)
        .where('date', isLessThanOrEqualTo: to)
        .get();
    final selected = {
      for (final d in orders.docs)
        if (d.data()['status'] == 'completed' &&
            (selectedBranch == null || d.data()['branch_id'] == selectedBranch))
          d.id: d.data(),
    };
    final ids = selected.keys.toList();
    final lines = <_Line>[];
    for (var i = 0; i < ids.length; i += 30) {
      final chunk = ids.skip(i).take(30).toList();
      final items = await db
          .collection('order_items')
          .where('branch_order_id', whereIn: chunk)
          .get();
      for (final doc in items.docs) {
        final data = doc.data();
        final orderId = '${data['branch_order_id']}';
        final order = selected[orderId]!;
        lines.add(_Line(orderId, order, data));
      }
    }
    return lines;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Order History Report')),
    body: ResponsiveContent(
      child: FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
        future: branches,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text('Unable to load branches: ${snapshot.error}'),
            );
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final names = {
            for (final b in snapshot.data!.docs)
              b.id: '${b.data()['name'] ?? b.id}',
          };
          final branchIds = names.keys.toList()
            ..sort((a, b) => names[a]!.compareTo(names[b]!));
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: [
                    DropdownButtonFormField<String>(
                      initialValue: names.containsKey(branch) ? branch : '',
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Branch'),
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All branches'),
                        ),
                        for (final id in branchIds)
                          DropdownMenuItem(
                            value: id,
                            child: Text(
                              names[id]!,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        setState(() => branch = value == '' ? null : value);
                        _saveReport();
                      },
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: selectRange,
                            icon: const Icon(LucideIcons.calendarDays),
                            label: Text(
                              '${date(start)} to ${date(end)}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: 'Choose period',
                          onSelected: (v) => selectPeriod(v == 'year'),
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'month',
                              child: Text('Month range'),
                            ),
                            PopupMenuItem(
                              value: 'year',
                              child: Text('Year range'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        Expanded(
                          child: SegmentedButton<String>(
                            segments: const [
                              ButtonSegment(
                                value: 'Item',
                                label: Text('By item'),
                              ),
                              ButtonSegment(
                                value: 'Date',
                                label: Text('By date'),
                              ),
                            ],
                            selected: {view},
                            onSelectionChanged: (v) {
                              setState(() => view = v.first);
                              _saveReport();
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton.icon(
                          onPressed: () {
                            final pending = load(
                              date(start),
                              date(end),
                              branch,
                            );
                            setState(() {
                              results = pending;
                              searchedPeriod = '${date(start)} to ${date(end)}';
                              searchedBranch = branch;
                              searchedFrom = date(start);
                              searchedTo = date(end);
                            });
                            _saveReport();
                          },
                          icon: const Icon(LucideIcons.search),
                          label: const Text('Search'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (results == null)
                const Expanded(
                  child: Center(child: Text('Choose filters and search.')),
                )
              else
                Expanded(
                  child: FutureBuilder<List<_Line>>(
                    future: results,
                    builder: (context, result) {
                      if (result.hasError) {
                        return Center(
                          child: Text('Could not load report: ${result.error}'),
                        );
                      }
                      if (!result.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      final lines = result.data!
                          .where(
                            (l) =>
                                supplier == 'All' ||
                                l.supplier.trim().toLowerCase() ==
                                    supplier.toLowerCase(),
                          )
                          .toList();
                      final rows = _makeRows(lines, names, view == 'Date');
                      return Column(
                        children: [
                          SingleChildScrollView(
                            scrollDirection: Axis.horizontal,
                            child: SegmentedButton<String>(
                              segments: [
                                for (final name in suppliers)
                                  ButtonSegment(value: name, label: Text(name)),
                              ],
                              selected: {supplier},
                              onSelectionChanged: (v) {
                                setState(() => supplier = v.first);
                                _saveReport();
                              },
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(right: 16),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: ExportMenu(
                                enabled: rows.isNotEmpty,
                                onSelected: (format) async {
                                  try {
                                    await WorkbookExport.shareReport(
                                      totals: rows
                                          .map((r) => r.toMap())
                                          .toList(),
                                      details: lines
                                          .map((l) => l.detailMap(names))
                                          .toList(),
                                      period: searchedPeriod,
                                      supplier: supplier,
                                      view: view,
                                      format: format,
                                      branchName: searchedBranch == null
                                          ? null
                                          : names[searchedBranch] ??
                                                searchedBranch,
                                    );
                                  } catch (error) {
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(
                                        context,
                                      ).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Could not export: $error',
                                          ),
                                        ),
                                      );
                                    }
                                  }
                                },
                              ),
                            ),
                          ),
                          if (searchedBranch != null)
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 4,
                              ),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  names[searchedBranch] ?? searchedBranch!,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ),
                            ),
                          Expanded(
                            child: _ReportList(
                              rows: rows,
                              byDate: view == 'Date',
                              showBranch: searchedBranch == null,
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
    ),
  );
}

class _PeriodDialog extends StatefulWidget {
  const _PeriodDialog({
    required this.start,
    required this.end,
    required this.yearsOnly,
  });
  final DateTime start;
  final DateTime end;
  final bool yearsOnly;
  @override
  State<_PeriodDialog> createState() => _PeriodDialogState();
}

class _PeriodDialogState extends State<_PeriodDialog> {
  static const months = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  late int fromYear, toYear, fromMonth, toMonth;
  @override
  void initState() {
    super.initState();
    fromYear = widget.start.year;
    toYear = widget.end.year;
    fromMonth = widget.start.month;
    toMonth = widget.end.month;
  }

  @override
  Widget build(BuildContext context) {
    final firstYear = [2020, fromYear, toYear].reduce((a, b) => a < b ? a : b);
    final lastYear = [
      DateTime.now().year + 5,
      fromYear,
      toYear,
    ].reduce((a, b) => a > b ? a : b);
    final first = DateTime(fromYear, widget.yearsOnly ? 1 : fromMonth);
    final last = DateTime(toYear, widget.yearsOnly ? 12 : toMonth);
    Widget yearField(String label, int value, ValueChanged<int> change) =>
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              for (var y = firstYear; y <= lastYear; y++)
                DropdownMenuItem(value: y, child: Text('$y')),
            ],
            onChanged: (v) {
              if (v != null) setState(() => change(v));
            },
          ),
        );
    Widget monthField(String label, int value, ValueChanged<int> change) =>
        Expanded(
          child: DropdownButtonFormField<int>(
            initialValue: value,
            isExpanded: true,
            decoration: InputDecoration(labelText: label),
            items: [
              for (var m = 1; m <= 12; m++)
                DropdownMenuItem(
                  value: m,
                  child: Text(months[m - 1], overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => change(v));
            },
          ),
        );
    return AlertDialog(
      title: Text(
        widget.yearsOnly ? 'Choose year range' : 'Choose month range',
      ),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                yearField('From year', fromYear, (v) => fromYear = v),
                const SizedBox(width: 12),
                yearField('To year', toYear, (v) => toYear = v),
              ],
            ),
            if (!widget.yearsOnly)
              Row(
                children: [
                  monthField('From month', fromMonth, (v) => fromMonth = v),
                  const SizedBox(width: 12),
                  monthField('To month', toMonth, (v) => toMonth = v),
                ],
              ),
            if (last.isBefore(first))
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('The end must be after the start.'),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: last.isBefore(first)
              ? null
              : () => Navigator.pop(
                  context,
                  DateTimeRange(
                    start: first,
                    end: DateTime(last.year, last.month + 1, 0),
                  ),
                ),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _Line {
  _Line(this.orderId, Map<String, dynamic> order, Map<String, dynamic> item)
    : createdTime = orderTimeLabel(order['created_at']),
      branch = '${order['branch_id'] ?? ''}',
      date = '${order['date'] ?? ''}',
      name = '${item['item_name'] ?? 'Item'}',
      supplier = '${item['supplier'] ?? ''}',
      delivered = (item['delivered_qty'] as num? ?? 0).toDouble(),
      deliveredUnit = '${item['delivered_unit'] ?? item['unit_type'] ?? 'unit'}'
          .toLowerCase(),
      edited =
          item['post_delivery_edited'] == true || item['final_source'] == 'sv',
      uncertain =
          !item.containsKey('post_delivery_edited') &&
          item['final_source'] != 'sv' &&
          order['pm_edited'] == true,
      finalQuantity = finalReceivedQuantity(item),
      finalUnit = finalReceivedUnit(item).toLowerCase(),
      svEdited = item['final_source'] == 'sv';
  final String orderId, branch, date, name, supplier, deliveredUnit, finalUnit;
  final String createdTime;
  final double delivered, finalQuantity;
  final bool edited, uncertain, svEdited;
  Map<String, String> detailMap(Map<String, String> names) => {
    'date': date,
    'branch': names[branch] ?? branch,
    'supplier': supplier,
    'item': name,
    'delivered': '$delivered $deliveredUnit',
    'final': '$finalQuantity $finalUnit',
    'notes': uncertain
        ? 'Older data needs review'
        : (svEdited ? 'SV adjusted' : (edited ? 'PM adjusted' : '')),
  };
}

class _Quantities {
  final values = <String, double>{};
  void add(double amount, String unit) {
    final normalized = unit.trim().toLowerCase();
    final key = normalized == 'g'
        ? 'kg'
        : normalized == 'ml'
        ? 'litre'
        : normalized;
    final factor = normalized == 'g' || normalized == 'ml' ? 0.001 : 1.0;
    values[key] = (values[key] ?? 0) + amount * factor;
  }

  String display({bool signed = false}) => values.entries
      .map((e) {
        final n = e.value.abs() < 0.0000001 ? 0.0 : e.value;
        final number = n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
        return '${signed && n > 0 ? '+' : ''}$number ${e.key}';
      })
      .join(' + ');
}

class _ReportRow {
  _ReportRow(this.group, this.branch, this.byDate) {
    final delivered = _Quantities(),
        finalTotal = _Quantities(),
        adjustment = _Quantities();
    var unitChanged = false;
    for (final line in group) {
      delivered.add(line.delivered, line.deliveredUnit);
      finalTotal.add(line.finalQuantity, line.finalUnit);
      final before = _Quantities()..add(line.delivered, line.deliveredUnit);
      final after = _Quantities()..add(line.finalQuantity, line.finalUnit);
      if (before.values.keys.single != after.values.keys.single) {
        unitChanged = true;
      } else {
        adjustment.add(-line.delivered, line.deliveredUnit);
        adjustment.add(line.finalQuantity, line.finalUnit);
      }
    }
    deliveredText = delivered.display();
    adjustmentText = adjustment.values.isEmpty
        ? '-'
        : adjustment.display(signed: true);
    if (unitChanged) adjustmentText += ' (unit changed)';
    finalText = finalTotal.display();
    notes = group.any((l) => l.uncertain) ? 'Older data needs review' : '';
  }
  final List<_Line> group;
  final String branch;
  final bool byDate;
  late String deliveredText, adjustmentText, finalText, notes;
  Map<String, String> toMap() => {
    'date': byDate ? group.first.date : '',
    'branch': branch,
    'item': group.first.name,
    'delivered': deliveredText,
    'adjustment': adjustmentText,
    'final': finalText,
    'notes': notes,
  };
}

List<_ReportRow> _makeRows(
  List<_Line> lines,
  Map<String, String> names,
  bool byDate,
) {
  final groups = <String, List<_Line>>{};
  for (final line in lines) {
    final key = byDate
        ? '${line.date}|${line.branch}|${line.name.toLowerCase()}'
        : '${line.branch}|${line.name.toLowerCase()}';
    groups.putIfAbsent(key, () => []).add(line);
  }
  final keys = groups.keys.toList()..sort();
  return [
    for (final key in keys)
      _ReportRow(
        groups[key]!,
        names[groups[key]!.first.branch] ?? groups[key]!.first.branch,
        byDate,
      ),
  ];
}

class _ReportList extends StatelessWidget {
  const _ReportList({
    required this.rows,
    required this.byDate,
    required this.showBranch,
  });
  final List<_ReportRow> rows;
  final bool byDate;
  final bool showBranch;
  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Center(
        child: Text('No delivered items for this selection.'),
      );
    }
    return Scrollbar(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: DataTable(
            horizontalMargin: 12,
            columnSpacing: 20,
            headingRowHeight: 42,
            dataRowMinHeight: 48,
            dataRowMaxHeight: 64,
            headingRowColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            headingTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
            dataTextStyle: TextStyle(
              color: Theme.of(context).colorScheme.onSurface,
              fontSize: 13,
            ),
            dividerThickness: 1,
            border: TableBorder(
              horizontalInside: BorderSide(
                color: Theme.of(context).dividerColor,
              ),
              bottom: BorderSide(color: Theme.of(context).dividerColor),
            ),
            columns: [
              if (showBranch) const DataColumn(label: Text('Branch')),
              if (byDate) const DataColumn(label: Text('Date')),
              const DataColumn(label: Text('Item')),
              const DataColumn(label: Text('Delivered'), numeric: true),
              const DataColumn(label: Text('Adjustment'), numeric: true),
              const DataColumn(label: Text('Final'), numeric: true),
              const DataColumn(label: Text('Details')),
            ],
            rows: [
              for (final (index, row) in rows.indexed)
                DataRow(
                  color: WidgetStatePropertyAll(
                    index.isEven
                        ? Theme.of(context).colorScheme.surface
                        : Theme.of(context).colorScheme.surfaceContainerLow,
                  ),
                  cells: [
                    if (showBranch)
                      DataCell(
                        SizedBox(
                          width: 125,
                          child: Text(
                            row.branch,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    if (byDate) DataCell(Text(row.group.first.date)),
                    DataCell(
                      SizedBox(
                        width: 150,
                        child: Text(
                          row.group.first.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(row.deliveredText, textAlign: TextAlign.right),
                    ),
                    DataCell(
                      SizedBox(
                        width: 120,
                        child: Text(
                          row.adjustmentText,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        row.finalText,
                        textAlign: TextAlign.right,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ),
                    DataCell(
                      IconButton(
                        tooltip: row.notes.isEmpty
                            ? 'Order details'
                            : row.notes,
                        icon: Icon(
                          row.notes.isEmpty
                              ? LucideIcons.list
                              : LucideIcons.alertTriangle,
                          color: row.notes.isEmpty
                              ? Theme.of(context).colorScheme.primary
                              : const Color(0xFF9B601B),
                        ),
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          showDragHandle: true,
                          builder: (context) => SafeArea(
                            child: ListView(
                              shrinkWrap: true,
                              children: [
                                ListTile(
                                  title: Text(row.group.first.name),
                                  subtitle: Text(row.branch),
                                ),
                                for (final line in row.group)
                                  ListTile(
                                    title: Text(line.date),
                                    subtitle: Text(
                                      '${line.createdTime.isEmpty ? 'Order' : 'Order at ${line.createdTime}'}\nDelivered ${line.delivered} ${line.deliveredUnit}${line.uncertain ? ' • needs review' : ''}',
                                    ),
                                    trailing: Text(
                                      '${line.finalQuantity} ${line.finalUnit}',
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}
