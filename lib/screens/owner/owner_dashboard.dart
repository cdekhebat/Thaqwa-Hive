import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';

import '../../core/page_session.dart';
import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/demo_service.dart';
import '../../services/item_service.dart';
import '../orders/monthly_review_screen.dart';
import 'admin_management_screen.dart';
import 'owner_orders_screen.dart';
import 'owner_reports_screen.dart';

class OwnerDashboard extends StatefulWidget {
  const OwnerDashboard({
    super.key,
    required this.user,
    required this.auth,
    required this.itemService,
    this.database,
  });
  final AppUser user;
  final AuthService auth;
  final ItemService itemService;
  final FirebaseFirestore? database;

  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  late final FirebaseFirestore db;
  late Future<_DashboardData> overview;
  late Future<_ActivityData> activity;
  String period = 'Weekly';
  _ActivityType activityType = _ActivityType.orders;
  bool dark = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    dark = readPageSession('thaqwa.owner.dark.${widget.user.uid}') == 'true';
    overview = _load();
    activity = _startActivity(period, activityType);
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<_DashboardData> _load() async {
    final branches = await db.collection('branches').get();
    final orders = db.collection('branch_orders');
    final pending = await orders
        .where('status', isEqualTo: 'pending')
        .count()
        .get();
    final deliveries = await orders
        .where('status', whereIn: ['assigned', 'collected'])
        .count()
        .get();
    final recent = await orders
        .orderBy('date', descending: true)
        .limit(6)
        .get();
    return _DashboardData(
      branches.docs,
      pending.count ?? 0,
      deliveries.count ?? 0,
      recent.docs,
    );
  }

  Future<_ActivityData> _startActivity(
    String selectedPeriod,
    _ActivityType type,
  ) {
    final result = _loadActivity(selectedPeriod, type);
    result.ignore();
    return result;
  }

  Future<_ActivityData> _loadActivity(
    String selectedPeriod,
    _ActivityType type,
  ) async {
    final now = DateTime.now();
    final first = selectedPeriod == 'Weekly'
        ? DateTime(
            now.year,
            now.month,
            now.day,
          ).subtract(Duration(days: now.weekday - 1))
        : selectedPeriod == 'Monthly'
        ? DateTime(now.year, now.month, 1)
        : DateTime(now.year, 1, 1);
    final last = selectedPeriod == 'Weekly'
        ? first.add(const Duration(days: 6))
        : selectedPeriod == 'Monthly'
        ? DateTime(now.year, now.month + 1, 0)
        : DateTime(now.year, 12, 31);
    final docs = await db
        .collection(
          type == _ActivityType.orders ? 'branch_orders' : 'daily_transactions',
        )
        .where('date', isGreaterThanOrEqualTo: _date(first))
        .where('date', isLessThanOrEqualTo: _date(last))
        .get();
    return _ActivityData(docs.docs, first, last, selectedPeriod, type);
  }

  Future<void> _run(Future<void> Function() task, String message) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not complete: $e')));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  void _open(Widget page, bool drawer) {
    if (drawer) Navigator.pop(context);
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  Widget _navigation(bool drawer) {
    const foreground = Color(0xFFFFF6ED);
    Widget entry(IconData icon, String label, VoidCallback action) => ListTile(
      leading: Icon(icon, color: foreground, size: 19),
      title: Text(
        label,
        style: const TextStyle(color: foreground, fontSize: 14),
      ),
      dense: true,
      onTap: action,
    );
    return Container(
      width: 240,
      color: dark ? const Color(0xFF2C2420) : const Color(0xFF633B2B),
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 8, 12, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'THAQWA',
                    style: TextStyle(
                      fontFamily: 'PlusJakartaSans',
                      fontWeight: FontWeight.w700,
                      fontSize: 22,
                      color: foreground,
                    ),
                  ),
                  Text(
                    'HIVE',
                    style: TextStyle(color: Color(0xFFD4B896), fontSize: 12),
                  ),
                ],
              ),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFA66A43),
                borderRadius: BorderRadius.circular(8),
              ),
              child: entry(LucideIcons.layoutDashboard, 'Dashboard', () {
                if (drawer) Navigator.pop(context);
              }),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 18, 12, 4),
              child: Text(
                'Reports',
                style: TextStyle(color: Color(0xFFD4B896), fontSize: 12),
              ),
            ),
            entry(
              LucideIcons.listOrdered,
              'Orders and deliveries',
              () => _open(const OwnerOrdersScreen(), drawer),
            ),
            entry(
              LucideIcons.fileBarChart,
              'Order history report',
              () => _open(
                MonthlyReviewScreen(userId: widget.user.uid, database: db),
                drawer,
              ),
            ),
            entry(
              LucideIcons.receipt,
              'Daily transactions',
              () => _open(OwnerReportsScreen(database: db), drawer),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Text(
                'Management',
                style: TextStyle(color: Color(0xFFD4B896), fontSize: 12),
              ),
            ),
            entry(
              LucideIcons.users,
              'Administration',
              () => _open(AdminManagementScreen(user: widget.user), drawer),
            ),
            const Divider(color: Color(0xFFAA8E7D), height: 28),
            const Padding(
              padding: EdgeInsets.fromLTRB(12, 0, 12, 4),
              child: Text(
                'Tools',
                style: TextStyle(color: Color(0xFFD4B896), fontSize: 12),
              ),
            ),
            entry(LucideIcons.fileUp, 'Import / repair catalog', () {
              if (drawer) Navigator.pop(context);
              _run(
                widget.itemService.seedMasterData,
                'Excel catalog imported and supplier mapping repaired.',
              );
            }),
            entry(LucideIcons.flaskConical, 'Prepare demo records', () {
              if (drawer) Navigator.pop(context);
              _run(
                () => DemoService(db).create(widget.user),
                'Demo records prepared under DEMO_BRANCH.',
              );
            }),
            entry(LucideIcons.logOut, 'Log out', widget.auth.logout),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bg = dark ? const Color(0xFF1E1916) : const Color(0xFFF7F4EF);
    final surface = dark ? const Color(0xFF2C2420) : Colors.white;
    final foreground = dark ? const Color(0xFFF7EAE0) : const Color(0xFF342A24);
    final border = dark ? const Color(0xFF4C3C33) : const Color(0xFFE7DFD5);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;
        return Scaffold(
          backgroundColor: bg,
          drawer: wide ? null : Drawer(child: _navigation(true)),
          appBar: wide
              ? null
              : AppBar(
                  backgroundColor: surface,
                  foregroundColor: foreground,
                  title: const Text('Dashboard'),
                  actions: [_themeButton(foreground)],
                ),
          body: Row(
            children: [
              if (wide) _navigation(false),
              Expanded(
                child: FutureBuilder<_DashboardData>(
                  future: overview,
                  builder: (context, snapshot) {
                    return ListView(
                      padding: EdgeInsets.all(wide ? 28 : 16),
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Dashboard',
                                    style: TextStyle(
                                      fontFamily: 'PlusJakartaSans',
                                      fontSize: 25,
                                      fontWeight: FontWeight.w600,
                                      color: foreground,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'Overview of your branches',
                                    style: TextStyle(
                                      color: dark
                                          ? const Color(0xFFD0B7A5)
                                          : const Color(0xFF786B61),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (wide) _themeButton(foreground),
                            IconButton(
                              tooltip: 'Refresh dashboard',
                              onPressed: () => setState(() {
                                overview = _load();
                                activity = _startActivity(period, activityType);
                              }),
                              icon: Icon(
                                LucideIcons.refreshCw,
                                size: 19,
                                color: foreground,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 20),
                        if (busy) const LinearProgressIndicator(),
                        if (snapshot.hasError)
                          _panel(
                            surface,
                            border,
                            Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                'Could not load dashboard data. Check your access and try again.',
                                style: TextStyle(color: foreground),
                              ),
                            ),
                          )
                        else if (!snapshot.hasData)
                          const Center(
                            child: Padding(
                              padding: EdgeInsets.all(32),
                              child: CircularProgressIndicator(),
                            ),
                          )
                        else
                          ..._content(
                            snapshot.data!,
                            surface,
                            foreground,
                            border,
                          ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _themeButton(Color color) => IconButton(
    tooltip: dark ? 'Light mode' : 'Dark mode',
    onPressed: () {
      setState(() => dark = !dark);
      writePageSession('thaqwa.owner.dark.${widget.user.uid}', '$dark');
    },
    icon: Icon(
      dark ? LucideIcons.sun : LucideIcons.moon,
      color: color,
      size: 20,
    ),
  );
  Widget _panel(Color surface, Color border, Widget child) => Container(
    decoration: BoxDecoration(
      color: surface,
      borderRadius: BorderRadius.circular(8),
      border: Border.all(color: border),
    ),
    child: child,
  );

  List<Widget> _content(
    _DashboardData data,
    Color surface,
    Color text,
    Color border,
  ) {
    Widget metric(String label, int value, IconData icon) => _panel(
      surface,
      border,
      Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: const Color(0xFFA66A43), size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(fontSize: 12, color: text),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              '$value',
              style: TextStyle(
                fontFamily: 'PlusJakartaSans',
                fontSize: 27,
                fontWeight: FontWeight.w600,
                color: text,
              ),
            ),
          ],
        ),
      ),
    );
    final names = {
      for (final doc in data.branches)
        doc.id: '${doc.data()['name'] ?? doc.id}',
    };
    return [
      LayoutBuilder(
        builder: (context, c) => Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final item in [
              metric('Branches', data.branches.length, LucideIcons.store),
              metric('Pending orders', data.pending, LucideIcons.clipboardList),
              metric('Active deliveries', data.deliveries, LucideIcons.truck),
            ])
              SizedBox(
                width: c.maxWidth < 500
                    ? (c.maxWidth - 12) / 2
                    : (c.maxWidth - 24) / 3,
                child: item,
              ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      _panel(
        surface,
        border,
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      activityType == _ActivityType.orders
                          ? 'Order activity'
                          : 'Daily transaction activity',
                      style: TextStyle(
                        fontFamily: 'PlusJakartaSans',
                        fontWeight: FontWeight.w600,
                        color: text,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  DropdownButton<String>(
                    value: period,
                    dropdownColor: surface,
                    underline: const SizedBox(),
                    style: TextStyle(color: text, fontSize: 13),
                    items: const [
                      DropdownMenuItem(value: 'Weekly', child: Text('Weekly')),
                      DropdownMenuItem(
                        value: 'Monthly',
                        child: Text('Monthly'),
                      ),
                      DropdownMenuItem(value: 'Yearly', child: Text('Yearly')),
                    ],
                    onChanged: (value) {
                      if (value != null) {
                        setState(() {
                          period = value;
                          activity = _startActivity(period, activityType);
                        });
                      }
                    },
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Daily transactions',
                      style: TextStyle(color: text, fontSize: 13),
                    ),
                  ),
                  Switch(
                    key: const Key('activity-type-switch'),
                    value: activityType == _ActivityType.transactions,
                    activeTrackColor: const Color(0xFFA66A43),
                    inactiveTrackColor: dark
                        ? const Color(0xFF69594E)
                        : const Color(0xFFD5CFCA),
                    thumbColor: const WidgetStatePropertyAll(Colors.white),
                    trackOutlineColor: const WidgetStatePropertyAll(
                      Colors.transparent,
                    ),
                    onChanged: (enabled) => setState(() {
                      activityType = enabled
                          ? _ActivityType.transactions
                          : _ActivityType.orders;
                      activity = _startActivity(period, activityType);
                    }),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              FutureBuilder<_ActivityData>(
                future: activity,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Could not load activity.',
                          style: TextStyle(color: text),
                        ),
                        TextButton(
                          onPressed: () => setState(
                            () =>
                                activity = _startActivity(period, activityType),
                          ),
                          child: const Text('Retry'),
                        ),
                      ],
                    );
                  }
                  if (!snapshot.hasData ||
                      snapshot.connectionState == ConnectionState.waiting) {
                    return const SizedBox(
                      height: 145,
                      child: Center(child: CircularProgressIndicator()),
                    );
                  }
                  final result = snapshot.data!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_date(result.first)} to ${_date(result.last)}${result.type == _ActivityType.transactions ? '  |  Night cash in hand (RM)' : '  |  Orders'}',
                        style: TextStyle(color: text, fontSize: 12),
                      ),
                      const SizedBox(height: 16),
                      _activity(result, text),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      _panel(
        surface,
        border,
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Recent orders',
                style: TextStyle(
                  fontFamily: 'PlusJakartaSans',
                  color: text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              if (data.recent.isEmpty)
                Text('No orders yet.', style: TextStyle(color: text))
              else
                for (final order in data.recent)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: Text(
                      names['${order.data()['branch_id']}'] ??
                          '${order.data()['branch_id'] ?? 'Unknown branch'}',
                      style: TextStyle(color: text),
                    ),
                    subtitle: Text(
                      '${order.data()['date'] ?? ''}',
                      style: TextStyle(color: text.withValues(alpha: .7)),
                    ),
                    trailing: Text(
                      '${order.data()['status'] ?? 'unknown'}'.toUpperCase(),
                      style: TextStyle(color: text, fontSize: 11),
                    ),
                    onTap: () => _open(const OwnerOrdersScreen(), false),
                  ),
            ],
          ),
        ),
      ),
    ];
  }

  Widget _activity(_ActivityData data, Color text) {
    final count = data.period == 'Weekly'
        ? 7
        : data.period == 'Monthly'
        ? 5
        : 12;
    final values = List<double>.filled(count, 0);
    final reported = List<int>.filled(count, 0);
    var missing = 0;
    for (final doc in data.docs) {
      if (data.type == _ActivityType.transactions &&
          doc.data()['demo'] == true) {
        continue;
      }
      final d = DateTime.tryParse('${doc.data()['date'] ?? ''}');
      if (d == null) continue;
      final i = data.period == 'Weekly'
          ? d.difference(data.first).inDays
          : data.period == 'Monthly'
          ? (d.day - 1) ~/ 7
          : d.month - 1;
      if (i >= 0 && i < count) {
        if (data.type == _ActivityType.orders) {
          values[i] += 1;
          continue;
        }
        final shifts = doc.data()['shifts'];
        final night = shifts is Map ? shifts['Night'] : null;
        final raw = night is Map ? night['cash_in_hand'] : null;
        final amount = raw is num
            ? raw.toDouble()
            : double.tryParse('${raw ?? ''}');
        if (amount == null || !amount.isFinite) {
          missing++;
        } else {
          values[i] += amount;
          reported[i]++;
        }
      }
    }
    final maxValue = values.fold<double>(
      1,
      (a, b) => a > b.abs() ? a : b.abs(),
    );
    String compact(double value) {
      if (data.type == _ActivityType.orders) return value.toInt().toString();
      if (value.abs() >= 1000000) {
        return '${(value / 1000000).toStringAsFixed(1)}m';
      }
      if (value.abs() >= 1000) return '${(value / 1000).toStringAsFixed(1)}k';
      return value.toStringAsFixed(value == value.roundToDouble() ? 0 : 2);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: 145,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (var i = 0; i < count; i++)
                Expanded(
                  child: Tooltip(
                    message: data.type == _ActivityType.orders
                        ? '${values[i].toInt()} orders'
                        : reported[i] == 0
                        ? 'No Night shift cash reported'
                        : 'RM ${values[i].toStringAsFixed(2)} Night cash in hand',
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        SizedBox(
                          height: 14,
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              data.type == _ActivityType.transactions &&
                                      reported[i] == 0
                                  ? '—'
                                  : compact(values[i]),
                              style: TextStyle(color: text, fontSize: 10),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          height: values[i] == 0
                              ? 3
                              : 90 * values[i].abs() / maxValue,
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: i.isEven
                                ? const Color(0xFFD4B896)
                                : const Color(0xFFA66A43),
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          data.period == 'Weekly'
                              ? ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i]
                              : data.period == 'Monthly'
                              ? 'W${i + 1}'
                              : '${i + 1}',
                          style: TextStyle(color: text, fontSize: 10),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
        if (missing > 0)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              '$missing ${missing == 1 ? 'report is' : 'reports are'} missing Night shift cash.',
              style: TextStyle(color: text, fontSize: 12),
            ),
          ),
      ],
    );
  }
}

class _DashboardData {
  _DashboardData(this.branches, this.pending, this.deliveries, this.recent);
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> branches;
  final int pending;
  final int deliveries;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> recent;
}

enum _ActivityType { orders, transactions }

class _ActivityData {
  _ActivityData(this.docs, this.first, this.last, this.period, this.type);
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;
  final DateTime first;
  final DateTime last;
  final String period;
  final _ActivityType type;
}
