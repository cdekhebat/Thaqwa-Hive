import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../models/app_user.dart';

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
          branches[d.id] = '${d.data()['name']}';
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
      'branches' => ['name', 'location'],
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
                        onChanged: (v) => supplier = v!,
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
                    subtitle: Text(
                      collection == 'users'
                          ? '${x['role']} / ${x['branch_id']} / ${x['email']}'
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
                        ? OutlinedButton.icon(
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
