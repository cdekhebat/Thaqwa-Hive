import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../data/inventory_seed.dart';
import '../data/balaji_register.dart';
import '../data/pasar_suppliers.dart';
import '../models/item.dart';
import '../core/branch_label.dart';

class ItemService {
  ItemService(this._db);

  final FirebaseFirestore _db;

  Stream<String> branchLabel(String branchId) => _db
      .collection('branches')
      .doc(branchId)
      .snapshots()
      .map((doc) => branchDisplayName(doc.data() ?? {}, branchId));

  static String _catalogKey(Object? value) =>
      '${value ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static List<Item> starterItems() {
    final items = <Item>[
      ...inventorySeedItems.where((item) => item.supplier != 'Pasar'),
      ...buildPasarCatalog(inventorySeedItems),
    ];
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

  Stream<List<Item>> activeItemsForBranch(String branchId) async* {
    final branch = await _db.collection('branches').doc(branchId).get();
    if (!branch.exists || branch.data()?['active'] == false) {
      throw StateError(
        'Your branch is not active. Ask the owner to assign it.',
      );
    }
    final section = branch.data()?['admin_store_section'] == 'Inji Store'
        ? 'Inji Store'
        : 'Thaqwa Store';
    final items = _db.collection('items');
    final queries = [
      items.where('supplier', whereIn: ['Pasar', 'PASAR', 'Balaji']),
      items
          .where('supplier', isEqualTo: 'Admin Store')
          .where('admin_store_section', isEqualTo: section),
    ];
    yield* Stream<List<Item>>.multi((controller) {
      final results = List<List<Item>?>.filled(queries.length, null);
      final subscriptions = <StreamSubscription>[];
      for (var i = 0; i < queries.length; i++) {
        final index = i;
        subscriptions.add(
          queries[i].snapshots().listen((snapshot) {
            results[index] = snapshot.docs
                .where((doc) => doc.data()['active'] == true)
                .map((doc) => Item.fromMap(doc.id, doc.data()))
                .toList();
            if (results.any((value) => value == null)) return;
            final combined = results.expand((value) => value!).toList()
              ..sort((a, b) {
                final category = a.category.compareTo(b.category);
                return category != 0 ? category : a.name.compareTo(b.name);
              });
            controller.add(combined);
          }, onError: controller.addError),
        );
      }
      controller.onCancel = () async {
        for (final subscription in subscriptions) {
          await subscription.cancel();
        }
      };
    });
  }

  Future<void> addItem({
    required String name,
    required String category,
    required String unit,
    required String supplier,
    String? pasarSupplier,
  }) {
    if (supplier == 'Pasar' && !pasarSupplierNames.contains(pasarSupplier)) {
      throw ArgumentError('Choose a Pasar supplier.');
    }
    return _db.collection('items').add({
      'name': name,
      'category': category,
      'unit_type': unit,
      'supplier': supplier,
      if (supplier == 'Admin Store') 'admin_store_section': 'Thaqwa Store',
      if (supplier == 'Pasar') 'pasar_supplier': pasarSupplier,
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

  Future<({int created, int matched})> importBalajiRegister() async {
    final snapshot = await _db
        .collection('items')
        .get(const GetOptions(source: Source.server));
    final byId = {for (final doc in snapshot.docs) doc.id: doc};
    final existing = snapshot.docs
        .where((doc) => doc.data()['supplier'] == 'Balaji')
        .toList();
    final actions =
        <
          ({
            DocumentReference<Map<String, dynamic>> ref,
            BalajiRegisterItem item,
            bool create,
          })
        >[];
    var created = 0, matched = 0;
    for (final item in balajiRegister) {
      final codeMatches = existing
          .where(
            (doc) => '${doc.data()['item_code'] ?? ''}'.trim() == item.code,
          )
          .toList();
      final nameMatches = existing
          .where(
            (doc) => _catalogKey(doc.data()['name']) == _catalogKey(item.name),
          )
          .toList();
      if (codeMatches.length > 1 ||
          nameMatches.length > 1 ||
          (codeMatches.isNotEmpty &&
              nameMatches.isNotEmpty &&
              codeMatches.single.id != nameMatches.single.id)) {
        throw StateError(
          'Multiple Balaji matches for ${item.name} (${item.code}). No items were imported.',
        );
      }
      final match = codeMatches.isNotEmpty
          ? codeMatches.single
          : (nameMatches.isNotEmpty ? nameMatches.single : null);
      if (match != null) {
        final data = match.data();
        final oldCode = '${data['item_code'] ?? ''}'.trim();
        if ((oldCode.isNotEmpty && oldCode != item.code) ||
            _catalogKey(data['name']) != _catalogKey(item.name) ||
            _catalogKey(data['unit_type']) != _catalogKey(item.unit) ||
            _catalogKey(data['category']) != _catalogKey(item.category)) {
          throw StateError(
            'Existing Balaji item ${item.name} (${item.code}) differs from the register. No items were imported.',
          );
        }
        if (oldCode.isEmpty) {
          actions.add((ref: match.reference, item: item, create: false));
        }
        matched++;
        continue;
      }
      final id = 'balaji_register_${item.code}';
      if (byId.containsKey(id)) {
        throw StateError(
          'Catalogue ID $id is already in use. No items were imported.',
        );
      }
      actions.add((
        ref: _db.collection('items').doc(id),
        item: item,
        create: true,
      ));
      created++;
    }
    if (actions.isNotEmpty) {
      await _db.runTransaction((tx) async {
        for (final action in actions) {
          final current = await tx.get(action.ref);
          if (action.create && current.exists) {
            throw StateError(
              'An item changed during import. Retry after reviewing the catalogue.',
            );
          }
          if (!action.create) {
            final data = current.data();
            if (data == null ||
                data['supplier'] != 'Balaji' ||
                '${data['item_code'] ?? ''}'.trim().isNotEmpty ||
                _catalogKey(data['name']) != _catalogKey(action.item.name) ||
                _catalogKey(data['unit_type']) !=
                    _catalogKey(action.item.unit) ||
                _catalogKey(data['category']) !=
                    _catalogKey(action.item.category)) {
              throw StateError(
                'An item changed during import. Retry after reviewing the catalogue.',
              );
            }
          }
        }
        for (final action in actions) {
          if (action.create) {
            tx.set(action.ref, {
              'name': action.item.name,
              'category': action.item.category,
              'unit_type': action.item.unit,
              'supplier': 'Balaji',
              'item_code': action.item.code,
              'active': true,
              'updated_at': FieldValue.serverTimestamp(),
            });
          } else {
            tx.update(action.ref, {
              'item_code': action.item.code,
              'updated_at': FieldValue.serverTimestamp(),
            });
          }
        }
      });
    }
    return (created: created, matched: matched);
  }

  /// Updates only the Pasar catalogue; existing order snapshots are untouched.
  Future<List<({String name, String unit})>> syncPasarCatalog() async {
    final desired = buildPasarCatalog(inventorySeedItems);
    final allItems = await _db
        .collection('items')
        .get(const GetOptions(source: Source.server));
    final snapshot = allItems.docs
        .where((doc) => doc.data()['supplier'] == 'Pasar')
        .toList();
    final byId = {for (final doc in allItems.docs) doc.id: doc};
    final byName = <String, QueryDocumentSnapshot<Map<String, dynamic>>>{};
    for (final doc in snapshot) {
      byName.putIfAbsent(_catalogKey(doc.data()['name']), () => doc);
    }
    const oldNames = {
      'Orange - Kotak': 'Orange',
      '10*20--BLOCK - SOTONG - tomyam': 'BLOCK - SOTONG - tomyam',
      '10*20--KOTAK - SOTONG - tomyam': 'KOTAK - SOTONG - tomyam',
    };
    final batch = _db.batch();
    final used = <String>{};
    final removed = <({String name, String unit})>[];
    for (final item in desired) {
      final idMatch = byId[item.id];
      if (idMatch != null && idMatch.data()['supplier'] != 'Pasar') {
        throw StateError(
          'Catalogue ID ${item.id} belongs to another supplier. No changes were applied.',
        );
      }
      final match =
          idMatch ??
          byName[_catalogKey(item.name)] ??
          byName[_catalogKey(oldNames[item.name])];
      final ref = match?.reference ?? _db.collection('items').doc(item.id);
      used.add(ref.id);
      final data = match?.data();
      batch.set(ref, {
        'name': item.name,
        'category': data?['category'] ?? item.category,
        'unit_type': item.unit,
        'supplier': 'Pasar',
        'pasar_supplier': pasarSupplierNames.contains(data?['pasar_supplier'])
            ? data!['pasar_supplier']
            : item.pasarSupplier,
        'active': true,
        'updated_at': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }
    for (final doc in snapshot) {
      final data = doc.data();
      if (!used.contains(doc.id) &&
          data['active'] == true &&
          data['catalog_custom'] != true) {
        removed.add((
          name: '${data['name'] ?? doc.id}',
          unit: '${data['unit_type'] ?? ''}',
        ));
        batch.update(doc.reference, {
          'active': false,
          'pasar_catalog_removed': true,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }
    await batch.commit();
    removed.sort((a, b) => a.name.compareTo(b.name));
    return removed;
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
          if (item.supplier == 'Admin Store')
            'admin_store_section': 'Thaqwa Store',
          if (item.pasarSupplier != null) 'pasar_supplier': item.pasarSupplier,
          'active': true,
        });
      } else if (current['item_code'] == null &&
          (item.id.startsWith('item_balaji_') ||
              item.id.startsWith('item_pasar_')) &&
          current['supplier'] != item.supplier) {
        // These IDs predate the corrected workbook-to-supplier mapping.
        batch.update(ref, {
          'supplier': item.supplier,
          if (item.supplier == 'Admin Store')
            'admin_store_section': 'Thaqwa Store',
          if (item.pasarSupplier != null) 'pasar_supplier': item.pasarSupplier,
          'updated_at': FieldValue.serverTimestamp(),
        });
      } else if (item.supplier == 'Pasar' &&
          current['pasar_supplier'] == null) {
        batch.update(ref, {
          'pasar_supplier': item.pasarSupplier,
          'name': item.name,
          'unit_type': item.unit,
          'updated_at': FieldValue.serverTimestamp(),
        });
      }
    }
    for (final doc in existing.docs) {
      if (catalogIds.contains(doc.id)) continue;
      final current = doc.data();
      if (current['supplier'] != 'Balaji') continue;
      if (current['item_code'] != null) continue;
      final catalogItem = adminStoreByName[_catalogKey(current['name'])];
      if (catalogItem == null) continue;

      // Early imports used generated IDs and mislabeled BSRP as Balaji.
      batch.update(doc.reference, {
        'supplier': catalogItem.supplier,
        'admin_store_section': 'Thaqwa Store',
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
