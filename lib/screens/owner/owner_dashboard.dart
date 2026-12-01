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
  String period = 'Weekly';
  bool dark = false;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
    dark = readPageSession('thaqwa.owner.dark.${widget.user.uid}') == 'true';
    overview = _load();
  }

  String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<_DashboardData> _load() async {
    final now = DateTime.now();
    final first = period == 'Weekly'
        ? DateTime(
            now.year,
            now.month,
            now.day,
          ).subtract(Duration(days: now.weekday - 1))
        : period == 'Monthly'
        ? DateTime(now.year, now.month, 1)
        : DateTime(now.year, 1, 1);
    final last = period == 'Weekly'
        ? first.add(const Duration(days: 6))
        : period == 'Monthly'
        ? DateTime(now.year, now.month + 1, 0)
        : DateTime(now.year, 12, 31);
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
    final activity = await orders
        .where('date', isGreaterThanOrEqualTo: _date(first))
        .where('date', isLessThanOrEqualTo: _date(last))
        .get();
    return _DashboardData(
      branches.docs,
      pending.count ?? 0,
      deliveries.count ?? 0,
      recent.docs,
      activity.docs,
      first,
      last,
    );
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
                              onPressed: () =>
                                  setState(() => overview = _load()),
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
                      'Order activity',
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
                          overview = _load();
                        });
                      }
                    },
                  ),
                ],
              ),
              Text(
                '${_date(data.first)} to ${_date(data.last)}',
                style: TextStyle(color: text, fontSize: 12),
              ),
              const SizedBox(height: 16),
              _activity(data, text),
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

  Widget _activity(_DashboardData data, Color text) {
    final count = period == 'Weekly'
        ? 7
        : period == 'Monthly'
        ? 5
        : 12;
    final values = List<int>.filled(count, 0);
    for (final doc in data.activity) {
      final d = DateTime.tryParse('${doc.data()['date'] ?? ''}');
      if (d == null) continue;
      final i = period == 'Weekly'
          ? d.difference(data.first).inDays
          : period == 'Monthly'
          ? (d.day - 1) ~/ 7
          : d.month - 1;
      if (i >= 0 && i < count) values[i]++;
    }
    final maxValue = values.fold<int>(1, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 145,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < count; i++)
            Expanded(
              child: Tooltip(
                message: '${values[i]} orders',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Text(
                      '${values[i]}',
                      style: TextStyle(color: text, fontSize: 10),
                    ),
                    const SizedBox(height: 4),
                    Container(
                      height: values[i] == 0 ? 3 : 90 * values[i] / maxValue,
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
                      period == 'Weekly'
                          ? ['M', 'T', 'W', 'T', 'F', 'S', 'S'][i]
                          : period == 'Monthly'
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
    );
  }
}

class _DashboardData {
  _DashboardData(
    this.branches,
    this.pending,
    this.deliveries,
    this.recent,
    this.activity,
    this.first,
    this.last,
  );
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> branches;
  final int pending;
  final int deliveries;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> recent;
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> activity;
  final DateTime first;
  final DateTime last;
}
