import 'package:lucide_icons/lucide_icons.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../data/pasar_suppliers.dart';
import '../../services/item_service.dart';

class PasarCatalogScreen extends StatelessWidget {
  const PasarCatalogScreen({super.key, required this.database});
  final FirebaseFirestore database;

  Future<void> _sync(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update Pasar catalogue?'),
        content: const Text(
          'Items outside the supplied list will be removed from future ordering. Existing orders remain unchanged.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Update'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      final removed = await ItemService(database).syncPasarCatalog();
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Removed from ordering (${removed.length})'),
          content: SizedBox(
            width: 420,
            child: removed.isEmpty
                ? const Text('No active items were removed.')
                : SingleChildScrollView(
                    child: SelectableText(
                      removed.map((e) => '${e.name} — ${e.unit}').join('\n'),
                    ),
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
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update catalogue: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Pasar suppliers'),
      actions: [
        IconButton(
          tooltip: 'Update from supplier list',
          onPressed: () => _sync(context),
          icon: const Icon(LucideIcons.refreshCw),
        ),
      ],
    ),
    body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: database
          .collection('items')
          .where('supplier', isEqualTo: 'Pasar')
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Could not load items: ${snapshot.error}'));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final docs =
            snapshot.data!.docs
                .where((doc) => doc.data()['active'] == true)
                .toList()
              ..sort(
                (a, b) =>
                    '${a.data()['name']}'.compareTo('${b.data()['name']}'),
              );
        if (docs.isEmpty) {
          return const Center(child: Text('No active Pasar items.'));
        }
        return ListView.builder(
          itemCount: docs.length,
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data();
            final current = data['pasar_supplier'] as String?;
            return ListTile(
              title: Text('${data['name']}'),
              subtitle: Text('${data['unit_type'] ?? ''}'),
              trailing: SizedBox(
                width: 170,
                child: DropdownButton<String>(
                  value: pasarSupplierNames.contains(current) ? current : null,
                  hint: const Text('Select supplier'),
                  isExpanded: true,
                  items: [
                    for (final name in pasarSupplierNames)
                      DropdownMenuItem(
                        value: name,
                        child: Text(name, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await doc.reference.update({
                        'pasar_supplier': value,
                        'updated_at': FieldValue.serverTimestamp(),
                      });
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Could not update supplier: $error'),
                          ),
                        );
                      }
                    }
                  },
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
