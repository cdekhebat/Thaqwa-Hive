import 'package:cloud_firestore/cloud_firestore.dart';

import '../core/measurement_units.dart';
import '../data/pasar_suppliers.dart';
import '../modules/item_import/item_import_spreadsheet.dart';

class CatalogImportService {
  CatalogImportService(this.db);
  final FirebaseFirestore db;

  String _key(Object? value) =>
      '${value ?? ''}'.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  Future<({int added, int existing})> importItems(
    ItemImportTarget target,
    List<ImportItem> items,
  ) async {
    if (items.isEmpty || items.length > 200) {
      throw StateError('Choose between 1 and 200 items.');
    }
    final names = <String>{}, codes = <String>{};
    for (final item in items) {
      if (item.name.trim().isEmpty ||
          item.category.trim().isEmpty ||
          !MeasurementUnits.values.contains(item.unit) ||
          !names.add(_key(item.name))) {
        throw StateError(
          'The file contains an invalid or duplicate item. No changes were made.',
        );
      }
      if (target == ItemImportTarget.balaji &&
          ((item.code ?? '').trim().isEmpty || !codes.add(_key(item.code)))) {
        throw StateError(
          'Every Balaji item needs a unique code. No changes were made.',
        );
      }
      if (target == ItemImportTarget.pasar &&
          !pasarSupplierNames.contains(item.pasarSupplier)) {
        throw StateError(
          'Every Pasar item needs a valid Pasar supplier. No changes were made.',
        );
      }
    }
    final snapshot = await db
        .collection('items')
        .get(const GetOptions(source: Source.server));
    final existing = snapshot.docs
        .where((doc) => doc.data()['supplier'] == target.supplier)
        .toList();
    final batch = db.batch();
    var added = 0, skipped = 0;
    for (final item in items) {
      final candidates = existing.where((doc) {
        final data = doc.data();
        final sameName = _key(data['name']) == _key(item.name);
        if (target == ItemImportTarget.balaji) {
          return sameName ||
              (item.code != null && _key(data['item_code']) == _key(item.code));
        }
        if (target.supplier == 'Admin Store') {
          final section = '${data['admin_store_section'] ?? ''}';
          return sameName && (section.isEmpty || section == target.label);
        }
        return sameName;
      }).toList();
      if (candidates.length > 1) {
        throw StateError(
          'Multiple existing matches for "${item.name}". No changes were made.',
        );
      }
      if (candidates.isNotEmpty) {
        final old = candidates.single.data();
        final same =
            _key(old['name']) == _key(item.name) &&
            _key(old['unit_type']) == _key(item.unit) &&
            _key(old['category']) == _key(item.category) &&
            (target != ItemImportTarget.balaji ||
                _key(old['item_code']) == _key(item.code)) &&
            (target != ItemImportTarget.pasar ||
                _key(old['pasar_supplier']) == _key(item.pasarSupplier)) &&
            (target.supplier != 'Admin Store' ||
                old['admin_store_section'] == target.label);
        if (!same || old['active'] == false) {
          throw StateError(
            'Existing item "${item.name}" differs from this file or is inactive. No changes were made.',
          );
        }
        skipped++;
        continue;
      }
      final ref = db.collection('items').doc();
      batch.set(ref, {
        'name': item.name.trim(),
        'category': item.category.trim(),
        'unit_type': item.unit,
        'supplier': target.supplier,
        'active': true,
        'catalog_custom': true,
        if (target == ItemImportTarget.balaji) 'item_code': item.code!.trim(),
        if (target == ItemImportTarget.pasar)
          'pasar_supplier': item.pasarSupplier,
        if (target.supplier == 'Admin Store')
          'admin_store_section': target.label,
        'updated_at': FieldValue.serverTimestamp(),
      });
      added++;
    }
    if (added > 0) await batch.commit();
    return (added: added, existing: skipped);
  }
}
