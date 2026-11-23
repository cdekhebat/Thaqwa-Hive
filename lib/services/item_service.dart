import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/inventory_seed.dart';
import '../models/item.dart';

class ItemService {
  ItemService(this._db);

  final FirebaseFirestore _db;

  static String _catalogKey(Object? value) =>
      '${value ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static List<Item> starterItems() {
    final items = List<Item>.of(inventorySeedItems);
    items.sort((a, b) {
      final byCategory = a.category.compareTo(b.category);
      if (byCategory != 0) return byCategory;
      return a.name.compareTo(b.name);
    });
    return items;
  }

  Stream<List<Item>> activeItems() {
    return _db
        .collection('items')
        .where('active', isEqualTo: true)
        .snapshots()
        .map((snapshot) {
          final items = snapshot.docs
              .map((doc) => Item.fromMap(doc.id, doc.data()))
              .toList();
          items.sort((a, b) {
            final byCategory = a.category.compareTo(b.category);
            if (byCategory != 0) return byCategory;
            return a.name.compareTo(b.name);
          });
          return items;
        });
  }

  Future<void> addItem({
    required String name,
    required String category,
    required String unit,
    required String supplier,
  }) {
    return _db.collection('items').add({
      'name': name,
      'category': category,
      'unit_type': unit,
      'supplier': supplier,
      'active': true,
      'updated_at': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deactivate(String id) {
    return _db.collection('items').doc(id).set({
      'active': false,
      'updated_at': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> seedMasterData() async {
    final catalog = starterItems();
    final catalogIds = catalog.map((item) => item.id).toSet();
    final adminStoreByName = {
      for (final item in catalog.where(
        (item) => item.supplier == 'Admin Store',
      ))
        _catalogKey(item.name): item,
    };
    final existing = await _db
        .collection('items')
        .get(const GetOptions(source: Source.server));
    final existingById = {for (final doc in existing.docs) doc.id: doc.data()};
    final batch = _db.batch();
    for (final item in catalog) {
      final current = existingById[item.id];
      final ref = _db.collection('items').doc(item.id);
      if (current == null) {
        batch.set(ref, {
          'name': item.name,
          'category': item.category,
          'unit_type': item.unit,
          'supplier': item.supplier,
          'active': true,
        });
      } else if ((item.id.startsWith('item_balaji_') ||
              item.id.startsWith('item_pasar_')) &&
          current['supplier'] != item.supplier) {
        // These IDs predate the corrected workbook-to-supplier mapping.
        batch.update(ref, {
          'supplier': item.supplier,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }
    for (final doc in existing.docs) {
      if (catalogIds.contains(doc.id)) continue;
      final current = doc.data();
      if (current['supplier'] != 'Balaji') continue;
      final catalogItem = adminStoreByName[_catalogKey(current['name'])];
      if (catalogItem == null) continue;

      // Early imports used generated IDs and mislabeled BSRP as Balaji.
      batch.update(doc.reference, {
        'supplier': catalogItem.supplier,
        'updated_at': FieldValue.serverTimestamp(),
      });
    }
    final categories = await _db
        .collection('categories')
        .get(const GetOptions(source: Source.server));
    final categoryNames = categories.docs
        .map((d) => d.data()['name'])
        .whereType<String>()
        .toSet();
    for (final name
        in catalog.map((i) => i.category).toSet().difference(categoryNames)) {
      batch.set(_db.collection('categories').doc(), {
        'name': name,
        'active': true,
      });
    }
    for (final supplier in ['Pasar', 'Balaji', 'Admin Store']) {
      final ref = _db.collection('suppliers').doc(supplier);
      if (!(await ref.get(const GetOptions(source: Source.server))).exists) {
        batch.set(ref, {'name': supplier, 'location': '', 'active': true});
      }
    }
    await batch.commit();
  }
}
