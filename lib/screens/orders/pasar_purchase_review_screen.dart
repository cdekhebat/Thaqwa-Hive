import 'package:lucide_icons/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/measurement_units.dart';
import '../../data/pasar_suppliers.dart';
import '../../models/app_user.dart';
import '../../services/workflow_service.dart';

class PasarPurchaseReviewScreen extends StatefulWidget {
  const PasarPurchaseReviewScreen({
    super.key,
    required this.database,
    required this.user,
  });
  final FirebaseFirestore database;
  final AppUser user;
  @override
  State<PasarPurchaseReviewScreen> createState() =>
      _PasarPurchaseReviewScreenState();
}

class _PasarPurchaseReviewScreenState extends State<PasarPurchaseReviewScreen> {
  DateTime date = DateUtils.dateOnly(DateTime.now());
  String? driver;
  late Future<List<_PurchaseLine>> future;
  bool expanded = true;
  bool showBranches = true;
  String _date(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  @override
  void initState() {
    super.initState();
    future = _load();
  }

  Future<List<_PurchaseLine>> _load() async {
    final db = widget.database;
    final orders = await db
        .collection('branch_orders')
        .where('date', isEqualTo: _date(date))
        .get();
    final branches = await db.collection('branches').get();
    final names = {
      for (final b in branches.docs) b.id: '${b.data()['name'] ?? b.id}',
    };
    final result = <_PurchaseLine>[];
    for (final order in orders.docs.where(
      (o) =>
          o.data()['status'] == 'assigned' &&
          '${o.data()['driver_id'] ?? ''}'.isNotEmpty,
    )) {
      final data = order.data();
      final items = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: order.id)
          .get();
      for (final item in items.docs) {
        final value = item.data();
        if (value['supplier'] != 'Pasar' ||
            (value['approved_qty'] as num? ?? 0) <= 0) {
          continue;
        }
        result.add(
          _PurchaseLine(
            order.id,
            (data['revision'] as num? ?? 0).toInt(),
            '${data['driver_id']}',
            names['${data['branch_id']}'] ?? '${data['branch_id']}',
            '${data['note'] ?? ''}',
            item.id,
            value,
          ),
        );
      }
    }
    result.sort(
      (a, b) => '${a.group} ${a.name} ${a.branch}'.compareTo(
        '${b.group} ${b.name} ${b.branch}',
      ),
    );
    return result;
  }

  Future<void> _edit(_PurchaseLine line) async {
    final controller = TextEditingController(text: '${line.quantity}');
    final reason = TextEditingController();
    var unit = MeasurementUnits.normalize(line.unit);
    String? validationError;
    final result =
        await showDialog<({double quantity, String unit, String reason})>(
          context: context,
          builder: (context) => StatefulBuilder(
            builder: (context, setDialogState) => AlertDialog(
              title: Text(line.name),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(line.branch),
                  TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(labelText: 'Quantity'),
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: unit,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Unit'),
                    items: [
                      for (final u in MeasurementUnits.values)
                        DropdownMenuItem(value: u, child: Text(u)),
                    ],
                    onChanged: (v) => setDialogState(() => unit = v ?? unit),
                  ),
                  TextField(
                    controller: reason,
                    decoration: const InputDecoration(
                      labelText: 'Reason for change',
                    ),
                  ),
                  if (validationError != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        validationError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final n = double.tryParse(controller.text);
                    if (n != null &&
                        n.isFinite &&
                        n >= 0 &&
                        reason.text.trim().isNotEmpty) {
                      Navigator.pop(context, (
                        quantity: n,
                        unit: unit,
                        reason: reason.text.trim(),
                      ));
                    } else {
                      setDialogState(
                        () => validationError =
                            'Enter a valid quantity and a reason.',
                      );
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    controller.dispose();
    reason.dispose();
    if (result == null || !mounted) return;
    try {
      await WorkflowService(widget.database).save(
        user: widget.user,
        orderId: line.orderId,
        revision: line.revision,
        action: 'manager_edit',
        quantities: {line.id: result.quantity},
        units: {line.id: result.unit},
        rejectionReasons: {line.id: result.reason},
        changeReason: result.reason,
        note: line.note,
      );
      if (mounted) {
        final refreshed = _load();
        setState(() {
          future = refreshed;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  String _total(Iterable<_PurchaseLine> lines) {
    final totals = <String, double>{};
    for (final line in lines) {
      final unit = line.unit.toLowerCase();
      final key = unit == 'g'
          ? 'kg'
          : unit == 'ml'
          ? 'litre'
          : unit;
      totals[key] =
          (totals[key] ?? 0) +
          line.quantity * (unit == 'g' || unit == 'ml' ? 0.001 : 1);
    }
    return totals.entries
        .map(
          (e) =>
              '${e.value.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '')} ${e.key}',
        )
        .join(' + ');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Pasar supplier review')),
    body: Column(
      children: [
        ListTile(
          leading: const Icon(LucideIcons.calendarDays),
          title: Text(_date(date)),
          onTap: () async {
            final selected = await showDatePicker(
              context: context,
              initialDate: date,
              firstDate: DateTime(2020),
              lastDate: DateTime(DateTime.now().year + 5),
            );
            if (selected != null && mounted) {
              setState(() {
                date = selected;
                driver = null;
                future = _load();
              });
            }
          },
        ),
        Expanded(
          child: FutureBuilder<List<_PurchaseLine>>(
            future: future,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text('Could not load review: ${snapshot.error}'),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final lines = snapshot.data!;
              final drivers = lines.map((e) => e.driver).toSet().toList()
                ..sort();
              if (drivers.isEmpty) {
                return const Center(
                  child: Text('No assigned Pasar purchases for this date.'),
                );
              }
              final selected = drivers.contains(driver)
                  ? driver!
                  : drivers.first;
              final filtered = lines
                  .where((l) => l.driver == selected)
                  .toList();
              final groups = filtered.map((l) => l.group).toSet().toList()
                ..sort();
              return Column(
                children: [
                  FutureBuilder<QuerySnapshot<Map<String, dynamic>>>(
                    future: widget.database
                        .collection('users')
                        .where('role', isEqualTo: 'Driver')
                        .get(),
                    builder: (context, users) {
                      final names = {
                        for (final u
                            in users.data?.docs ??
                                <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          u.id: '${u.data()['name'] ?? u.id}',
                      };
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: DropdownButtonFormField<String>(
                          key: ValueKey('${_date(date)}-${drivers.join('|')}'),
                          initialValue: selected,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Driver',
                          ),
                          items: [
                            for (final id in drivers)
                              DropdownMenuItem(
                                value: id,
                                child: Text(
                                  names[id] ?? id,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (v) => setState(() => driver = v),
                        ),
                      );
                    },
                  ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    children: [
                      TextButton.icon(
                        onPressed: () =>
                            setState(() => showBranches = !showBranches),
                        icon: Icon(
                          showBranches ? LucideIcons.eyeOff : LucideIcons.eye,
                        ),
                        label: Text(
                          showBranches ? 'Hide branches' : 'Show branches',
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => setState(() => expanded = !expanded),
                        icon: Icon(
                          expanded
                              ? LucideIcons.chevronsUpDown
                              : LucideIcons.chevronsDownUp,
                        ),
                        label: Text(expanded ? 'Collapse all' : 'Expand all'),
                      ),
                    ],
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final group in groups)
                          ExpansionTile(
                            key: ValueKey('$group-$expanded'),
                            initiallyExpanded: expanded,
                            title: Text(group),
                            children: [
                              for (final name
                                  in filtered
                                      .where((l) => l.group == group)
                                      .map((l) => l.name)
                                      .toSet()) ...[
                                ListTile(
                                  title: Text(name),
                                  trailing: Text(
                                    _total(
                                      filtered.where(
                                        (l) =>
                                            l.group == group && l.name == name,
                                      ),
                                    ),
                                  ),
                                ),
                                if (showBranches)
                                  for (final line in filtered.where(
                                    (l) => l.group == group && l.name == name,
                                  ))
                                    ListTile(
                                      dense: true,
                                      title: Text(line.branch),
                                      subtitle: Text(
                                        '${line.quantity} ${line.unit}',
                                      ),
                                      trailing: IconButton(
                                        tooltip: 'Edit quantity',
                                        icon: const Icon(LucideIcons.pencil),
                                        onPressed: () => _edit(line),
                                      ),
                                    ),
                              ],
                            ],
                          ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _PurchaseLine {
  _PurchaseLine(
    this.orderId,
    this.revision,
    this.driver,
    this.branch,
    this.note,
    this.id,
    Map<String, dynamic> data,
  ) : name = '${data['item_name'] ?? 'Item'}',
      unit = '${data['unit_type'] ?? 'unit'}',
      quantity = (data['approved_qty'] as num? ?? 0).toDouble(),
      group =
          '${data['pasar_supplier'] ?? pasarSupplierForName('${data['item_name'] ?? ''}') ?? 'Earlier items'}';
  final String orderId, driver, branch, note, id, name, unit, group;
  final int revision;
  final double quantity;
}
