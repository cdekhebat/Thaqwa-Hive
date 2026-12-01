import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/app_user.dart';
import '../../data/pasar_suppliers.dart';
import '../../core/branch_label.dart';

class AdminManagementScreen extends StatefulWidget {
  const AdminManagementScreen({super.key, required this.user, this.database});
  final AppUser user;
  final FirebaseFirestore? database;
  @override
  State<AdminManagementScreen> createState() => _AdminManagementScreenState();
}

class _AdminManagementScreenState extends State<AdminManagementScreen> {
  late final FirebaseFirestore db;
  String collection = 'users', query = '';
  bool saving = false;

  @override
  void initState() {
    super.initState();
    db = widget.database ?? FirebaseFirestore.instance;
  }

  Future<void> _showStaffDetails(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) async {
    final data = doc.data() ?? {};
    final branchId = '${data['branch_id'] ?? ''}';
    String branch = branchId.isEmpty ? 'Not assigned' : branchId;
    if (branchId.isNotEmpty) {
      try {
        final branchDoc = await db.collection('branches').doc(branchId).get();
        if (branchDoc.exists) {
          branch = branchDisplayName(branchDoc.data()!, branchId);
        }
      } catch (_) {
        /* Keep the saved branch ID if the name cannot be loaded. */
      }
    }
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Staff details'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final entry in <String, String>{
                'Name': '${data['name'] ?? ''}',
                'Email': '${data['email'] ?? ''}',
                'Phone': '${data['phone'] ?? ''}',
                'Role': '${data['role'] ?? ''}',
                'Branch': branch,
                'Status': data['active'] == true
                    ? 'Active'
                    : 'Awaiting approval / inactive',
                if ('${data['driver_code'] ?? ''}'.isNotEmpty)
                  'Driver code': '${data['driver_code']}',
              }.entries)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        entry.key,
                        style: Theme.of(context).textTheme.labelMedium,
                      ),
                      Text(entry.value.isEmpty ? 'Not provided' : entry.value),
                    ],
                  ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _removeStaff(DocumentSnapshot<Map<String, dynamic>> doc) async {
    final data = doc.data() ?? {};
    if (doc.id == widget.user.uid || data['role'] == 'Owner') return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove staff access?'),
        content: Text(
          'Remove ${data['name'] ?? 'this staff member'} from the staff list and block their app access? Their Firebase sign-in account and existing orders will remain. The same email cannot be registered again until the sign-in account is deleted separately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Remove access'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => saving = true);
    try {
      await doc.reference.update({
        'active': false,
        'deleted': true,
        'updated_at': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Staff access removed.')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not remove staff access: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> _edit([DocumentSnapshot<Map<String, dynamic>>? doc]) async {
    final data = doc?.data() ?? <String, dynamic>{};
    final categoryOptions = <String>{'${data['category'] ?? 'Uncategorized'}'};
    final branches = <String, String>{
      if ('${data['branch_id'] ?? ''}'.isNotEmpty)
        '${data['branch_id']}': '${data['branch_id']}',
    };
    try {
      if (collection == 'items') {
        final result = await db
            .collection('categories')
            .where('active', isEqualTo: true)
            .get();
        categoryOptions.addAll(result.docs.map((d) => '${d.data()['name']}'));
      }
      if (collection == 'users') {
        final result = await db.collection('branches').get();
        for (final d in result.docs.where((d) => d.data()['active'] != false)) {
          branches[d.id] = branchDisplayName(d.data(), d.id);
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not load options: $e')));
      }
      return;
    }
    if (!mounted) return;
    final fields = switch (collection) {
      'items' => ['name', 'category', 'unit_type'],
      'users' => ['name', 'branch_id', 'driver_code'],
      'branches' => ['name', 'short_name', 'number', 'location'],
      'suppliers' => ['location'],
      'categories' => ['name'],
      _ => ['name', 'location'],
    };
    final controllers = {
      for (final f in fields)
        f: TextEditingController(text: '${data[f] ?? ''}'),
    };
    String role = '${data['role'] ?? 'SV'}',
        supplier = '${data['supplier'] ?? 'Pasar'}';
    String? pasarSupplier = data['pasar_supplier'] as String?;
    String adminStoreSection = data['admin_store_section'] == 'Inji Store'
        ? 'Inji Store'
        : 'Thaqwa Store';
    bool active = data['active'] as bool? ?? true;
    final form = GlobalKey<FormState>();
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(
            collection == 'users'
                ? data['active'] == true
                      ? 'Edit staff role'
                      : 'Approve staff account'
                : doc == null
                ? 'Add record'
                : 'Edit record',
          ),
          content: SizedBox(
            width: 400,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final f in fields)
                      if (f != 'category' && f != 'branch_id')
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: TextFormField(
                            controller: controllers[f],
                            decoration: InputDecoration(
                              labelText: switch (f) {
                                'unit_type' => 'Unit',
                                'branch_id' => 'Branch ID',
                                'driver_code' => 'Driver code',
                                'short_name' => 'Short name',
                                'number' => 'Branch number',
                                _ => f[0].toUpperCase() + f.substring(1),
                              },
                            ),
                            validator: (v) =>
                                ['name', 'category', 'unit_type'].contains(f) &&
                                    (v == null || v.trim().isEmpty)
                                ? 'Required'
                                : f == 'branch_id' &&
                                      role == 'SV' &&
                                      (v == null || v.trim().isEmpty)
                                ? 'Required for supervisor'
                                : null,
                          ),
                        ),
                    if (collection == 'items')
                      DropdownButtonFormField<String>(
                        initialValue: categoryOptions.first,
                        decoration: const InputDecoration(
                          labelText: 'Category',
                        ),
                        items: [
                          for (final c in categoryOptions)
                            DropdownMenuItem(value: c, child: Text(c)),
                        ],
                        onChanged: (v) => controllers['category']!.text = v!,
                      ),
                    if (collection == 'users' && role == 'SV')
                      DropdownButtonFormField<String>(
                        initialValue:
                            branches.containsKey(controllers['branch_id']!.text)
                            ? controllers['branch_id']!.text
                            : null,
                        decoration: const InputDecoration(labelText: 'Branch'),
                        isExpanded: true,
                        items: [
                          for (final e in branches.entries)
                            DropdownMenuItem(
                              value: e.key,
                              child: Text(
                                e.value,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => controllers['branch_id']!.text = v!,
                        validator: (v) => v == null ? 'Select a branch' : null,
                      ),
                    if (collection == 'items')
                      DropdownButtonFormField<String>(
                        initialValue: supplier,
                        decoration: const InputDecoration(
                          labelText: 'Supplier',
                        ),
                        items: [
                          for (final s in {
                            'Pasar',
                            'Balaji',
                            'Admin Store',
                            supplier,
                          })
                            DropdownMenuItem(value: s, child: Text(s)),
                        ],
                        onChanged: (v) => update(() => supplier = v!),
                      ),
                    if (collection == 'items' && supplier == 'Pasar')
                      DropdownButtonFormField<String>(
                        initialValue: pasarSupplierNames.contains(pasarSupplier)
                            ? pasarSupplier
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Pasar supplier',
                        ),
                        items: [
                          for (final name in pasarSupplierNames)
                            DropdownMenuItem(
                              value: name,
                              child: Text(
                                name,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => update(() => pasarSupplier = v),
                        validator: (v) =>
                            v == null ? 'Select a Pasar supplier' : null,
                      ),
                    if (collection == 'items' && supplier == 'Admin Store')
                      DropdownButtonFormField<String>(
                        initialValue: adminStoreSection,
                        decoration: const InputDecoration(
                          labelText: 'Admin Store list',
                        ),
                        items: [
                          for (final section in ['Thaqwa Store', 'Inji Store'])
                            DropdownMenuItem(
                              value: section,
                              child: Text(section),
                            ),
                        ],
                        onChanged: (value) =>
                            update(() => adminStoreSection = value!),
                      ),
                    if (collection == 'users')
                      DropdownButtonFormField<String>(
                        initialValue: role,
                        decoration: const InputDecoration(labelText: 'Role'),
                        items: [
                          for (final s in ['SV', 'PM', 'Driver', 'Owner'])
                            DropdownMenuItem(value: s, child: Text(s)),
                        ],
                        onChanged: (v) => update(() => role = v!),
                      ),
                    SwitchListTile(
                      title: Text(
                        collection == 'users' ? 'Account active' : 'Active',
                      ),
                      value: active,
                      onChanged: (v) => update(() => active = v),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (!form.currentState!.validate()) return;
                Navigator.pop(context, {
                  for (final e in controllers.entries)
                    e.key: e.value.text.trim(),
                  if (collection == 'items' &&
                      controllers['category']!.text.isEmpty)
                    'category': categoryOptions.first,
                  'active': active,
                  if (collection == 'users') 'role': role,
                  if (collection == 'items') 'supplier': supplier,
                  if (collection == 'items' && supplier == 'Pasar')
                    'pasar_supplier': pasarSupplier,
                  if (collection == 'items' && supplier == 'Admin Store')
                    'admin_store_section': adminStoreSection,
                });
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    for (final c in controllers.values) {
      c.dispose();
    }
    if (result == null || !mounted) return;
    setState(() => saving = true);
    try {
      if (collection == 'users' &&
          doc!.id == widget.user.uid &&
          (result['role'] != 'Owner' || result['active'] != true)) {
        throw StateError('You cannot disable your own admin access.');
      }
      if (collection == 'users' && result['role'] == 'SV') {
        final branch = await db
            .collection('branches')
            .doc(result['branch_id'] as String)
            .get();
        if (!branch.exists || branch.data()?['active'] == false) {
          throw StateError('Choose an existing active Branch ID.');
        }
      }
      final ref = doc?.reference ?? db.collection(collection).doc();
      await ref.set({
        ...result,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Administration')),
    floatingActionButton: collection == 'users' || collection == 'suppliers'
        ? null
        : FloatingActionButton(
            tooltip: 'Add record',
            onPressed: saving ? null : () => _edit(),
            child: const Icon(Icons.add),
          ),
    body: Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final s in [
                'items',
                'categories',
                'suppliers',
                'branches',
                'users',
              ])
                Padding(
                  padding: const EdgeInsets.all(4),
                  child: ChoiceChip(
                    label: Text(switch (s) {
                      'users' => 'Staff',
                      'items' => 'Items',
                      'categories' => 'Categories',
                      'suppliers' => 'Suppliers',
                      'branches' => 'Branches',
                      _ => s,
                    }),
                    selected: collection == s,
                    onSelected: saving
                        ? null
                        : (_) => setState(() => collection = s),
                  ),
                ),
            ],
          ),
        ),
        if (collection == 'users')
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Staff register first. Select Approve / Edit role to assign SV, PM, Driver, or Owner access.',
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search',
            ),
            onChanged: (v) => setState(() => query = v.toLowerCase()),
          ),
        ),
        if (saving) const LinearProgressIndicator(),
        Expanded(
          child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: db.collection(collection).snapshots(),
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return Center(
                  child: Text(
                    'Could not load records. Publish the latest Firestore rules and check owner access.\n${snapshot.error}',
                    textAlign: TextAlign.center,
                  ),
                );
              }
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final docs =
                  snapshot.data!.docs
                      .where(
                        (d) =>
                            (collection != 'users' ||
                                d.data()['deleted'] != true) &&
                            '${d.data()['name']} ${d.data()['email']} ${d.data()['supplier']} ${d.id}'
                                .toLowerCase()
                                .contains(query),
                      )
                      .toList()
                    ..sort((a, b) {
                      if (collection == 'users') {
                        final aActive = a.data()['active'] == true ? 1 : 0;
                        final bActive = b.data()['active'] == true ? 1 : 0;
                        if (aActive != bActive) {
                          return aActive.compareTo(bActive);
                        }
                      }
                      return '${a.data()['name']}'.compareTo(
                        '${b.data()['name']}',
                      );
                    });
              if (docs.isEmpty) {
                return Center(
                  child: Text(
                    collection == 'users'
                        ? 'No accounts found. Staff can sign up and await admin activation.'
                        : 'No records found.',
                  ),
                );
              }
              return ListView.builder(
                itemCount: docs.length,
                itemBuilder: (context, i) {
                  final d = docs[i];
                  final x = d.data();
                  return ListTile(
                    title: Text('${x['name'] ?? d.id}'),
                    onTap: collection == 'users'
                        ? () => _showStaffDetails(d)
                        : null,
                    subtitle: Text(
                      collection == 'users'
                          ? '${x['email'] ?? ''}'
                          : collection == 'items'
                          ? '${x['category']} / ${x['supplier']} / ${x['unit_type']}'
                          : d.id,
                    ),
                    leading: Icon(
                      x['active'] == false
                          ? Icons.pause_circle_outline
                          : Icons.check_circle_outline,
                    ),
                    trailing: collection == 'users'
                        ? Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 40),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                  ),
                                ),
                                onPressed: saving ? null : () => _edit(d),
                                icon: Icon(
                                  x['active'] == true
                                      ? Icons.manage_accounts_outlined
                                      : Icons.how_to_reg_outlined,
                                ),
                                label: Text(
                                  x['active'] == true ? 'Edit role' : 'Approve',
                                ),
                              ),
                              PopupMenuButton<String>(
                                tooltip: 'Staff options',
                                onSelected: (value) {
                                  if (value == 'details') _showStaffDetails(d);
                                  if (value == 'remove') _removeStaff(d);
                                },
                                itemBuilder: (context) => [
                                  const PopupMenuItem(
                                    value: 'details',
                                    child: Text('View details'),
                                  ),
                                  if (d.id != widget.user.uid &&
                                      x['role'] != 'Owner')
                                    const PopupMenuItem(
                                      value: 'remove',
                                      child: Text('Remove staff access'),
                                    ),
                                ],
                              ),
                            ],
                          )
                        : IconButton(
                            tooltip: 'Edit',
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: saving ? null : () => _edit(d),
                          ),
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}
