import 'package:lucide_icons/lucide_icons.dart';
import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/page_restore_observer.dart';
import '../../core/order_label.dart';
import '../../core/responsive.dart';
import '../../core/branch_label.dart';
import '../../models/app_user.dart';
import '../../models/app_notification.dart';
import '../../services/app_notification_service.dart';
import '../../services/auth_service.dart';
import '../../services/workflow_service.dart';
import '../../modules/item_import/item_import_spreadsheet.dart';
import '../../widgets/order_components.dart';
import '../../widgets/appearance_settings.dart';
import '../driver/driver_operations_screen.dart';
import '../notifications/notification_center_screen.dart';
import 'pm_order_list_screen.dart';
import 'item_import_screen.dart';
import 'order_workspace_screen.dart';
import 'monthly_review_screen.dart';
import 'purchase_summary_screen.dart';
import 'pasar_catalog_screen.dart';
import 'pasar_day_table.dart';

class OperationsDashboard extends StatefulWidget {
  const OperationsDashboard({
    super.key,
    required this.user,
    required this.auth,
    this.database,
  });
  final AppUser user;
  final AuthService auth;
  final FirebaseFirestore? database;
  @override
  State<OperationsDashboard> createState() => _OperationsDashboardState();
}

class _OperationsDashboardState extends State<OperationsDashboard> {
  String filter = 'all', query = '';
  String destination = 'Pasar';
  bool pasarEditing = false;
  bool pasarBusy = false;
  DateTime? selectedDate = DateUtils.dateOnly(DateTime.now());
  late Stream<QuerySnapshot<Map<String, dynamic>>> stream;
  late Stream<QuerySnapshot<Map<String, dynamic>>> listStream;
  late final Stream<List<AppNotification>> notifications;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? branchSubscription;
  Map<String, String> branchNames = {};

  String _dateKey(DateTime value) =>
      '${value.year.toString().padLeft(4, '0')}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate ?? now,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 5, 12, 31),
      helpText: 'Select order date',
    );
    if (picked != null && mounted) {
      setState(() => selectedDate = DateUtils.dateOnly(picked));
    }
  }

  @override
  void initState() {
    super.initState();
    notifications = AppNotificationService(
      widget.database ?? FirebaseFirestore.instance,
    ).watch(widget.user);
    _connect();
    branchSubscription = (widget.database ?? FirebaseFirestore.instance)
        .collection('branches')
        .snapshots()
        .listen((snapshot) {
          if (!mounted) return;
          setState(
            () => branchNames = {
              for (final doc in snapshot.docs)
                doc.id: branchDisplayName(doc.data(), doc.id),
            },
          );
        }, onError: (_) {});
  }

  @override
  void dispose() {
    branchSubscription?.cancel();
    super.dispose();
  }

  void _connect() {
    final service = WorkflowService(
      widget.database ?? FirebaseFirestore.instance,
    );
    stream = service.orders(widget.user);
    listStream = service.orders(widget.user);
  }

  void _retry() => setState(_connect);

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> _destinationOrders(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> docs,
    String selected,
  ) async {
    final legacy = docs
        .where((doc) => '${doc.data()['destination'] ?? ''}'.isEmpty)
        .toList();
    final matching = <String>{};
    for (var i = 0; i < legacy.length; i += 30) {
      final ids = legacy.skip(i).take(30).map((d) => d.id).toList();
      final items = await (widget.database ?? FirebaseFirestore.instance)
          .collection('order_items')
          .where('branch_order_id', whereIn: ids)
          .get();
      for (final item in items.docs) {
        if (item.data()['supplier'] == selected) {
          matching.add('${item.data()['branch_order_id']}');
        }
      }
    }
    return docs
        .where(
          (d) => d.data()['destination'] == selected || matching.contains(d.id),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.user.role == 'Driver') {
      return DriverOperationsScreen(
        user: widget.user,
        onLogout: widget.auth.logout,
        database: widget.database,
      );
    }
    return Scaffold(
      drawerEnableOpenDragGesture: !pasarEditing && !pasarBusy,
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 24, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Purchase Manager',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      widget.user.name,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const Divider(),
              Builder(
                builder: (drawerContext) {
                  void open(Widget page) {
                    Navigator.pop(drawerContext);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        settings: widget.user.role != 'PM'
                            ? null
                            : switch (page) {
                                NotificationCenterScreen() => rememberedPage(
                                  'notifications',
                                ),
                                PasarCatalogScreen() => rememberedPage(
                                  'pm_pasar_catalog',
                                ),
                                ItemImportScreen(:final target) =>
                                  rememberedPage('pm_import', {
                                    'target': target.name,
                                  }),
                                PmOrderListScreen() => rememberedPage(
                                  'pm_order_list',
                                ),
                                MonthlyReviewScreen() => rememberedPage(
                                  'pm_history_report',
                                ),
                                PurchaseSummaryScreen() => rememberedPage(
                                  'pm_purchase_totals',
                                ),
                                _ => null,
                              },
                        builder: (_) => page,
                      ),
                    );
                  }

                  return Column(
                    children: [
                      ListTile(
                        leading: const Icon(LucideIcons.bell),
                        title: const Text('Notifications'),
                        onTap: pasarEditing || pasarBusy
                            ? null
                            : () => open(
                                NotificationCenterScreen(
                                  user: widget.user,
                                  database:
                                      widget.database ??
                                      FirebaseFirestore.instance,
                                ),
                              ),
                      ),
                      if (['PM', 'Owner'].contains(widget.user.role)) ...[
                        ListTile(
                          leading: const Icon(LucideIcons.store),
                          title: const Text('Manage Pasar suppliers'),
                          onTap: pasarEditing || pasarBusy
                              ? null
                              : () => open(
                                  PasarCatalogScreen(
                                    database:
                                        widget.database ??
                                        FirebaseFirestore.instance,
                                  ),
                                ),
                        ),
                        ExpansionTile(
                          leading: const Icon(LucideIcons.fileUp),
                          title: const Text('Import'),
                          enabled: !pasarEditing && !pasarBusy,
                          childrenPadding: const EdgeInsets.only(left: 20),
                          children: [
                            ListTile(
                              leading: const Icon(LucideIcons.package),
                              title: const Text('Balaji items'),
                              onTap: () => open(
                                ItemImportScreen(
                                  target: ItemImportTarget.balaji,
                                  database: widget.database,
                                ),
                              ),
                            ),
                            ListTile(
                              leading: const Icon(LucideIcons.package),
                              title: const Text('Pasar items'),
                              onTap: () => open(
                                ItemImportScreen(
                                  target: ItemImportTarget.pasar,
                                  database: widget.database,
                                ),
                              ),
                            ),
                            ExpansionTile(
                              leading: const Icon(LucideIcons.store),
                              title: const Text('Admin Store items'),
                              childrenPadding: const EdgeInsets.only(left: 20),
                              children: [
                                ListTile(
                                  title: const Text('Thaqwa Store'),
                                  onTap: () => open(
                                    ItemImportScreen(
                                      target: ItemImportTarget.thaqwaStore,
                                      database: widget.database,
                                    ),
                                  ),
                                ),
                                ListTile(
                                  title: const Text('Inji Store'),
                                  onTap: () => open(
                                    ItemImportScreen(
                                      target: ItemImportTarget.injiStore,
                                      database: widget.database,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        ExpansionTile(
                          leading: const Icon(LucideIcons.receipt),
                          title: const Text('Orders'),
                          enabled: !pasarEditing && !pasarBusy,
                          childrenPadding: const EdgeInsets.only(left: 20),
                          children: [
                            ListTile(
                              leading: const Icon(LucideIcons.list),
                              title: const Text('Order list'),
                              onTap: () => open(
                                PmOrderListScreen(
                                  user: widget.user,
                                  database: widget.database,
                                ),
                              ),
                            ),
                            ListTile(
                              leading: const Icon(LucideIcons.calendarDays),
                              title: const Text('History report'),
                              onTap: () => open(
                                MonthlyReviewScreen(
                                  database: widget.database,
                                  userId: widget.user.uid,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      ListTile(
                        leading: const Icon(LucideIcons.fileText),
                        title: const Text('Purchase totals'),
                        onTap: pasarEditing || pasarBusy
                            ? null
                            : () => open(const PurchaseSummaryScreen()),
                      ),
                      const Divider(),
                      const ExpansionTile(
                        leading: Icon(LucideIcons.settings),
                        title: Text('Settings'),
                        children: [AppearanceSwitch()],
                      ),
                      ListTile(
                        leading: const Icon(LucideIcons.logOut),
                        title: const Text('Log out'),
                        onTap: pasarEditing || pasarBusy
                            ? null
                            : () {
                                Navigator.pop(drawerContext);
                                widget.auth.logout();
                              },
                      ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
      appBar: AppBar(
        title: const Text('Orders'),
        leading: Builder(
          builder: (context) => StreamBuilder<List<AppNotification>>(
            stream: notifications,
            builder: (context, snapshot) {
              final unread = snapshot.data?.where((n) => !n.isRead).length ?? 0;
              return IconButton(
                tooltip: unread == 0
                    ? 'Open menu'
                    : 'Open menu, $unread unread notifications',
                onPressed: pasarEditing || pasarBusy
                    ? null
                    : () => Scaffold.of(context).openDrawer(),
                icon: Badge(
                  isLabelVisible: unread > 0,
                  label: Text(unread > 99 ? '99+' : '$unread'),
                  child: const Icon(LucideIcons.menu),
                ),
              );
            },
          ),
        ),
      ),
      body: ResponsiveContent(
        child: Column(
          children: [
            if (widget.user.role == 'PM')
              StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: stream,
                builder: (context, snapshot) {
                  final pending =
                      snapshot.data?.docs
                          .where((doc) => doc.data()['status'] == 'pending')
                          .length ??
                      0;
                  if (pending == 0) return const SizedBox.shrink();
                  return _OrderAlert(
                    icon: LucideIcons.bellRing,
                    text: MediaQuery.sizeOf(context).width < 600
                        ? '$pending ${pending == 1 ? 'order' : 'orders'} to verify'
                        : pending == 1
                        ? '1 new branch order is waiting for verification.'
                        : '$pending new branch orders are waiting for verification.',
                    onTap: () {
                      if (pasarEditing || pasarBusy) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Confirm or cancel your Pasar edits first.',
                            ),
                          ),
                        );
                        return;
                      }
                      final dates =
                          (snapshot.data?.docs ?? [])
                              .where(
                                (d) =>
                                    d.data()['status'] == 'pending' &&
                                    (d.data()['destination'] == 'Pasar' ||
                                        d.data()['destination'] == null),
                              )
                              .map(
                                (d) => DateTime.tryParse(
                                  '${d.data()['date'] ?? ''}',
                                ),
                              )
                              .whereType<DateTime>()
                              .toList()
                            ..sort((a, b) => b.compareTo(a));
                      setState(() {
                        filter = 'pending';
                        selectedDate = destination == 'Pasar'
                            ? (dates.isEmpty
                                  ? DateUtils.dateOnly(DateTime.now())
                                  : dates.first)
                            : null;
                      });
                    },
                  );
                },
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: pasarEditing || pasarBusy ? null : _pickDate,
                      icon: const Icon(LucideIcons.calendarDays),
                      label: Text(
                        selectedDate == null
                            ? 'Choose date'
                            : DateUtils.isSameDay(selectedDate, DateTime.now())
                            ? 'Today · ${_dateKey(selectedDate!)}'
                            : _dateKey(selectedDate!),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('All dates'),
                    selected: selectedDate == null,
                    onSelected: pasarEditing || pasarBusy
                        ? null
                        : (_) => setState(
                            () => selectedDate = selectedDate == null
                                ? DateUtils.dateOnly(DateTime.now())
                                : null,
                          ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<String>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(value: 'Pasar', label: Text('Pasar')),
                    ButtonSegment(value: 'Balaji', label: Text('Balaji')),
                    ButtonSegment(
                      value: 'Admin Store',
                      label: Text('Admin Store'),
                    ),
                  ],
                  selected: {destination},
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 4),
                    ),
                    minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                    side: WidgetStatePropertyAll(
                      BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    backgroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context).colorScheme.surface,
                    ),
                    foregroundColor: WidgetStateProperty.resolveWith(
                      (states) => states.contains(WidgetState.selected)
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                  onSelectionChanged: (selection) {
                    if (pasarEditing || pasarBusy) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Confirm or cancel your Pasar edits first.',
                          ),
                        ),
                      );
                      return;
                    }
                    setState(() => destination = selection.first);
                  },
                ),
              ),
            ),
            if (destination != 'Pasar') ...[
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  decoration: const InputDecoration(
                    prefixIcon: Icon(LucideIcons.search),
                    hintText: 'Search branch or date',
                  ),
                  onChanged: (v) => setState(() => query = v.toLowerCase()),
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
                child: Row(
                  children: [
                    for (final s in [
                      'all',
                      'pending',
                      'verified',
                      'assigned',
                      'collected',
                      'completed',
                      'rejected',
                      'cancelled',
                      'adjusted',
                    ])
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(s.toUpperCase()),
                          selected: filter == s,
                          selectedColor: Theme.of(
                            context,
                          ).colorScheme.secondaryContainer,
                          labelStyle: TextStyle(
                            color: filter == s
                                ? Theme.of(
                                    context,
                                  ).colorScheme.onSecondaryContainer
                                : Theme.of(
                                    context,
                                  ).colorScheme.onSurfaceVariant,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                          side: BorderSide(
                            color: Theme.of(context).colorScheme.outlineVariant,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          onSelected: (_) => setState(() => filter = s),
                        ),
                      ),
                  ],
                ),
              ),
            ],
            Expanded(
              child: destination == 'Pasar'
                  ? PasarDayTable(
                      user: widget.user,
                      database: widget.database ?? FirebaseFirestore.instance,
                      date: selectedDate,
                      onEditingChanged: (value) =>
                          setState(() => pasarEditing = value),
                      onBusyChanged: (value) =>
                          setState(() => pasarBusy = value),
                    )
                  : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                      stream: listStream,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(LucideIcons.lock, size: 36),
                                  const SizedBox(height: 12),
                                  Text(
                                    orderLoadErrorMessage(
                                      widget.user,
                                      snapshot.error,
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  OutlinedButton.icon(
                                    onPressed: _retry,
                                    icon: const Icon(LucideIcons.refreshCw),
                                    label: const Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        }
                        final filtered =
                            snapshot.data!.docs.where((d) {
                              final x = d.data();
                              return (selectedDate == null ||
                                      x['date'] == _dateKey(selectedDate!)) &&
                                  (filter == 'all' ||
                                      (filter == 'adjusted'
                                          ? x['quantity_adjusted'] == true ||
                                                x['pm_edited'] == true
                                          : x['status'] == filter)) &&
                                  '${branchNames[x['branch_id']] ?? x['branch_id']} ${x['date']}'
                                      .toLowerCase()
                                      .contains(query);
                            }).toList()..sort((a, b) {
                              final branch = '${a.data()['branch_id'] ?? ''}'
                                  .compareTo('${b.data()['branch_id'] ?? ''}');
                              return branch != 0
                                  ? branch
                                  : '${b.data()['date'] ?? ''}'.compareTo(
                                      '${a.data()['date'] ?? ''}',
                                    );
                            });
                        return FutureBuilder<
                          List<QueryDocumentSnapshot<Map<String, dynamic>>>
                        >(
                          future: _destinationOrders(filtered, destination),
                          builder: (context, result) {
                            if (result.hasError) {
                              return Center(
                                child: Text(
                                  'Could not load orders: ${result.error}',
                                ),
                              );
                            }
                            if (result.connectionState ==
                                    ConnectionState.waiting ||
                                !result.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }
                            final docs = result.data!;
                            if (docs.isEmpty) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    selectedDate != null
                                        ? 'No orders match ${_dateKey(selectedDate!)} and the selected filters.'
                                        : emptyOrderMessage(
                                            widget.user,
                                            hasOrders:
                                                snapshot.data!.docs.isNotEmpty,
                                          ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              );
                            }
                            return ListView.builder(
                              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                              itemCount: docs.length,
                              itemBuilder: (context, i) {
                                final d = docs[i];
                                final data = d.data();
                                final showHeading =
                                    i == 0 ||
                                    docs[i - 1].data()['branch_id'] !=
                                        data['branch_id'];
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (showHeading)
                                      OrderSectionLabel(
                                        branchNameOnly(
                                          '${data['branch_id'] ?? ''}',
                                          branchNames[data['branch_id']],
                                        ),
                                      ),
                                    OrderListRow(
                                      key: Key('order-row-${d.id}'),
                                      title: branchNameOnly(
                                        '${data['branch_id'] ?? ''}',
                                        branchNames[data['branch_id']],
                                      ),
                                      subtitle: orderDetails([
                                        '${data['date'] ?? ''}',
                                        '${data['destination'] ?? ''}',
                                        orderTimeLabel(data['created_at']),
                                      ]),
                                      status: '${data['status']}',
                                      adjusted:
                                          data['quantity_adjusted'] == true ||
                                          data['pm_edited'] == true,
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          settings: rememberedPage('order', {
                                            'id': d.id,
                                            'supplier': destination,
                                          }),
                                          builder: (_) => OrderWorkspaceScreen(
                                            user: widget.user,
                                            orderId: d.id,
                                            database: widget.database,
                                            supplierFilter: destination,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                );
                              },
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

String emptyOrderMessage(AppUser user, {required bool hasOrders}) {
  if (hasOrders) return 'No orders match this search or status.';
  if (user.role == 'Driver') {
    return 'No deliveries assigned yet. Verified orders will appear here '
        'after the Purchase Manager assigns them to you.';
  }
  return 'No orders have been submitted yet.';
}

class _OrderAlert extends StatelessWidget {
  const _OrderAlert({
    required this.icon,
    required this.text,
    required this.onTap,
  });

  final IconData icon;
  final String text;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.secondaryContainer,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Icon(icon),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
            const Icon(LucideIcons.chevronRight),
          ],
        ),
      ),
    ),
  );
}

String orderLoadErrorMessage(AppUser user, Object? error) {
  if (error is FirebaseException && error.code == 'permission-denied') {
    if (user.role == 'Driver') {
      return 'Your Driver account cannot access deliveries yet. Ask the admin '
          'to confirm that the account is active and has the Driver role.';
    }
    return 'This account cannot access orders. Ask the admin to confirm that '
        'the account is active and has the ${user.role} role.';
  }
  if (error is FirebaseException && error.code == 'unavailable') {
    return 'Orders are temporarily unavailable. Check your connection and retry.';
  }
  return 'Orders could not be loaded. Retry, or contact the admin if this continues.';
}
