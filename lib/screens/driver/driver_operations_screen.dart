import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../core/app_theme.dart';
import '../../core/measurement_units.dart';
import '../../core/responsive.dart';
import '../../models/app_user.dart';
import '../../models/driver_manifest.dart';
import '../../services/driver_workflow_service.dart';
import '../../widgets/order_components.dart';
import '../../widgets/notification_bell.dart';

class DriverOperationsScreen extends StatefulWidget {
  const DriverOperationsScreen({
    super.key,
    required this.user,
    required this.onLogout,
    this.database,
  });

  final AppUser user;
  final Future<void> Function() onLogout;
  final FirebaseFirestore? database;

  @override
  State<DriverOperationsScreen> createState() => _DriverOperationsScreenState();
}

class _DriverOperationsScreenState extends State<DriverOperationsScreen> {
  late final DriverWorkflowService service;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> orderStream;
  final purchaseDrafts = <String, _QuantityDraft>{};
  final deliveryDrafts = <String, Map<String, _QuantityDraft>>{};
  String? selectedDate;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    service = DriverWorkflowService(
      widget.database ?? FirebaseFirestore.instance,
    );
    orderStream = service.orders(widget.user);
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Scaffold(
      appBar: AppBar(
        title: const Text('Driver Operations'),
        actions: [
          NotificationBell(user: widget.user, database: widget.database),
          IconButton(
            tooltip: 'Log out',
            onPressed: widget.onLogout,
            icon: const Icon(Icons.logout),
          ),
        ],
        bottom: const TabBar(
          tabs: [
            Tab(icon: Icon(Icons.shopping_cart_outlined), text: 'Purchase'),
            Tab(icon: Icon(Icons.local_shipping_outlined), text: 'Delivery'),
          ],
        ),
      ),
      body: ResponsiveContent(
        child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: orderStream,
          builder: (context, orderSnapshot) {
            if (orderSnapshot.hasError) {
              return _Message(
                icon: Icons.lock_outline,
                text:
                    'Unable to load assigned orders. Ask the admin to confirm '
                    'that this account is active with the Driver role.',
              );
            }
            if (!orderSnapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            if (orderSnapshot.data!.docs.isEmpty) {
              return const _Message(
                icon: Icons.inventory_2_outlined,
                text: 'No orders are assigned to you yet.',
              );
            }
            return FutureBuilder<DriverManifest>(
              future: service.loadManifest(orderSnapshot.data!.docs),
              builder: (context, manifestSnapshot) {
                if (manifestSnapshot.hasError) {
                  return _Message(
                    icon: Icons.error_outline,
                    text:
                        'Could not prepare the Driver checklist. '
                        '${manifestSnapshot.error}',
                  );
                }
                if (!manifestSnapshot.hasData) {
                  return const Center(child: CircularProgressIndicator());
                }
                final manifest = manifestSnapshot.data!;
                final dates = manifest.dates;
                final date = dates.contains(selectedDate)
                    ? selectedDate!
                    : dates.first;
                return Column(
                  children: [
                    _DateBar(
                      value: date,
                      dates: dates,
                      onChanged: (value) {
                        setState(() {
                          selectedDate = value;
                          purchaseDrafts.clear();
                          deliveryDrafts.clear();
                        });
                      },
                    ),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _purchaseView(manifest, date),
                          _deliveryView(manifest, date),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    ),
  );

  Widget _purchaseView(DriverManifest manifest, String date) {
    final lines = manifest.purchaseLines(date);
    if (lines.isEmpty) {
      final hasDelivery = manifest.deliveryOrders(date).isNotEmpty;
      return _Message(
        icon: hasDelivery ? Icons.task_alt : Icons.shopping_cart_outlined,
        text: hasDelivery
            ? 'Purchase list confirmed. Continue in the Delivery tab.'
            : 'No assigned purchase list for this date.',
      );
    }
    const suppliers = ['Pasar', 'Balaji', 'Admin Store'];
    final allChecked = lines.every(
      (line) => purchaseDrafts.containsKey(line.id),
    );
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '${lines.length} branch items to purchase',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: () => setState(() {
                  for (final line in lines) {
                    purchaseDrafts[line.id] = _QuantityDraft(
                      line.approvedQty,
                      line.unit,
                    );
                  }
                }),
                icon: const Icon(Icons.done_all, size: 18),
                label: const Text('All correct'),
              ),
            ],
          ),
        ),
        Expanded(
          child: DefaultTabController(
            length: suppliers.length,
            child: Column(
              children: [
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
                        _supplierList(
                          supplier,
                          lines
                              .where((line) => line.supplier == supplier)
                              .toList(),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          minimum: const EdgeInsets.fromLTRB(12, 8, 12, 12),
          child: FilledButton.icon(
            onPressed: busy || !allChecked
                ? null
                : () => _confirmPurchases(manifest, date, lines),
            icon: busy
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.inventory_outlined),
            label: Text(
              allChecked
                  ? 'Confirm purchase list'
                  : 'Check all ${lines.length} branch items',
            ),
          ),
        ),
      ],
    );
  }

  Widget _supplierList(String supplier, List<DriverManifestLine> lines) {
    if (lines.isEmpty) {
      return _Message(
        icon: Icons.inventory_2_outlined,
        text: 'No items assigned from $supplier.',
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: lines.length,
      itemBuilder: (context, index) {
        final line = lines[index];
        final draft = purchaseDrafts[line.id];
        final shortage = draft != null && draft.quantity < line.approvedQty;
        return Container(
          margin: const EdgeInsets.only(bottom: 7),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(
              color: shortage ? const Color(0xFFE7B5B5) : AppColors.line,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: CheckboxListTile(
            key: Key('purchase-${line.id}'),
            value: draft != null,
            onChanged: busy
                ? null
                : (checked) => setState(() {
                    if (checked == true) {
                      purchaseDrafts[line.id] = _QuantityDraft(
                        line.approvedQty,
                        line.unit,
                      );
                    } else {
                      purchaseDrafts.remove(line.id);
                    }
                  }),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: const EdgeInsets.only(left: 8, right: 4),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    line.itemName,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
                Text(
                  draft == null
                      ? '${_qty(line.approvedQty)} ${line.unit}'
                      : '${_qty(draft.quantity)} ${draft.unit}',
                  style: TextStyle(
                    color: shortage ? Colors.red.shade700 : AppColors.green,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Text(
                '${line.branchName}  |  Required ${_qty(line.approvedQty)} ${line.unit}',
                style: const TextStyle(fontSize: 11, color: AppColors.muted),
              ),
            ),
            secondary: IconButton(
              tooltip: 'Adjust purchased quantity and unit',
              icon: const Icon(Icons.tune, color: AppColors.green),
              onPressed: busy ? null : () => _adjustPurchase(line),
            ),
          ),
        );
      },
    );
  }

  Widget _deliveryView(DriverManifest manifest, String date) {
    final orders = manifest.deliveryOrders(date);
    if (orders.isEmpty) {
      return const _Message(
        icon: Icons.local_shipping_outlined,
        text:
            'No branch deliveries are ready. Confirm the purchase list first.',
      );
    }
    final pending = orders.where((order) => order.status != 'completed');
    final completed = orders.where((order) => order.status == 'completed');
    final entries = <Object>[
      if (pending.isNotEmpty) ...['Pending deliveries', ...pending],
      if (completed.isNotEmpty) ...['Completed deliveries', ...completed],
    ];
    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: entries.length,
      itemBuilder: (context, index) {
        final entry = entries[index];
        if (entry is String) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
            child: Text(
              entry,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900),
            ),
          );
        }
        final order = entry as DriverAssignment;
        final lines = manifest.linesForOrder(order.id);
        final draft = deliveryDrafts.putIfAbsent(order.id, () => {});
        final completed = order.status == 'completed';
        final actionable = lines
            .where((line) => line.purchasedQty > 0)
            .toList();
        final allChecked = actionable.every(
          (line) => draft.containsKey(line.id),
        );
        final hasShortage = completed
            ? lines.any((line) => line.deliveredQty < line.purchasedQty)
            : draft.entries.any((entry) {
                final line = lines.firstWhere((line) => line.id == entry.key);
                return entry.value.quantity < line.purchasedQty;
              });
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            border: Border.all(color: AppColors.line),
            borderRadius: BorderRadius.circular(8),
          ),
          child: ExpansionTile(
            key: PageStorageKey(
              'delivery-${order.date}-${order.id}-${order.status}',
            ),
            shape: const Border(),
            collapsedShape: const Border(),
            leading: Icon(
              completed ? Icons.task_alt : Icons.store_outlined,
              color: AppColors.green,
            ),
            title: Text(
              order.branchName,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${lines.length} items | Order ${order.id}',
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
                const SizedBox(height: 4),
                OrderStatusChip(status: order.status),
              ],
            ),
            children: [
              const Divider(height: 1),
              for (final line in lines)
                _deliveryLine(order, line, draft, completed),
              if (hasShortage)
                const Padding(
                  padding: EdgeInsets.fromLTRB(12, 4, 12, 8),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber, size: 17, color: Colors.red),
                      SizedBox(width: 6),
                      Text(
                        'Delivery shortage recorded',
                        style: TextStyle(
                          color: Colors.red,
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              if (!completed)
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 4, 10, 10),
                  child: FilledButton.icon(
                    onPressed: busy || !allChecked
                        ? null
                        : () => _confirmDelivery(order, draft),
                    icon: const Icon(Icons.task_alt),
                    label: Text(
                      allChecked
                          ? 'Confirm ${order.branchName} delivery'
                          : 'Check all branch items',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _deliveryLine(
    DriverAssignment order,
    DriverManifestLine line,
    Map<String, _QuantityDraft> draft,
    bool completed,
  ) {
    final checked = completed || draft.containsKey(line.id);
    final delivered = completed
        ? _QuantityDraft(line.deliveredQty, line.deliveredUnit)
        : draft[line.id];
    final shortage =
        delivered != null && delivered.quantity < line.purchasedQty;
    return CheckboxListTile(
      key: Key('delivery-${line.id}'),
      value: checked,
      onChanged: completed || busy || line.purchasedQty <= 0
          ? null
          : (value) => setState(() {
              if (value == true) {
                draft[line.id] = _QuantityDraft(
                  line.purchasedQty,
                  line.purchasedUnit,
                );
              } else {
                draft.remove(line.id);
              }
            }),
      controlAffinity: ListTileControlAffinity.leading,
      dense: true,
      contentPadding: const EdgeInsets.only(left: 8, right: 4),
      title: Text(
        line.itemName,
        style: const TextStyle(fontWeight: FontWeight.w700),
      ),
      subtitle: Text(
        '${line.supplier} | Purchased ${_qty(line.purchasedQty)} ${line.purchasedUnit}',
        style: const TextStyle(fontSize: 11, color: AppColors.muted),
      ),
      secondary: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (delivered != null)
            Text(
              '${_qty(delivered.quantity)} ${delivered.unit}',
              style: TextStyle(
                color: shortage ? Colors.red.shade700 : AppColors.green,
                fontWeight: FontWeight.w900,
              ),
            ),
          if (!completed && line.purchasedQty > 0)
            IconButton(
              tooltip: 'Adjust delivered quantity',
              icon: const Icon(Icons.tune, color: AppColors.green),
              onPressed: busy ? null : () => _adjustDelivery(line, draft),
            ),
        ],
      ),
    );
  }

  Future<void> _adjustPurchase(DriverManifestLine line) async {
    final result = await _quantityDialog(
      title: line.itemName,
      label: 'Purchased quantity for ${line.branchName}',
      helper: 'Required ${_qty(line.approvedQty)} ${line.unit}',
      initial:
          purchaseDrafts[line.id] ??
          _QuantityDraft(line.approvedQty, line.unit),
    );
    if (result != null && mounted) {
      setState(() => purchaseDrafts[line.id] = result);
    }
  }

  Future<void> _adjustDelivery(
    DriverManifestLine line,
    Map<String, _QuantityDraft> draft,
  ) async {
    final value = await _quantityDialog(
      title: line.itemName,
      label: 'Delivered quantity',
      helper: 'Purchased ${_qty(line.purchasedQty)} ${line.purchasedUnit}',
      initial:
          draft[line.id] ??
          _QuantityDraft(line.purchasedQty, line.purchasedUnit),
    );
    if (value != null && mounted) setState(() => draft[line.id] = value);
  }

  Future<_QuantityDraft?> _quantityDialog({
    required String title,
    required String label,
    required String helper,
    required _QuantityDraft initial,
  }) async {
    final controller = TextEditingController(text: _qty(initial.quantity));
    var unit = MeasurementUnits.normalize(initial.unit);
    final result = await _showAdjustmentDialog<_QuantityDraft>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(title),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: label,
                  helperText: helper,
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Unit'),
                items: [
                  for (final value in MeasurementUnits.values)
                    DropdownMenuItem(value: value, child: Text(value)),
                ],
                onChanged: (value) => update(() => unit = value!),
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
                final quantity = double.tryParse(controller.text);
                if (quantity == null || !quantity.isFinite || quantity < 0) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Enter a valid quantity of zero or more.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(context, _QuantityDraft(quantity, unit));
              },
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  Future<void> _confirmPurchases(
    DriverManifest manifest,
    String date,
    List<DriverManifestLine> lines,
  ) async {
    final allocations = <String, double>{
      for (final line in lines) line.id: purchaseDrafts[line.id]!.quantity,
    };
    final units = <String, String>{
      for (final line in lines) line.id: purchaseDrafts[line.id]!.unit,
    };
    final changed = lines.any((line) {
      final draft = purchaseDrafts[line.id]!;
      return draft.quantity != line.approvedQty || draft.unit != line.unit;
    });
    final confirmed = await _confirm(
      'Confirm purchase list?',
      changed
          ? 'One or more purchased values differ from the PM order.'
          : 'All branch quantities are marked as purchased.',
    );
    if (!confirmed || !mounted) return;
    setState(() => busy = true);
    try {
      await service.confirmPurchases(
        user: widget.user,
        orders: manifest.assignments
            .where((order) => order.date == date && order.status == 'assigned')
            .toList(),
        allocations: allocations,
        units: units,
      );
      purchaseDrafts.clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Purchase checklist confirmed.')),
        );
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _confirmDelivery(
    DriverAssignment order,
    Map<String, _QuantityDraft> drafts,
  ) async {
    final confirmed = await _confirm(
      'Confirm branch delivery?',
      'The delivered quantities will be saved for ${order.branchName}.',
    );
    if (!confirmed || !mounted) return;
    setState(() => busy = true);
    try {
      await service.confirmDelivery(
        user: widget.user,
        order: order,
        quantities: {
          for (final entry in drafts.entries) entry.key: entry.value.quantity,
        },
        units: {
          for (final entry in drafts.entries) entry.key: entry.value.unit,
        },
      );
      deliveryDrafts.remove(order.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${order.branchName} delivery confirmed.')),
        );
      }
    } catch (error) {
      _showError(error);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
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
      ) ??
      false;

  void _showError(Object error) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('$error')));
  }
}

class _DateBar extends StatelessWidget {
  const _DateBar({
    required this.value,
    required this.dates,
    required this.onChanged,
  });

  final String value;
  final List<String> dates;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.paleGreen,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Row(
        children: [
          const Icon(Icons.calendar_today_outlined, size: 18),
          const SizedBox(width: 8),
          const Text(
            'Order date',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          const Spacer(),
          SizedBox(
            width: 116,
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: value,
                isDense: true,
                isExpanded: true,
                items: [
                  for (final date in dates)
                    DropdownMenuItem(value: date, child: Text(date)),
                ],
                onChanged: (value) {
                  if (value != null) onChanged(value);
                },
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 38, color: AppColors.green),
          const SizedBox(height: 12),
          Text(text, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _QuantityDraft {
  const _QuantityDraft(this.quantity, this.unit);

  final double quantity;
  final String unit;
}

Future<T?> _showAdjustmentDialog<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) async {
  final navigator = Navigator.of(context, rootNavigator: true);
  final route = DialogRoute<T>(
    context: context,
    builder: builder,
    themes: InheritedTheme.capture(from: context, to: navigator.context),
  );
  final result = await navigator.push(route);
  // Popping returns before the exit animation removes the text fields.
  // Keep their controllers alive until the dialog is fully unmounted.
  await route.completed;
  return result;
}

String _qty(double value) => value == value.roundToDouble()
    ? value.toInt().toString()
    : value
          .toStringAsFixed(2)
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
