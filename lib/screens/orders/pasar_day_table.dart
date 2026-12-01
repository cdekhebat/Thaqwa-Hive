import 'package:lucide_icons/lucide_icons.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';
import '../../core/order_label.dart';

import '../../core/branch_label.dart';
import '../../core/measurement_units.dart';
import '../../core/order_quantities.dart';
import '../../data/pasar_suppliers.dart';
import '../../models/app_user.dart';
import '../../services/pasar_day_service.dart';
import '../../widgets/change_reason_dialog.dart';
import 'order_workspace_screen.dart';

class PasarDayTable extends StatefulWidget {
  const PasarDayTable({
    super.key,
    required this.user,
    required this.database,
    required this.date,
    this.onEditingChanged,
    this.onBusyChanged,
  });
  final AppUser user;
  final FirebaseFirestore database;
  final DateTime? date;
  final ValueChanged<bool>? onEditingChanged;
  final ValueChanged<bool>? onBusyChanged;
  @override
  State<PasarDayTable> createState() => _PasarDayTableState();
}

class _PasarDayTableState extends State<PasarDayTable> {
  late PasarDayService service;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
  List<PasarDayOrder> orders = [];
  Map<String, String> branches = {};
  final controllers = <String, TextEditingController>{};
  final units = <String, String>{};
  final tableScrollControllers = <String, ScrollController>{};
  bool editing = false, busy = false, loading = true, changed = false;
  String statusFilter = 'review';
  bool groupsExpanded = true;
  String? error;
  int generation = 0;

  String get dateKey {
    final d = widget.date!;
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  @override
  void initState() {
    super.initState();
    service = PasarDayService(widget.database);
    _listen();
  }

  @override
  void didUpdateWidget(covariant PasarDayTable oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!DateUtils.isSameDay(oldWidget.date, widget.date)) {
      editing = false;
      _listen();
    }
  }

  @override
  void dispose() {
    subscription?.cancel();
    for (final c in controllers.values) {
      c.dispose();
    }
    for (final c in tableScrollControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  void _listen() {
    subscription?.cancel();
    generation++;
    if (widget.date == null) {
      loading = false;
      return;
    }
    loading = true;
    subscription = widget.database
        .collection('branch_orders')
        .where('date', isEqualTo: dateKey)
        .snapshots()
        .listen(
          (_) {
            if (!mounted) return;
            if (editing || busy) {
              setState(() => changed = true);
            } else {
              _refresh();
            }
          },
          onError: (Object e) {
            if (mounted) {
              setState(() {
                loading = false;
                error = '$e';
              });
            }
          },
        );
  }

  Future<void> _refresh() async {
    if (widget.date == null) return;
    final current = ++generation;
    final date = dateKey;
    try {
      final data = await service.load(date);
      final branchDocs = await widget.database.collection('branches').get();
      if (!mounted || current != generation) return;
      if (editing || busy) {
        setState(() => changed = true);
        return;
      }
      final previous = controllers.values.toList();
      controllers.clear();
      units.clear();
      for (final order in data) {
        for (final line in order.items) {
          final item = line.data();
          final value = order.data['status'] == 'completed'
              ? finalReceivedQuantity(item)
              : order.data['status'] == 'pending'
              ? item['requested_qty']
              : item['approved_qty'];
          controllers[line.id] = TextEditingController(text: '${value ?? 0}');
          units[line.id] = order.data['status'] == 'completed'
              ? finalReceivedUnit(item)
              : MeasurementUnits.normalize(item['unit_type']);
        }
      }
      setState(() {
        orders = data;
        branches = {
          for (final d in branchDocs.docs)
            if (d.data()['active'] != false)
              d.id: branchDisplayName(d.data(), d.id),
        };
        loading = false;
        error = null;
        changed = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final c in previous) {
          c.dispose();
        }
      });
    } catch (e) {
      if (mounted && current == generation) {
        setState(() {
          error = '$e';
          loading = false;
        });
      }
    }
  }

  Future<void> _confirm() async {
    if (changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Orders changed. Refresh before confirming.'),
        ),
      );
      return;
    }
    final candidates = _visibleOrders.where((o) => !o.mixed).toList();
    final values = <String, double>{};
    var hasChanges = false;
    for (final order in candidates) {
      for (final item in order.items) {
        final value = double.tryParse(controllers[item.id]?.text ?? '');
        if (value == null || !value.isFinite || value < 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Enter a valid non-negative quantity.'),
            ),
          );
          return;
        }
        values[item.id] = value;
        final baseline = order.data['status'] == 'completed'
            ? finalReceivedQuantity(item.data())
            : order.data['status'] == 'pending'
            ? item.data()['requested_qty']
            : item.data()['approved_qty'];
        if (value != (baseline as num? ?? 0).toDouble() ||
            units[item.id] !=
                (order.data['status'] == 'completed'
                    ? finalReceivedUnit(item.data())
                    : MeasurementUnits.normalize(item.data()['unit_type']))) {
          hasChanges = true;
        }
      }
      if (order.data['status'] == 'pending' &&
          !order.items.any((item) => values[item.id]! > 0)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'At least one item must remain. Open the individual order to reject it entirely.',
            ),
          ),
        );
        return;
      }
    }
    final reason = hasChanges ? await askChangeReason(context) : '';
    if (reason == null || !mounted) return;
    if (changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Orders changed. Refresh before confirming.'),
        ),
      );
      return;
    }
    setState(() => busy = true);
    widget.onBusyChanged?.call(true);
    var done = 0;
    try {
      for (final order in candidates) {
        final status = order.data['status'];
        final quantities = {
          for (final item in order.items) item.id: values[item.id]!,
        };
        final changedItems = order.items
            .where(
              (i) =>
                  (order.data['status'] == 'completed'
                          ? finalReceivedQuantity(i.data())
                          : (i.data()['approved_qty'] as num? ?? 0)
                                .toDouble()) !=
                      values[i.id] ||
                  units[i.id] !=
                      (order.data['status'] == 'completed'
                          ? finalReceivedUnit(i.data())
                          : MeasurementUnits.normalize(i.data()['unit_type'])),
            )
            .toList();
        if (status == 'pending' || changedItems.isNotEmpty) {
          await service.saveOrder(
            widget.user,
            order,
            status == 'pending'
                ? quantities
                : {for (final item in changedItems) item.id: values[item.id]!},
            units: {
              for (final item
                  in (status == 'pending' ? order.items : changedItems))
                item.id: units[item.id]!,
            },
            changeReason: reason,
          );
          done++;
        }
      }
      if (mounted) {
        editing = false;
        widget.onEditingChanged?.call(false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Confirmed $done orders.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$done orders saved; remaining orders were not saved: $e',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          busy = false;
          editing = false;
        });
        widget.onBusyChanged?.call(false);
        widget.onEditingChanged?.call(false);
        await _refresh();
      }
    }
  }

  Future<void> _assign() async {
    final pending = orders
        .where((o) => !o.mixed && o.data['status'] == 'pending')
        .isNotEmpty;
    if (pending || editing || changed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Confirm and refresh all pending orders before assigning a Driver.',
          ),
        ),
      );
      return;
    }
    final candidates = orders
        .where((o) => !o.mixed && o.data['status'] == 'verified')
        .toList();
    if (candidates.isEmpty) return;
    final existingDrivers = orders
        .where(
          (o) =>
              !o.mixed &&
              [
                'assigned',
                'collected',
                'completed',
              ].contains(o.data['status']) &&
              '${o.data['driver_id'] ?? ''}'.isNotEmpty,
        )
        .map((o) => '${o.data['driver_id']}')
        .toSet();
    if (existingDrivers.length > 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This date already has multiple assigned Drivers. Review those orders individually.',
          ),
        ),
      );
      return;
    }
    try {
      final drivers = await widget.database
          .collection('users')
          .where('role', isEqualTo: 'Driver')
          .get();
      if (!mounted) return;
      final driver = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Assign Driver'),
          children: [
            if (!drivers.docs.any(
              (d) =>
                  d.data()['active'] == true &&
                  (existingDrivers.isEmpty || existingDrivers.contains(d.id)),
            ))
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('No active Drivers.'),
              ),
            for (final d in drivers.docs.where(
              (d) =>
                  d.data()['active'] == true &&
                  (existingDrivers.isEmpty || existingDrivers.contains(d.id)),
            ))
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, d.id),
                child: Text('${d.data()['name'] ?? d.id}'),
              ),
          ],
        ),
      );
      if (driver == null || !mounted) return;
      setState(() => busy = true);
      widget.onBusyChanged?.call(true);
      var done = 0;
      try {
        for (final order in candidates) {
          await service.assign(widget.user, order, driver);
          done++;
        }
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('Assigned $done orders.')));
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '$done orders assigned; remaining orders were not assigned: $e',
              ),
            ),
          );
        }
      } finally {
        if (mounted) {
          setState(() => busy = false);
          widget.onBusyChanged?.call(false);
          await _refresh();
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not load Drivers: $e')));
      }
    }
  }

  List<PasarDayOrder> get _visibleOrders => orders.where((o) {
    final status = o.data['status'];
    return switch (statusFilter) {
      'adjusted' =>
        o.data['quantity_adjusted'] == true || o.data['pm_edited'] == true,
      'assigned' => status == 'assigned',
      'completed' => status == 'collected' || status == 'completed',
      'other' => status == 'rejected' || status == 'cancelled',
      _ => status == 'pending' || status == 'verified',
    };
  }).toList();

  @override
  Widget build(BuildContext context) {
    if (widget.date == null) {
      return const Center(child: Text('Choose a date to review Pasar orders.'));
    }
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(child: Text('Could not load Pasar orders: $error'));
    }
    final mixed = _visibleOrders.where((o) => o.mixed).toList();
    final regular = _visibleOrders.where((o) => !o.mixed).toList();
    final branchNames = {...branches};
    for (final o in regular) {
      final id = '${o.data['branch_id'] ?? ''}';
      branchNames.putIfAbsent(id, () => id);
    }
    final rows =
        <
          String,
          List<(PasarDayOrder, QueryDocumentSnapshot<Map<String, dynamic>>)>
        >{};
    for (final order in regular) {
      for (final item in order.items) {
        final d = item.data();
        final name = '${d['item_name'] ?? 'Item'}';
        final group =
            '${d['pasar_supplier'] ?? pasarSupplierForName(name) ?? 'Earlier items'}';
        final unit =
            units[item.id] ?? MeasurementUnits.normalize(d['unit_type']);
        rows.putIfAbsent('$group|$name|$unit', () => []).add((order, item));
      }
    }
    final keys = rows.keys.toList()..sort();
    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (value, label) in [
                ('review', 'To review'),
                ('assigned', 'Assigned'),
                ('completed', 'Collected / Completed'),
                ('other', 'Rejected / Cancelled'),
                ('adjusted', 'Adjusted'),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(label),
                    selected: statusFilter == value,
                    onSelected: busy
                        ? null
                        : (_) {
                            if (editing) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Confirm or cancel your edits first.',
                                  ),
                                ),
                              );
                              return;
                            }
                            setState(() => statusFilter = value);
                          },
                  ),
                ),
            ],
          ),
        ),
        if (changed)
          const Padding(
            padding: EdgeInsets.all(8),
            child: Text('Orders changed. Refresh before confirming.'),
          ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                onPressed:
                    busy ||
                        regular.isEmpty ||
                        ['other', 'adjusted'].contains(statusFilter)
                    ? null
                    : () {
                        if (editing) {
                          setState(() => editing = false);
                          widget.onEditingChanged?.call(false);
                          _refresh();
                        } else {
                          setState(() => editing = true);
                          widget.onEditingChanged?.call(true);
                        }
                      },
                icon: Icon(editing ? LucideIcons.x : LucideIcons.pencil),
                label: Text(editing ? 'Cancel edit' : 'Edit'),
              ),
              FilledButton(
                onPressed:
                    busy ||
                        regular.isEmpty ||
                        changed ||
                        ['other', 'adjusted'].contains(statusFilter)
                    ? null
                    : _confirm,
                child: const Text('Confirm'),
              ),
              const SizedBox(width: 8),
              if (widget.user.role == 'PM')
                FilledButton.tonalIcon(
                  onPressed:
                      busy ||
                          statusFilter != 'review' ||
                          !regular.any((o) => o.data['status'] == 'verified')
                      ? null
                      : _assign,
                  icon: const Icon(LucideIcons.truck),
                  label: const Text('Assign Driver'),
                ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: busy || editing ? null : _refresh,
                icon: const Icon(LucideIcons.refreshCw),
              ),
              IconButton(
                tooltip: groupsExpanded
                    ? 'Collapse all suppliers'
                    : 'Expand all suppliers',
                onPressed: () =>
                    setState(() => groupsExpanded = !groupsExpanded),
                icon: Icon(
                  groupsExpanded
                      ? LucideIcons.chevronsUpDown
                      : LucideIcons.chevronsDownUp,
                ),
              ),
            ],
          ),
        ),
        if (busy) const LinearProgressIndicator(),
        Expanded(
          child: keys.isEmpty && mixed.isEmpty
              ? const Center(child: Text('No Pasar orders for this date.'))
              : ListView(
                  children: [
                    if (regular.isNotEmpty)
                      ExpansionTile(
                        title: Text('Individual orders (${regular.length})'),
                        children: [
                          for (final order in regular)
                            ListTile(
                              key: Key('pasar-order-${order.id}'),
                              dense: true,
                              title: Text(
                                branchNameOnly(
                                  '${order.data['branch_id'] ?? ''}',
                                  branchNames['${order.data['branch_id']}'],
                                ),
                              ),
                              subtitle: Text(
                                orderDetails([
                                  '${order.data['status']}',
                                  orderTimeLabel(order.data['created_at']),
                                ]),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (order.data['quantity_adjusted'] == true ||
                                      order.data['pm_edited'] == true)
                                    const Tooltip(
                                      message: 'Quantity adjusted',
                                      child: Icon(LucideIcons.info),
                                    ),
                                  const Icon(LucideIcons.chevronRight),
                                ],
                              ),
                              onTap: () {
                                if (editing || busy) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Confirm or cancel your edits first.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                Navigator.push(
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
                                );
                              },
                            ),
                        ],
                      ),
                    if (mixed.isNotEmpty)
                      ExpansionTile(
                        initiallyExpanded: true,
                        title: const Text('Earlier mixed orders'),
                        subtitle: const Text(
                          'Open these orders individually to review their destinations.',
                        ),
                        children: [
                          for (final order in mixed)
                            ListTile(
                              dense: true,
                              title: Text(
                                '${branchNameOnly('${order.data['branch_id'] ?? ''}', branchNames['${order.data['branch_id']}'])} · ${order.data['status']}',
                              ),
                              trailing: const Icon(LucideIcons.chevronRight),
                              onTap: () {
                                if (editing || busy) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Confirm or cancel your edits first.',
                                      ),
                                    ),
                                  );
                                  return;
                                }
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    settings: rememberedPage('order', {
                                      'id': order.id,
                                      'supplier': 'Pasar',
                                    }),
                                    builder: (_) => OrderWorkspaceScreen(
                                      user: widget.user,
                                      orderId: order.id,
                                      database: widget.database,
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    for (final group
                        in keys.map((key) => key.split('|')[0]).toSet())
                      ExpansionTile(
                        key: ValueKey('$group-$groupsExpanded'),
                        initiallyExpanded: groupsExpanded,
                        title: Text(
                          group,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        children: [
                          _supplierTable(group, keys, rows, branchNames),
                        ],
                      ),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _supplierTable(
    String group,
    List<String> keys,
    Map<
      String,
      List<(PasarDayOrder, QueryDocumentSnapshot<Map<String, dynamic>>)>
    >
    rows,
    Map<String, String> branchNames,
  ) {
    final groupKeys = keys.where((key) => key.split('|')[0] == group).toList();
    final ids =
        <String>{
          for (final key in groupKeys)
            for (final line in rows[key]!) '${line.$1.data['branch_id'] ?? ''}',
        }.where((id) => id.isNotEmpty).toList()..sort(
          (a, b) => (branchNames[a] ?? a).compareTo(branchNames[b] ?? b),
        );
    final scroll = tableScrollControllers.putIfAbsent(
      group,
      ScrollController.new,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Scrollbar(
        controller: scroll,
        thumbVisibility: true,
        scrollbarOrientation: ScrollbarOrientation.bottom,
        child: SingleChildScrollView(
          controller: scroll,
          scrollDirection: Axis.horizontal,
          child: DataTable(
            key: ValueKey('pasar-table-$group'),
            horizontalMargin: 12,
            columnSpacing: 16,
            headingRowColor: WidgetStatePropertyAll(
              Theme.of(context).colorScheme.surfaceContainerHighest,
            ),
            columns: [
              const DataColumn(label: Text('Item')),
              const DataColumn(label: Text('Unit')),
              for (final id in ids)
                DataColumn(
                  label: Tooltip(
                    message: branchNames[id] ?? id,
                    child: Text(compactBranchLabel(id, branchNames[id] ?? id)),
                  ),
                ),
              const DataColumn(label: Text('Total'), numeric: true),
            ],
            rows: [
              for (final key in groupKeys)
                DataRow(
                  cells: [
                    DataCell(
                      SizedBox(
                        width: MediaQuery.sizeOf(context).width < 600
                            ? 130
                            : 180,
                        child: Text(key.split('|')[1], maxLines: 2),
                      ),
                    ),
                    DataCell(Text(key.split('|')[2])),
                    for (final branch in ids)
                      DataCell(
                        _cell(
                          rows[key]!
                              .where((v) => v.$1.data['branch_id'] == branch)
                              .toList(),
                        ),
                      ),
                    DataCell(
                      Text(
                        _quantity(
                          rows[key]!.fold<double>(
                            0,
                            (total, v) =>
                                total +
                                (double.tryParse(
                                      controllers[v.$2.id]?.text ?? '',
                                    ) ??
                                    0),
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

  Widget _cell(
    List<(PasarDayOrder, QueryDocumentSnapshot<Map<String, dynamic>>)> lines,
  ) {
    if (lines.isEmpty) return const Text('—');
    final total = lines.fold<double>(
      0,
      (total, l) =>
          total + (double.tryParse(controllers[l.$2.id]?.text ?? '') ?? 0),
    );
    if (!editing) return Text(_quantity(total));
    if (lines.length == 1 && MediaQuery.sizeOf(context).width >= 600) {
      final id = lines.single.$2.id;
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 68,
            child: TextField(
              controller: controllers[id],
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(isDense: true),
            ),
          ),
          _unitSelector(id),
          IconButton(
            tooltip: 'Remove item from this branch',
            icon: const Icon(LucideIcons.minusCircle),
            onPressed: () => setState(() => controllers[id]!.text = '0'),
          ),
        ],
      );
    }
    return TextButton(
      onPressed: () => showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('Edit individual orders'),
            content: SizedBox(
              width: 320,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final line in lines)
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: controllers[line.$2.id],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: InputDecoration(
                                labelText: orderDetails([
                                  'Order ${lines.indexOf(line) + 1}',
                                  orderTimeLabel(line.$1.data['created_at']),
                                ]),
                              ),
                              onChanged: (_) => setState(() {}),
                            ),
                          ),
                          _unitSelector(
                            line.$2.id,
                            afterChange: () => update(() {}),
                          ),
                          IconButton(
                            tooltip: 'Remove item from this order',
                            icon: const Icon(LucideIcons.minusCircle),
                            onPressed: () {
                              setState(
                                () => controllers[line.$2.id]!.text = '0',
                              );
                              update(() {});
                            },
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
      child: Text('${_quantity(total)} (${lines.length})'),
    );
  }

  Widget _unitSelector(String id, {VoidCallback? afterChange}) =>
      DropdownButton<String>(
        key: ValueKey('pasar-unit-$id'),
        value: units[id],
        items: [
          for (final unit in MeasurementUnits.values)
            DropdownMenuItem(value: unit, child: Text(unit)),
        ],
        onChanged: busy
            ? null
            : (value) {
                if (value == null) return;
                setState(() => units[id] = value);
                afterChange?.call();
              },
      );

  String _quantity(double n) =>
      n.toStringAsFixed(3).replaceFirst(RegExp(r'\.?0+$'), '');
}
