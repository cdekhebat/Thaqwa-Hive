import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/workflow_service.dart';
import '../../widgets/order_components.dart';
import '../../widgets/notification_bell.dart';
import '../driver/driver_operations_screen.dart';
import 'order_workspace_screen.dart';
import 'monthly_review_screen.dart';
import 'purchase_summary_screen.dart';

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
  late Stream<QuerySnapshot<Map<String, dynamic>>> stream;

  @override
  void initState() {
    super.initState();
    _connect();
  }

  void _connect() {
    stream = WorkflowService(
      widget.database ?? FirebaseFirestore.instance,
    ).orders(widget.user);
  }

  void _retry() => setState(_connect);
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
      appBar: AppBar(
        title: Text(widget.user.role == 'Driver' ? 'My Deliveries' : 'Orders'),
        actions: [
          NotificationBell(user: widget.user, database: widget.database),
          if (['PM', 'Owner'].contains(widget.user.role))
            IconButton(
              tooltip: 'Monthly branch review',
              icon: const Icon(Icons.calendar_month_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      MonthlyReviewScreen(database: widget.database),
                ),
              ),
            ),
          if (widget.user.role != 'Driver')
            IconButton(
              tooltip: 'Purchase totals',
              icon: const Icon(Icons.summarize_outlined),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const PurchaseSummaryScreen(),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Log out',
            onPressed: widget.auth.logout,
            icon: const Icon(Icons.logout),
          ),
        ],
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
                    icon: Icons.notifications_active_outlined,
                    text: pending == 1
                        ? '1 new branch order is waiting for verification.'
                        : '$pending new branch orders are waiting for verification.',
                    onTap: () => setState(() => filter = 'pending'),
                  );
                },
              ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search),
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
                  ])
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: ChoiceChip(
                        label: Text(s.toUpperCase()),
                        selected: filter == s,
                        selectedColor: AppColors.paleGreen,
                        labelStyle: TextStyle(
                          color: filter == s
                              ? AppColors.green
                              : AppColors.muted,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                        ),
                        side: const BorderSide(color: AppColors.line),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        onSelected: (_) => setState(() => filter = s),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: stream,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.lock_outline, size: 36),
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
                              icon: const Icon(Icons.refresh),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (!snapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs =
                      snapshot.data!.docs.where((d) {
                        final x = d.data();
                        return (filter == 'all' || x['status'] == filter) &&
                            '${x['branch_id']} ${x['date']}'
                                .toLowerCase()
                                .contains(query);
                      }).toList()..sort(
                        (a, b) => '${b.data()['date']}'.compareTo(
                          '${a.data()['date']}',
                        ),
                      );
                  if (docs.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          emptyOrderMessage(
                            widget.user,
                            hasOrders: snapshot.data!.docs.isNotEmpty,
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
                      return OrderListRow(
                        title: '${data['branch_id']}',
                        subtitle: '${data['date']} | Order ${d.id}',
                        status: '${data['status']}',
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => OrderWorkspaceScreen(
                              user: widget.user,
                              orderId: d.id,
                              database: widget.database,
                            ),
                          ),
                        ),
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
            const Icon(Icons.chevron_right),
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
