import 'dart:typed_data';

import 'package:excel/excel.dart';

import '../../core/measurement_units.dart';
import '../../data/pasar_suppliers.dart';
import '../../widgets/export_menu.dart';
import '../pdf_export/pdf_export_service.dart';
import '../pdf_export/pdf_download.dart';

enum ItemImportTarget { balaji, pasar, thaqwaStore, injiStore }

extension ItemImportTargetDetails on ItemImportTarget {
  String get label => switch (this) {
    ItemImportTarget.balaji => 'Balaji',
    ItemImportTarget.pasar => 'Pasar',
    ItemImportTarget.thaqwaStore => 'Thaqwa Store',
    ItemImportTarget.injiStore => 'Inji Store',
  };
  String get supplier => switch (this) {
    ItemImportTarget.balaji => 'Balaji',
    ItemImportTarget.pasar => 'Pasar',
    _ => 'Admin Store',
  };
  List<String> get headers => [
    if (this == ItemImportTarget.balaji) 'Item code',
    'Item name',
    'Unit',
    'Category',
    if (this == ItemImportTarget.pasar) 'Pasar supplier',
  ];
}

class ImportItem {
  const ImportItem({
    required this.name,
    required this.unit,
    required this.category,
    this.code,
    this.pasarSupplier,
  });
  final String name, unit, category;
  final String? code, pasarSupplier;
}

class ItemImportSpreadsheet {
  static Uint8List templateBytes(ItemImportTarget target) {
    final book = Excel.createExcel();
    final sheet = book['Items'];
    sheet.appendRow(target.headers.map(TextCellValue.new).toList());
    for (var column = 0; column < target.headers.length; column++) {
      sheet.setColumnWidth(
        column,
        target.headers[column] == 'Item name' ? 42 : 22,
      );
      sheet
          .cell(CellIndex.indexByColumnRow(columnIndex: column, rowIndex: 0))
          .cellStyle = CellStyle(
        bold: true,
        backgroundColorHex: ExcelColor.fromHexString('#176B46'),
        fontColorHex: ExcelColor.white,
      );
    }
    if (target == ItemImportTarget.balaji) {
      for (var row = 1; row <= 200; row++) {
        book['Items']
            .cell(CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: row))
            .cellStyle = CellStyle(
          numberFormat: NumFormat.standard_49,
        );
      }
    }
    final instructions = book['Instructions'];
    instructions.setColumnWidth(0, 72);
    instructions.appendRow([
      TextCellValue('Category is optional; blank values become Uncategorized.'),
    ]);
    instructions.appendRow([TextCellValue('Valid units')]);
    for (final unit in MeasurementUnits.values) {
      instructions.appendRow([TextCellValue(unit)]);
    }
    if (target == ItemImportTarget.pasar) {
      instructions.appendRow([TextCellValue('Valid Pasar suppliers')]);
      for (final name in pasarSupplierNames) {
        instructions.appendRow([TextCellValue(name)]);
      }
    }
    if (target == ItemImportTarget.balaji) {
      instructions.appendRow([
        TextCellValue('Format item codes as text to preserve leading zeros.'),
      ]);
    }
    book.delete('Sheet1');
    book.setDefaultSheet('Items');
    return Uint8List.fromList(book.encode()!);
  }

  static Future<void> downloadTemplate(
    ItemImportTarget target, {
    ExportFormat format = ExportFormat.excel,
  }) async {
    if (format == ExportFormat.pdf) {
      return PdfExportService.shareWorkbook(
        templateBytes(target),
        title: '${target.label} Item Template (Reference)',
        fileName: '${target.label.replaceAll(' ', '_')}_Item_Template.pdf',
      );
    }
    await downloadDocument(
      templateBytes(target),
      '${target.label.replaceAll(' ', '_')}_Item_Template.xlsx',
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );
  }

  static List<ImportItem> parse(Uint8List bytes, ItemImportTarget target) {
    if (bytes.length > 5 * 1024 * 1024) {
      throw const FormatException('The file must be 5 MB or smaller.');
    }
    final book = Excel.decodeBytes(bytes);
    final table =
        book.tables['Items'] ??
        (book.tables.isEmpty ? null : book.tables.values.first);
    if (table == null || table.rows.isEmpty) {
      throw const FormatException('The workbook is empty.');
    }
    String text(Data? cell) => (cell?.value?.toString() ?? '').trim();
    final first = table.rows.first;
    final headers = <String, int>{};
    for (var i = 0; i < first.length; i++) {
      final name = text(first[i]).toLowerCase();
      if (name.isNotEmpty && headers.containsKey(name)) {
        throw FormatException('Duplicate column: $name.');
      }
      if (name.isNotEmpty) headers[name] = i;
    }
    final injiRegister =
        target == ItemImportTarget.injiStore &&
        headers.containsKey('name') &&
        headers.containsKey('scale');
    if (injiRegister) {
      headers.putIfAbsent('item name', () => headers['name']!);
      headers.putIfAbsent('unit', () => headers['scale']!);
    }
    for (final header in target.headers) {
      if (injiRegister && header == 'Category') continue;
      if (!headers.containsKey(header.toLowerCase())) {
        throw FormatException('Missing column: $header.');
      }
    }
    final result = <ImportItem>[];
    final names = <String>{}, codes = <String>{};
    for (var i = 1; i < table.rows.length; i++) {
      final row = table.rows[i];
      if (row.every((cell) => text(cell).isEmpty)) continue;
      String get(String name) {
        final index = headers[name.toLowerCase()]!;
        if (index >= row.length) return '';
        if (row[index]?.value is FormulaCellValue) {
          throw FormatException(
            'Row ${i + 1}: formulas are not supported; use values instead.',
          );
        }
        return text(row[index]);
      }

      final name = get('Item name');
      final rawUnit = get('Unit').toLowerCase();
      final unit = injiRegister
          ? const {
                  'gm': 'g',
                  'btl': 'bottle',
                  'qty': 'unit',
                  'bungkus': 'pack',
                }[rawUnit] ??
                rawUnit
          : rawUnit;
      final inputCategory = headers.containsKey('category')
          ? get('Category')
          : '';
      final category = inputCategory.isEmpty ? 'Uncategorized' : inputCategory;
      final code = target == ItemImportTarget.balaji ? get('Item code') : null;
      final inputSupplier = target == ItemImportTarget.pasar
          ? get('Pasar supplier')
          : null;
      if (name.isEmpty ||
          unit.isEmpty ||
          (code != null && code.isEmpty) ||
          (inputSupplier != null && inputSupplier.isEmpty)) {
        throw FormatException('Row ${i + 1}: fill in every required column.');
      }
      if (code != null) {
        final codeCell = row[headers['item code']!];
        if (codeCell?.value is! TextCellValue) {
          throw FormatException(
            'Row ${i + 1}: item code must be stored as text.',
          );
        }
        if (!codes.add(code.toLowerCase())) {
          throw FormatException('Row ${i + 1}: duplicate item code.');
        }
      }
      if (!MeasurementUnits.values.contains(unit)) {
        throw FormatException(
          'Row ${i + 1}: unit "$unit" is not supported. See the Instructions sheet.',
        );
      }
      if (!names.add(name.toLowerCase().replaceAll(RegExp(r'\s+'), ' '))) {
        throw FormatException('Row ${i + 1}: duplicate item name.');
      }
      String? pasarSupplier;
      if (inputSupplier != null) {
        for (final candidate in pasarSupplierNames) {
          if (candidate.toLowerCase() == inputSupplier.toLowerCase()) {
            pasarSupplier = candidate;
          }
        }
        if (pasarSupplier == null) {
          throw FormatException(
            'Row ${i + 1}: choose a valid Pasar supplier from the Instructions sheet.',
          );
        }
      }
      result.add(
        ImportItem(
          name: name,
          unit: unit,
          category: category,
          code: code,
          pasarSupplier: pasarSupplier,
        ),
      );
      if (result.length > 200) {
        throw const FormatException('Import at most 200 items per file.');
      }
    }
    if (result.isEmpty) {
      throw const FormatException('No items found below the header row.');
    }
    return result;
  }
}
