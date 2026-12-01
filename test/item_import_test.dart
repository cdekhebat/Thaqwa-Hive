import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/modules/item_import/item_import_spreadsheet.dart';
import 'package:thaqwa_hive/services/catalog_import_service.dart';
import 'package:thaqwa_hive/services/item_service.dart';

Uint8List workbook(ItemImportTarget target, List<List<CellValue?>> rows) {
  final book = Excel.decodeBytes(ItemImportSpreadsheet.templateBytes(target));
  for (final row in rows) {
    book['Items'].appendRow(row);
  }
  return Uint8List.fromList(book.encode()!);
}

void main() {
  test('branch catalogues show only their own Admin Store section', () async {
    final db = FakeFirebaseFirestore();
    for (final entry in {'b1': 'Thaqwa Store', 'b2': 'Inji Store'}.entries) {
      await db.collection('branches').doc(entry.key).set({
        'active': true,
        'admin_store_section': entry.value,
      });
    }
    for (final entry in {
      'general': 'Thaqwa Store',
      'inji': 'Inji Store',
    }.entries) {
      await db.collection('items').doc(entry.key).set({
        'active': true,
        'supplier': 'Admin Store',
        'admin_store_section': entry.value,
      });
    }
    await db.collection('items').doc('pasar').set({
      'active': true,
      'supplier': 'Pasar',
    });
    final service = ItemService(db);
    expect(
      (await service.activeItemsForBranch('b1').first).map((i) => i.id).toSet(),
      {'general', 'pasar'},
    );
    expect(
      (await service.activeItemsForBranch('b2').first).map((i) => i.id).toSet(),
      {'inji', 'pasar'},
    );
  });

  test('Inji stock register accepts name, scale and workbook unit aliases', () {
    final book = Excel.createExcel();
    final sheet = book['Admin Stock'];
    sheet.appendRow([TextCellValue('name'), TextCellValue('scale')]);
    for (final unit in ['KG', 'Gm', 'BTL', 'QTY', 'BUNGKUS', 'Guni', 'PKT']) {
      sheet.appendRow([TextCellValue('Item $unit'), TextCellValue(unit)]);
    }
    book.delete('Sheet1');
    final bytes = Uint8List.fromList(book.encode()!);
    final rows = ItemImportSpreadsheet.parse(bytes, ItemImportTarget.injiStore);
    expect(rows.map((row) => row.unit), [
      'kg',
      'g',
      'bottle',
      'unit',
      'pack',
      'guni',
      'pkt',
    ]);
    expect(rows.every((row) => row.category == 'Uncategorized'), isTrue);
    expect(
      () => ItemImportSpreadsheet.parse(bytes, ItemImportTarget.thaqwaStore),
      throwsFormatException,
    );
  });

  for (final target in ItemImportTarget.values) {
    test('${target.label} template has its required columns', () {
      final book = Excel.decodeBytes(
        ItemImportSpreadsheet.templateBytes(target),
      );
      expect(
        book['Items'].rows.first.map((cell) => cell?.value.toString()).toList(),
        target.headers,
      );
      expect(book.tables.containsKey('Instructions'), isTrue);
    });
  }

  test('Balaji codes keep leading zeros and numeric codes are rejected', () {
    final template = Excel.decodeBytes(
      ItemImportSpreadsheet.templateBytes(ItemImportTarget.balaji),
    );
    expect(
      template['Items']
          .cell(CellIndex.indexByString('A2'))
          .cellStyle
          ?.numberFormat,
      NumFormat.standard_49,
    );
    final good = workbook(ItemImportTarget.balaji, [
      [
        TextCellValue('00123'),
        TextCellValue('Tea'),
        TextCellValue('box'),
        TextCellValue('Drinks'),
      ],
    ]);
    expect(
      ItemImportSpreadsheet.parse(good, ItemImportTarget.balaji).single.code,
      '00123',
    );
    final bad = workbook(ItemImportTarget.balaji, [
      [
        IntCellValue(123),
        TextCellValue('Tea'),
        TextCellValue('box'),
        TextCellValue('Drinks'),
      ],
    ]);
    expect(
      () => ItemImportSpreadsheet.parse(bad, ItemImportTarget.balaji),
      throwsFormatException,
    );
  });

  test('Invalid and duplicate rows fail before import', () {
    final badSupplier = workbook(ItemImportTarget.pasar, [
      [
        TextCellValue('Sawi'),
        TextCellValue('kg'),
        TextCellValue('Vegetables'),
        TextCellValue('Unknown'),
      ],
    ]);
    expect(
      () => ItemImportSpreadsheet.parse(badSupplier, ItemImportTarget.pasar),
      throwsFormatException,
    );
    final duplicate = workbook(ItemImportTarget.injiStore, [
      [TextCellValue('Tea'), TextCellValue('box'), TextCellValue('Drinks')],
      [TextCellValue('TEA'), TextCellValue('box'), TextCellValue('Drinks')],
    ]);
    expect(
      () => ItemImportSpreadsheet.parse(duplicate, ItemImportTarget.injiStore),
      throwsFormatException,
    );
  });
  test('Blank category is accepted and formulas are rejected', () {
    final blank = workbook(ItemImportTarget.injiStore, [
      [TextCellValue('Tea'), TextCellValue('box'), null],
    ]);
    expect(
      ItemImportSpreadsheet.parse(
        blank,
        ItemImportTarget.injiStore,
      ).single.category,
      'Uncategorized',
    );
    final formula = workbook(ItemImportTarget.injiStore, [
      [FormulaCellValue('A1'), TextCellValue('box'), TextCellValue('Drinks')],
    ]);
    expect(
      () => ItemImportSpreadsheet.parse(formula, ItemImportTarget.injiStore),
      throwsFormatException,
    );
  });

  test(
    'Imports preserve shops, codes and admin store sections without duplicates',
    () async {
      final db = FakeFirebaseFirestore();
      final service = CatalogImportService(db);
      const tea = ImportItem(
        name: 'Tea',
        unit: 'box',
        category: 'Drinks',
        code: '00123',
      );
      final first = await service.importItems(ItemImportTarget.balaji, [tea]);
      expect(first.added, 1);
      final again = await service.importItems(ItemImportTarget.balaji, [tea]);
      expect(again.existing, 1);
      await service.importItems(ItemImportTarget.thaqwaStore, [
        const ImportItem(name: 'Rice', unit: 'bag', category: 'Dry Goods'),
      ]);
      await service.importItems(ItemImportTarget.injiStore, [
        const ImportItem(name: 'Rice', unit: 'bag', category: 'Dry Goods'),
      ]);
      final docs = (await db.collection('items').get()).docs;
      expect(docs, hasLength(3));
      expect(
        docs
            .singleWhere((d) => d.data()['supplier'] == 'Balaji')
            .data()['item_code'],
        '00123',
      );
      expect(
        docs
            .where((d) => d.data()['supplier'] == 'Admin Store')
            .map((d) => d.data()['admin_store_section'])
            .toSet(),
        {'Thaqwa Store', 'Inji Store'},
      );
    },
  );

  test('A conflict blocks all new writes', () async {
    final db = FakeFirebaseFirestore();
    await db.collection('items').doc('existing').set({
      'name': 'Tea',
      'supplier': 'Balaji',
      'item_code': '001',
      'unit_type': 'box',
      'category': 'Drinks',
      'active': true,
    });
    await expectLater(
      CatalogImportService(db).importItems(ItemImportTarget.balaji, [
        const ImportItem(
          name: 'New',
          unit: 'box',
          category: 'Drinks',
          code: '002',
        ),
        const ImportItem(
          name: 'Tea',
          unit: 'bag',
          category: 'Drinks',
          code: '001',
        ),
      ]),
      throwsStateError,
    );
    expect((await db.collection('items').get()).docs, hasLength(1));
  });

  test('Pasar repair retains intentionally imported items', () async {
    final db = FakeFirebaseFirestore();
    await CatalogImportService(db).importItems(ItemImportTarget.pasar, [
      const ImportItem(
        name: 'Special item',
        unit: 'kg',
        category: 'Vegetables',
        pasarSupplier: 'CTG',
      ),
    ]);
    await ItemService(db).syncPasarCatalog();
    final docs = await db
        .collection('items')
        .where('name', isEqualTo: 'Special item')
        .get();
    expect(docs.docs.single.data()['active'], isTrue);
  });
}
