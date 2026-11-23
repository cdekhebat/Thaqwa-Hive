import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/responsive.dart';
import '../../models/app_user.dart';
import '../../services/auth_service.dart';
import '../../services/item_service.dart';
import '../../services/demo_service.dart';
import 'admin_management_screen.dart';
import 'owner_reports_screen.dart';
import '../orders/operations_dashboard.dart';

class OwnerDashboard extends StatefulWidget {
  const OwnerDashboard({
    super.key,
    required this.user,
    required this.auth,
    required this.itemService,
  });
  final AppUser user;
  final AuthService auth;
  final ItemService itemService;
  @override
  State<OwnerDashboard> createState() => _OwnerDashboardState();
}

class _OwnerDashboardState extends State<OwnerDashboard> {
  bool busy = false;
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

  void _open(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('ThaqwaHive'),
      actions: [
        IconButton(
          tooltip: 'Log out',
          onPressed: widget.auth.logout,
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: ResponsiveContent(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            widget.user.name,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: const Text('Administration'),
            subtitle: const Text('Inventory, branches and staff'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(AdminManagementScreen(user: widget.user)),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.inventory_2_outlined),
            title: const Text('Orders and deliveries'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(
              OperationsDashboard(user: widget.user, auth: widget.auth),
            ),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.assessment_outlined),
            title: const Text('Reports'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _open(const OwnerReportsScreen()),
          ),
          const Divider(),
          const SizedBox(height: 24),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _run(
                    widget.itemService.seedMasterData,
                    'Excel catalog imported and supplier mapping repaired.',
                  ),
            icon: const Icon(Icons.upload_file),
            label: const Text('Import / repair Excel catalog'),
          ),
          OutlinedButton.icon(
            onPressed: busy
                ? null
                : () => _run(
                    () => DemoService(
                      FirebaseFirestore.instance,
                    ).create(widget.user),
                    'Demo records prepared under DEMO_BRANCH.',
                  ),
            icon: const Icon(Icons.science_outlined),
            label: const Text('Prepare demo records'),
          ),
          if (busy) const LinearProgressIndicator(),
        ],
      ),
    ),
  );
}
