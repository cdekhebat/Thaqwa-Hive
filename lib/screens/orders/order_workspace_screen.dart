import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../core/measurement_units.dart';
import '../../models/app_user.dart';
import '../../models/item.dart';
import '../../services/item_service.dart';
import '../../services/order_issue_service.dart';
import '../../services/workflow_service.dart';
import '../../modules/excel_export/workbook_export.dart';
import '../../widgets/order_components.dart';

class OrderWorkspaceScreen extends StatefulWidget {
  const OrderWorkspaceScreen({
    super.key,
    required this.user,
    required this.orderId,
    this.database,
  });
  final AppUser user;
  final String orderId;
  final FirebaseFirestore? database;
  @override
  State<OrderWorkspaceScreen> createState() => _OrderWorkspaceScreenState();
}

class _OrderWorkspaceScreenState extends State<OrderWorkspaceScreen> {
  late final FirebaseFirestore db;
  final quantities = <String, TextEditingController>{};
  final units = <String, String>{};
  final rejectionReasons = <String, TextEditingController>{};
  final note = TextEditingController();
  final payment = TextEditingController();
  Map<String, dynamic>? order;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> items = [];
  bool loading = true, busy = false;
  bool changedRemotely = false;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? watch;
  String? error;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    _load();
    watch = db
        .collection('branch_orders')
        .doc(widget.orderId)
        .snapshots()
        .listen((doc) {
          if (mounted &&
              !busy &&
              order != null &&
              doc.exists &&
              ((doc.data()!['revision'] ?? 0) != (order!['revision'] ?? 0) ||
                  doc.data()!['status'] != order!['status'])) {
            setState(() => changedRemotely = true);
          }
        }, onError: (Object e) {});
  }

  @override
  void dispose() {
    watch?.cancel();
    for (final c in quantities.values) {
      c.dispose();
    }
    for (final c in rejectionReasons.values) {
      c.dispose();
    }
    note.dispose();
    payment.dispose();
    super.dispose();
  }

  String get action {
    if (changedRemotely) return '';
    final status = order?['status'];
    if (widget.user.role == 'SV' && status == 'pending') return 'edit';
    if (['Owner', 'PM'].contains(widget.user.role) && status == 'pending') {
      return 'verify';
    }
    if (['Owner', 'PM'].contains(widget.user.role) && status != null) {
      return 'manager_edit';
    }
    if (widget.user.role == 'Driver' && status == 'assigned') return 'collect';
    if (widget.user.role == 'Driver' && status == 'collected') return 'deliver';
    return '';
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final doc = await db
          .collection('branch_orders')
          .doc(widget.orderId)
          .get(const GetOptions(source: Source.server));
      if (!doc.exists) throw StateError('Order not found.');
      final data = doc.data()!;
      final result = await db
          .collection('order_items')
          .where('branch_order_id', isEqualTo: widget.orderId)
          .where('branch_id', isEqualTo: data['branch_id'])
          .get(const GetOptions(source: Source.server));
      if (!mounted) return;
      order = data;
      changedRemotely = false;
      items = result.docs
        ..sort((a, b) {
          final x = a.data(), y = b.data();
          final rank = {'Pasar': 0, 'Balaji': 1, 'Admin Store': 2};
          final cmp = (rank[x['supplier']] ?? 3).compareTo(
            rank[y['supplier']] ?? 3,
          );
          return cmp != 0
              ? cmp
              : '${x['item_name']}'.compareTo('${y['item_name']}');
        });
      for (final c in quantities.values) {
        c.dispose();
      }
      for (final c in rejectionReasons.values) {
        c.dispose();
      }
      quantities.clear();
      units.clear();
      rejectionReasons.clear();
      for (final item in items) {
        final data = item.data();
        final field = action == 'collect'
            ? 'approved_qty'
            : action == 'deliver'
            ? 'collected_qty'
            : action == 'manager_edit'
            ? 'approved_qty'
            : 'requested_qty';
        quantities[item.id] = TextEditingController(
          text: '${data[field] ?? 0}',
        );
        rejectionReasons[item.id] = TextEditingController(
          text: '${data['rejection_reason'] ?? ''}',
        );
        units[item.id] = MeasurementUnits.normalize(data['unit_type']);
      }
      note.text = '${data['note'] ?? ''}';
      payment.text = '${data['payment'] ?? 0}';
    } catch (e) {
      error = 'Could not load this order. $e';
    }
    if (mounted) setState(() => loading = false);
  }

  Future<void> _save(String command, {String driverId = ''}) async {
    if (busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${_label(command)}?'),
        content: Text(
          command == 'verify'
              ? 'This locks supervisor editing.'
              : command == 'reject'
              ? 'The supervisor will see the rejection reason. The Purchase Manager can still edit the order later.'
              : 'Confirm the changes shown on this order.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => busy = true);
    try {
      final values = <String, double>{};
      if ([
        'edit',
        'verify',
        'manager_edit',
        'collect',
        'deliver',
      ].contains(command)) {
        for (final e in quantities.entries) {
          final value = double.tryParse(e.value.text);
          if (value == null || !value.isFinite || value < 0) {
            throw StateError('Enter valid quantities.');
          }
          values[e.key] = value;
        }
      }
      await WorkflowService(db).save(
        user: widget.user,
        orderId: widget.orderId,
        revision: (order!['revision'] as num? ?? 0).toInt(),
        action: command,
        quantities: values,
        rejectionReasons: {
          for (final entry in rejectionReasons.entries)
            entry.key: entry.value.text.trim(),
        },
        units: {for (final id in values.keys) id: units[id] ?? 'unit'},
        note: note.text.trim(),
        driverId: driverId,
        payment: double.tryParse(payment.text) ?? double.nan,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Order updated.')));
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _assign() async {
    try {
      final drivers = await db
          .collection('users')
          .where('role', isEqualTo: 'Driver')
          .where('active', isEqualTo: true)
          .get();
      if (!mounted) return;
      final id = await showDialog<String>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Assign driver'),
          children: [
            if (drivers.docs.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No active drivers. Ask admin to enable a Driver account.',
                ),
              ),
            for (final d in drivers.docs)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, d.id),
                child: Text('${d.data()['name']}'),
              ),
          ],
        ),
      );
      if (id != null) await _save('assign', driverId: id);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  String _label(String command) => switch (command) {
    'edit' => 'Save changes',
    'verify' => 'Verify order',
    'manager_edit' => 'Save PM changes',
    'reject' => 'Reject order',
    'collect' => 'Confirm collection',
    'deliver' => 'Complete delivery',
    'cancel' => 'Cancel order',
    'assign' => 'Assign driver',
    _ => command,
  };

  Future<void> _reportProblem() async {
    String type = 'Shortage';
    String itemId = '';
    final details = TextEditingController();
    final quantity = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Report a problem'),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: type,
                    decoration: const InputDecoration(
                      labelText: 'Problem type',
                    ),
                    items: [
                      for (final value in [
                        'Shortage',
                        'Damaged',
                        'Unavailable',
                        'Delivery',
                        'Other',
                      ])
                        DropdownMenuItem(value: value, child: Text(value)),
                    ],
                    onChanged: (value) => update(() => type = value!),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: itemId,
                    decoration: const InputDecoration(labelText: 'Item'),
                    isExpanded: true,
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('General order problem'),
                      ),
                      for (final item in items)
                        DropdownMenuItem(
                          value: item.id,
                          child: Text(
                            '${item.data()['item_name']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => update(() => itemId = value!),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: quantity,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Affected quantity (optional)',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: details,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'What happened?',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Submit report'),
            ),
          ],
        ),
      ),
    );
    if (submitted != true || !mounted) {
      details.dispose();
      quantity.dispose();
      return;
    }
    setState(() => busy = true);
    try {
      await OrderIssueService(db).report(
        user: widget.user,
        orderId: widget.orderId,
        type: type,
        details: details.text,
        itemId: itemId,
        affectedQuantity: quantity.text.trim().isEmpty
            ? 0
            : double.tryParse(quantity.text) ?? double.nan,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Problem report submitted.')),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      details.dispose();
      quantity.dispose();
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _addItem() async {
    try {
      if (items.any((d) {
        final baselineField = action == 'manager_edit'
            ? 'approved_qty'
            : 'requested_qty';
        final current = double.tryParse(quantities[d.id]!.text);
        final baseline = (d.data()[baselineField] as num? ?? 0).toDouble();
        return current == null || current != baseline;
      })) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Save quantity changes before adding another item.'),
          ),
        );
        return;
      }
      final existing = items.map((d) => d.data()['item_id']).toSet();
      final catalog = await ItemService(db).activeItems().first;
      if (!mounted) return;
      String search = '';
      final selected = await showDialog<Item>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, update) => AlertDialog(
            title: const Text('Add item'),
            content: SizedBox(
              width: 400,
              height: 400,
              child: Column(
                children: [
                  TextField(
                    decoration: const InputDecoration(
                      hintText: 'Search inventory',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (v) => update(() => search = v.toLowerCase()),
                  ),
                  Expanded(
                    child: ListView(
                      children: [
                        for (final item in catalog.where(
                          (i) =>
                              !existing.contains(i.id) &&
                              '${i.name} ${i.supplier}'.toLowerCase().contains(
                                search,
                              ),
                        ))
                          ListTile(
                            title: Text(item.name),
                            subtitle: Text('${item.supplier} / ${item.unit}'),
                            onTap: () => Navigator.pop(context, item),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ),
      );
      if (selected == null || !mounted) return;
      setState(() => busy = true);
      await WorkflowService(db).addItem(
        widget.user,
        widget.orderId,
        (order!['revision'] as num? ?? 0).toInt(),
        selected,
      );
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final manager = ['Owner', 'PM'].contains(widget.user.role);
    final managerCanAssign = manager && order?['status'] == 'verified';
    return Scaffold(
      appBar: AppBar(
        title: const Text('Order Review'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: busy ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Export Excel',
            onPressed: order == null || busy
                ? null
                : () async {
                    try {
                      await WorkbookExport.shareOrder(
                        order!,
                        items.map((d) => d.data()).toList(),
                      );
                    } catch (e) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Export failed: $e')),
                        );
                      }
                    }
                  },
            icon: const Icon(Icons.download_outlined),
          ),
        ],
      ),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error!),
                  TextButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                OrderHeaderPanel(
                  title: '${order!['branch_id']}',
                  subtitle: '${order!['date']} | Order ${widget.orderId}',
                  status: '${order!['status']}',
                ),
                if ('${order!['rejection_reason'] ?? ''}'.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFE8E8),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Rejected: ${order!['rejection_reason']}',
                      style: const TextStyle(
                        color: Color(0xFF8A1C1C),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                if (changedRemotely)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3CD),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text(
                      'This order changed. Refresh to review the latest version.',
                      style: TextStyle(color: Color(0xFF755600)),
                    ),
                  ),
                if (order!['pm_edited'] == true)
                  Container(
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.paleGreen,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.edit_note, color: AppColors.green),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'This order was edited by the Purchase Manager.',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                for (var i = 0; i < items.length; i++) ...[
                  if (i == 0 ||
                      items[i - 1].data()['supplier'] !=
                          items[i].data()['supplier'])
                    OrderSectionLabel(
                      '${items[i].data()['supplier'] ?? 'Unassigned'}',
                    ),
                  _row(items[i]),
                ],
                const SizedBox(height: 16),
                if (['edit', 'verify', 'manager_edit'].contains(action))
                  TextButton.icon(
                    onPressed: busy ? null : _addItem,
                    icon: const Icon(Icons.add),
                    label: const Text('Add item'),
                  ),
                if (action.isNotEmpty)
                  TextField(
                    controller: note,
                    decoration: InputDecoration(
                      labelText: action == 'verify'
                          ? 'Verification note / whole-order rejection reason'
                          : 'Notes',
                    ),
                    maxLines: 2,
                  ),
                if (action == 'collect')
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: TextField(
                      controller: payment,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Total payment (RM)',
                      ),
                    ),
                  ),
                if (action.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: ElevatedButton.icon(
                      onPressed: busy ? null : () => _save(action),
                      icon: Icon(_actionIcon(action)),
                      label: Text(busy ? 'Saving...' : _label(action)),
                    ),
                  ),
                if (action == 'verify')
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _save('reject'),
                    icon: const Icon(Icons.block_outlined),
                    label: const Text('Reject order'),
                  ),
                if (action == 'edit')
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _save('cancel'),
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Cancel order'),
                  ),
                if (managerCanAssign)
                  ElevatedButton.icon(
                    onPressed: busy ? null : _assign,
                    icon: const Icon(Icons.local_shipping_outlined),
                    label: const Text('Assign driver'),
                  ),
                if (widget.user.role == 'Driver' &&
                    [
                      'assigned',
                      'collected',
                      'completed',
                    ].contains(order!['status']))
                  OutlinedButton.icon(
                    onPressed: busy ? null : _reportProblem,
                    icon: const Icon(Icons.report_problem_outlined),
                    label: const Text('Report shortage or problem'),
                  ),
                const OrderSectionLabel('Problems'),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: db
                      .collection('branch_orders')
                      .doc(widget.orderId)
                      .collection('issues')
                      .orderBy('created_at', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Problem reports unavailable.');
                    }
                    final issues =
                        snapshot.data?.docs ??
                        <QueryDocumentSnapshot<Map<String, dynamic>>>[];
                    if (issues.isEmpty) {
                      return const Text(
                        'No shortages or problems reported.',
                        style: TextStyle(color: AppColors.muted),
                      );
                    }
                    return Column(
                      children: [
                        for (final issue in issues)
                          OrderListRow(
                            icon: Icons.report_problem_outlined,
                            title:
                                '${issue.data()['type']} - ${issue.data()['item_name']}'
                                    .replaceFirst(RegExp(r' - $'), ''),
                            subtitle:
                                '${issue.data()['details']} | Qty ${issue.data()['affected_quantity'] ?? 0}',
                            status: '${issue.data()['status'] ?? 'open'}',
                          ),
                      ],
                    );
                  },
                ),
                const OrderSectionLabel('Change history'),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: db
                      .collection('branch_orders')
                      .doc(widget.orderId)
                      .collection('events')
                      .orderBy('at', descending: true)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return const Text('Change history unavailable.');
                    }
                    return Column(
                      children: [
                        for (final e
                            in snapshot.data?.docs ??
                                <QueryDocumentSnapshot<Map<String, dynamic>>>[])
                          OrderListRow(
                            icon: Icons.history,
                            title:
                                '${e.data()['action']} - ${e.data()['name']}',
                            subtitle:
                                '${(e.data()['at'] as Timestamp?)?.toDate().toLocal().toString().split('.').first ?? ''} ${e.data()['note'] ?? ''}',
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
    );
  }

  Widget _row(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    final c = quantities[doc.id]!;
    final rejection = rejectionReasons[doc.id]!;
    final quantityEditable =
        action == 'edit' || action == 'verify' || action == 'manager_edit';
    final unitEditable = action == 'verify' || action == 'manager_edit';
    final driverConfirming = action == 'collect' || action == 'deliver';
    final driverQuantityLabel = action == 'collect'
        ? 'To collect'
        : 'To deliver';
    final discrepancy =
        (d['collected_qty'] as num? ?? 0) - (d['delivered_qty'] as num? ?? 0);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.line),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${d['item_name']}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          Text('${d['category'] ?? ''} / ${units[doc.id] ?? d['unit_type']}'),
          if (quantityEditable) ...[
            Row(
              children: [
                IconButton(
                  tooltip: 'Subtract',
                  onPressed: busy
                      ? null
                      : () => setState(() {
                          final v = double.tryParse(c.text) ?? 0;
                          if (v > 0) {
                            c.text = '${(v - 1).clamp(0, double.infinity)}';
                          }
                        }),
                  icon: const Icon(Icons.remove_circle_outline),
                ),
                SizedBox(
                  width: 90,
                  child: TextField(
                    key: Key('quantity-editor-${doc.id}'),
                    controller: c,
                    enabled: !busy,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textAlign: TextAlign.center,
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                IconButton(
                  tooltip: 'Add',
                  onPressed: busy
                      ? null
                      : () => setState(
                          () =>
                              c.text = '${(double.tryParse(c.text) ?? 0) + 1}',
                        ),
                  icon: const Icon(Icons.add_circle_outline),
                ),
                const Spacer(),
                if (['edit', 'verify', 'manager_edit'].contains(action))
                  IconButton(
                    tooltip: action == 'edit'
                        ? 'Remove from request'
                        : 'Exclude item from approval',
                    onPressed: busy ? null : () => setState(() => c.text = '0'),
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
            if (unitEditable)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: DropdownButtonFormField<String>(
                  key: Key('unit-editor-${doc.id}'),
                  initialValue: units[doc.id],
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Unit'),
                  items: [
                    for (final unit in MeasurementUnits.values)
                      DropdownMenuItem(value: unit, child: Text(unit)),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => units[doc.id] = value!),
                ),
              ),
          ],
          if (['verify', 'manager_edit'].contains(action) &&
              (double.tryParse(c.text) ?? 0) == 0)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: TextField(
                key: Key('rejection-reason-${doc.id}'),
                controller: rejection,
                decoration: const InputDecoration(
                  labelText: 'Rejection reason',
                  prefixIcon: Icon(Icons.info_outline),
                ),
              ),
            ),
          if (driverConfirming)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  Text(
                    driverQuantityLabel,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const Spacer(),
                  Text(
                    '${c.text} ${d['unit_type']}',
                    key: Key('driver-fixed-quantity-${doc.id}'),
                    style: const TextStyle(
                      color: AppColors.green,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ],
              ),
            ),
          Text(
            'Requested: ${d['requested_qty']}  Approved: ${d['approved_qty']}',
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          if ('${d['rejection_reason'] ?? ''}'.isNotEmpty)
            Text(
              'Rejected: ${d['rejection_reason']}',
              style: const TextStyle(color: Color(0xFF8A1C1C)),
            ),
          if (['collected', 'completed'].contains(order!['status']))
            Text(
              'Collected: ${d['collected_qty']}  Delivered: ${d['delivered_qty']}',
            ),
          if (order!['status'] == 'completed' && discrepancy != 0)
            Text(
              'Delivery difference: $discrepancy',
              style: const TextStyle(color: Colors.red),
            ),
        ],
      ),
    );
  }

  IconData _actionIcon(String command) => switch (command) {
    'edit' => Icons.save_outlined,
    'verify' => Icons.verified_outlined,
    'manager_edit' => Icons.save_outlined,
    'reject' => Icons.block_outlined,
    'collect' => Icons.inventory_2_outlined,
    'deliver' => Icons.check_circle_outline,
    _ => Icons.check,
  };
}
