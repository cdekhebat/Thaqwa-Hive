import 'dart:typed_data';
import 'package:excel/excel.dart';
import 'package:share_plus/share_plus.dart';

class WorkbookExport {
  static Uint8List orderBytes(
    Map<String, dynamic> order,
    List<Map<String, dynamic>> rows,
  ) {
    final book = Excel.createExcel();
    for (final supplier in ['Pasar', 'Balaji', 'Admin Store']) {
      final sheet = book[supplier];
      sheet.appendRow([TextCellValue('ThaqwaHive - $supplier')]);
      sheet.appendRow([
        TextCellValue('${order['branch_id']}'),
        TextCellValue('${order['date']}'),
        TextCellValue('${order['status']}'),
      ]);
      sheet.appendRow(
        [
          'Item',
          'Category',
          'Unit',
          'Requested',
          'Approved',
          'Collected',
          'Delivered',
        ].map(TextCellValue.new).toList(),
      );
      for (final row in rows.where((r) => r['supplier'] == supplier)) {
        sheet.appendRow([
          TextCellValue('${row['item_name']}'),
          TextCellValue('${row['category'] ?? ''}'),
          TextCellValue('${row['unit_type']}'),
          for (final key in [
            'requested_qty',
            'approved_qty',
            'collected_qty',
            'delivered_qty',
          ])
            DoubleCellValue((row[key] as num? ?? 0).toDouble()),
        ]);
      }
      _style(sheet, 2);
    }
    book.delete('Sheet1');
    book.setDefaultSheet('Pasar');
    return Uint8List.fromList(book.encode()!);
  }

  static Uint8List dailyBytes(Map<String, dynamic> data) {
    final book = Excel.createExcel();
    final shifts = Map<String, dynamic>.from(data['shifts'] as Map? ?? {});
    for (final name in ['Morning', 'Afternoon', 'Night']) {
      final values = Map<String, dynamic>.from(shifts[name] as Map? ?? {});
      final sheet = book[name];
      sheet.appendRow([TextCellValue('ThaqwaHive - $name Shift')]);
      sheet.appendRow([
        TextCellValue('${data['branch_id']}'),
        TextCellValue('${data['date']}'),
      ]);
      sheet.appendRow([
        TextCellValue('Description'),
        TextCellValue('Amount (RM)'),
      ]);
      for (final entry in {
        'Purchase': 'purchase',
        'Cash in hand': 'cash_in_hand',
        'Sales inclusive tax': 'sales_inclusive_tax',
        'Sales exclusive tax': 'sales_exclusive_tax',
        'Service tax': 'service_tax',
        'Cigarette sales': 'cigarettes_sold',
        'Expenses': 'expense_total',
      }.entries) {
        sheet.appendRow([
          TextCellValue(entry.key),
          DoubleCellValue((values[entry.value] as num? ?? 0).toDouble()),
        ]);
      }
      sheet.appendRow([
        TextCellValue('Notes'),
        TextCellValue('${values['notes'] ?? ''}'),
      ]);
      final expenses = values['expenses'] as List? ?? [];
      if (expenses.isNotEmpty) {
        sheet.appendRow([
          TextCellValue('Expense description'),
          TextCellValue('Amount (RM)'),
        ]);
        for (final expense in expenses) {
          sheet.appendRow([
            TextCellValue('${expense['description']}'),
            DoubleCellValue((expense['amount'] as num? ?? 0).toDouble()),
          ]);
        }
      }
      _style(sheet, 2);
    }
    final totals = book['Total'];
    totals.appendRow([TextCellValue('ThaqwaHive - Daily Total')]);
    totals.appendRow([
      TextCellValue('${data['branch_id']}'),
      TextCellValue('${data['date']}'),
    ]);
    totals.appendRow([
      TextCellValue('Description'),
      TextCellValue('Amount (RM)'),
    ]);
    for (final entry in {
      'Purchase': 'purchase',
      'Cash in hand': 'cash_in_hand',
      'Sales inclusive tax': 'total_sales',
      'Sales exclusive tax': 'sales_exclusive_tax',
      'Service tax': 'service_tax',
      'Cigarette sales': 'cigarettes_sold',
      'Expenses': 'expense_total',
      'Denomination total': 'denomination_total',
    }.entries) {
      totals.appendRow([
        TextCellValue(entry.key),
        DoubleCellValue((data[entry.value] as num? ?? 0).toDouble()),
      ]);
    }
    totals.appendRow([
      TextCellValue('Notes'),
      TextCellValue('${data['notes'] ?? ''}'),
    ]);
    _style(totals, 2);
    final cash = book['Cash Count'];
    cash.appendRow([
      TextCellValue('Denomination (RM)'),
      TextCellValue('Count'),
      TextCellValue('Value (RM)'),
    ]);
    final counts = Map<String, dynamic>.from(
      data['denominations'] as Map? ?? {},
    );
    for (final e in counts.entries) {
      final value = double.tryParse(e.key.replaceFirst('rm_', '')) ?? 0;
      final row = cash.maxRows + 1;
      cash.appendRow([
        DoubleCellValue(value),
        DoubleCellValue((e.value as num).toDouble()),
        FormulaCellValue('A$row*B$row'),
      ]);
    }
    if (counts.isNotEmpty) {
      cash.appendRow([
        TextCellValue('Total'),
        null,
        FormulaCellValue('SUM(C2:C${counts.length + 1})'),
      ]);
    }
    _style(cash, 0);
    book.delete('Sheet1');
    book.setDefaultSheet('Total');
    return Uint8List.fromList(book.encode()!);
  }

  static void _style(Sheet sheet, int header) {
    sheet.setColumnWidth(0, 36);
    for (var col = 1; col < sheet.maxColumns; col++) {
      sheet.setColumnWidth(col, 20);
    }
    for (final cell in sheet.rows[header]) {
      if (cell != null) {
        cell.cellStyle = CellStyle(
          bold: true,
          backgroundColorHex: ExcelColor.fromHexString('#176B46'),
          fontColorHex: ExcelColor.white,
        );
      }
    }
  }

  static Future<void> shareOrder(
    Map<String, dynamic> order,
    List<Map<String, dynamic>> rows,
  ) =>
      _share(orderBytes(order, rows), 'ThaqwaHive_Order_${order['date']}.xlsx');
  static Future<void> shareDaily(Map<String, dynamic> data) =>
      _share(dailyBytes(data), 'ThaqwaHive_Daily_${data['date']}.xlsx');
  static Future<void> _share(Uint8List bytes, String name) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType:
                'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
          ),
        ],
        fileNameOverrides: [name],
      ),
    );
  }
}
