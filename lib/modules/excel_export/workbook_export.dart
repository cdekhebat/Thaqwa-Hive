import 'dart:typed_data';
import 'package:excel/excel.dart';
import '../../core/branch_label.dart';
import '../../core/order_quantities.dart';
import '../../widgets/export_menu.dart';
import '../pdf_export/pdf_export_service.dart';
import '../pdf_export/pdf_download.dart';

class WorkbookExport {
  static Uint8List reportBytes({
    required List<Map<String, String>> totals,
    required List<Map<String, String>> details,
    required String period,
    required String supplier,
    required String view,
    String? branchName,
  }) {
    final book = Excel.createExcel();
    final summary = book['Totals'];
    summary.appendRow([TextCellValue('ThaqwaHive - Order History Report')]);
    summary.appendRow([
      TextCellValue(period),
      TextCellValue('Supplier: $supplier'),
      TextCellValue('View: $view'),
      if (branchName != null) TextCellValue('Branch: $branchName'),
    ]);
    final columns = <String, String>{
      if (branchName == null) 'branch': 'Branch',
      if (view == 'Date') 'date': 'Date',
      'item': 'Item',
      'delivered': 'Delivered',
      'adjustment': 'Adjustment',
      'final': 'Final',
      'notes': 'Notes',
    };
    summary.appendRow(columns.values.map(TextCellValue.new).toList());
    for (final row in totals) {
      summary.appendRow([
        for (final key in columns.keys) TextCellValue(row[key] ?? ''),
      ]);
    }
    _style(summary, 2);
    final detail = book['Order Details'];
    detail.appendRow(
      [
        'Date',
        'Branch',
        'Supplier',
        'Item',
        'Delivered',
        'Final',
        'Notes',
      ].map(TextCellValue.new).toList(),
    );
    for (final row in details) {
      detail.appendRow([
        for (final key in [
          'date',
          'branch',
          'supplier',
          'item',
          'delivered',
          'final',
          'notes',
        ])
          TextCellValue(row[key] ?? ''),
      ]);
    }
    _style(detail, 0);
    book.delete('Sheet1');
    book.setDefaultSheet('Totals');
    return Uint8List.fromList(book.encode()!);
  }

  static Future<void> shareReport({
    required List<Map<String, String>> totals,
    required List<Map<String, String>> details,
    required String period,
    required String supplier,
    required String view,
    String? branchName,
    ExportFormat format = ExportFormat.excel,
  }) => _shareFormat(
    reportBytes(
      totals: totals,
      details: details,
      period: period,
      supplier: supplier,
      view: view,
      branchName: branchName,
    ),
    'ThaqwaHive_Order_Report.xlsx',
    'Order History Report',
    format,
  );
  static Uint8List orderBytes(
    Map<String, dynamic> order,
    List<Map<String, dynamic>> rows,
  ) {
    final book = Excel.createExcel();
    const suppliers = ['Pasar', 'Balaji', 'Admin Store'];
    String sheetFor(Map<String, dynamic> row) {
      final name = '${row['supplier'] ?? ''}'.trim().toLowerCase();
      return suppliers.firstWhere(
        (supplier) => supplier.toLowerCase() == name,
        orElse: () => 'Other',
      );
    }

    final hasOther = rows.any((row) => sheetFor(row) == 'Other');
    final allSheets = [...suppliers, if (hasOther) 'Other'];
    // Keep the complete order first even in viewers that ignore activeTab.
    final sheetOrder = ['All Items', ...allSheets];
    final status = '${order['status'] ?? ''}'.toLowerCase();
    final hasReceived = status == 'collected' || status == 'completed';
    for (final supplier in sheetOrder) {
      final sheet = book[supplier];
      sheet.appendRow([TextCellValue('ThaqwaHive - $supplier')]);
      sheet.appendRow([
        TextCellValue(
          branchNameOnly(
            '${order['branch_id'] ?? ''}',
            order['branch_name'] as String?,
          ),
        ),
        TextCellValue('${order['date'] ?? ''}'),
        TextCellValue('${order['status'] ?? ''}'),
        if (order['quantity_adjusted'] == true || order['pm_edited'] == true)
          TextCellValue('Adjusted'),
        if ('${order['pm_change_reason'] ?? ''}'.trim().isNotEmpty)
          TextCellValue('PM reason: ${order['pm_change_reason']}'),
        if ('${order['sv_adjustment_reason'] ?? ''}'.trim().isNotEmpty)
          TextCellValue('SV reason: ${order['sv_adjustment_reason']}'),
      ]);
      sheet.appendRow(
        [
          'Item',
          if (supplier == 'All Items') 'Shop',
          'Category',
          'Current unit',
          'Requested',
          'Approved',
          'Collected',
          'Collected unit',
          'Delivered',
          'Delivered unit',
          'Final received',
          'Final unit',
          'Item reason',
        ].map(TextCellValue.new).toList(),
      );
      for (final row in rows.where(
        (r) => supplier == 'All Items' || sheetFor(r) == supplier,
      )) {
        sheet.appendRow([
          TextCellValue('${row['item_name'] ?? 'Item'}'),
          if (supplier == 'All Items') TextCellValue(sheetFor(row)),
          TextCellValue('${row['category'] ?? ''}'),
          TextCellValue('${row['unit_type'] ?? ''}'),
          for (final key in ['requested_qty', 'approved_qty', 'collected_qty'])
            DoubleCellValue((row[key] as num? ?? 0).toDouble()),
          TextCellValue('${row['collected_unit'] ?? row['unit_type'] ?? ''}'),
          DoubleCellValue((row['delivered_qty'] as num? ?? 0).toDouble()),
          TextCellValue('${row['delivered_unit'] ?? row['unit_type'] ?? ''}'),
          if (hasReceived)
            DoubleCellValue(receivedQuantityForStatus(row, status))
          else
            null,
          TextCellValue(hasReceived ? receivedUnitForStatus(row, status) : ''),
          TextCellValue('${row['rejection_reason'] ?? ''}'),
        ]);
      }
      _style(sheet, 2);
    }
    book.delete('Sheet1');
    book.setDefaultSheet('All Items');
    return Uint8List.fromList(book.encode()!);
  }

  static Uint8List dailyBytes(Map<String, dynamic> data) {
    final book = Excel.createExcel();
    final totals = book['Total'];
    final shifts = Map<String, dynamic>.from(data['shifts'] as Map? ?? {});
    for (final name in ['Morning', 'Afternoon', 'Night']) {
      final values = Map<String, dynamic>.from(shifts[name] as Map? ?? {});
      final sheet = book[name];
      sheet.appendRow([TextCellValue('ThaqwaHive - $name Shift')]);
      sheet.appendRow([
        TextCellValue(branchNameOnly('${data['branch_id'] ?? ''}')),
        TextCellValue('${data['date']}'),
      ]);
      sheet.appendRow([
        TextCellValue('Description'),
        TextCellValue('Amount / count'),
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
    totals.appendRow([TextCellValue('ThaqwaHive - Daily Total')]);
    totals.appendRow([
      TextCellValue(branchNameOnly('${data['branch_id'] ?? ''}')),
      TextCellValue('${data['date']}'),
    ]);
    totals.appendRow([
      TextCellValue('Description'),
      TextCellValue('Amount / count'),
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
      final count = (e.value as num? ?? 0).toDouble();
      cash.appendRow([
        DoubleCellValue(value),
        DoubleCellValue(count),
        DoubleCellValue(value * count),
      ]);
    }
    if (counts.isNotEmpty) {
      cash.appendRow([
        TextCellValue('Total'),
        null,
        DoubleCellValue(
          counts.entries.fold<double>(
            0,
            (total, e) =>
                total +
                (double.tryParse(e.key.replaceFirst('rm_', '')) ?? 0) *
                    (e.value as num? ?? 0).toDouble(),
          ),
        ),
      ]);
    }
    _style(cash, 0);
    book.delete('Sheet1');
    book.setDefaultSheet('Total');
    return Uint8List.fromList(book.encode()!);
  }

  static Uint8List purchaseTotalsBytes(
    String date,
    List<Map<String, dynamic>> rows,
  ) {
    final book = Excel.createExcel();
    final sheet = book['Purchase Totals'];
    sheet.appendRow([TextCellValue('ThaqwaHive - Purchase Totals')]);
    sheet.appendRow([
      TextCellValue('Date: $date'),
      TextCellValue('All branches'),
    ]);
    sheet.appendRow(
      [
        'Shop',
        'Item',
        'Category',
        'Unit',
        'Requested',
        'Approved',
      ].map(TextCellValue.new).toList(),
    );
    for (final row in rows) {
      sheet.appendRow([
        TextCellValue('${row['supplier'] ?? ''}'),
        TextCellValue('${row['item_name'] ?? 'Item'}'),
        TextCellValue('${row['category'] ?? ''}'),
        TextCellValue('${row['unit_type'] ?? ''}'),
        DoubleCellValue((row['requested_qty'] as num? ?? 0).toDouble()),
        DoubleCellValue((row['approved_qty'] as num? ?? 0).toDouble()),
      ]);
    }
    _style(sheet, 2);
    book.delete('Sheet1');
    book.setDefaultSheet('Purchase Totals');
    return Uint8List.fromList(book.encode()!);
  }

  static void _style(Sheet sheet, int header) {
    for (var col = 0; col < sheet.maxColumns; col++) {
      var width = 14;
      for (var row = header == 2 ? 1 : header; row < sheet.rows.length; row++) {
        final cells = sheet.rows[row];
        if (col < cells.length && cells[col]?.value != null) {
          final length = cells[col]!.value.toString().length + 2;
          if (length > width) width = length;
        }
      }
      sheet.setColumnWidth(col, width.clamp(14, 42).toDouble());
    }
    for (var row = header + 1; row < sheet.rows.length; row++) {
      for (final cell in sheet.rows[row]) {
        if (cell?.value is TextCellValue) {
          cell!.cellStyle = CellStyle(textWrapping: TextWrapping.WrapText);
        }
      }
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
    List<Map<String, dynamic>> rows, {
    ExportFormat format = ExportFormat.excel,
  }) => _shareFormat(
    orderBytes(order, rows),
    'ThaqwaHive_Order_${order['date']}.xlsx',
    'Branch Order',
    format,
  );
  static Future<void> shareDaily(
    Map<String, dynamic> data, {
    ExportFormat format = ExportFormat.excel,
  }) => _shareFormat(
    dailyBytes(data),
    'ThaqwaHive_Daily_${data['date']}.xlsx',
    'Daily Transaction',
    format,
  );
  static Future<void> sharePurchaseTotals(
    String date,
    List<Map<String, dynamic>> rows, {
    ExportFormat format = ExportFormat.excel,
  }) => _shareFormat(
    purchaseTotalsBytes(date, rows),
    'ThaqwaHive_Purchase_Totals_$date.xlsx',
    'Purchase Totals',
    format,
  );
  static Future<void> _shareFormat(
    Uint8List bytes,
    String name,
    String title,
    ExportFormat format,
  ) => format == ExportFormat.excel
      ? _share(bytes, name)
      : PdfExportService.shareWorkbook(
          bytes,
          title: title,
          fileName: name.replaceFirst(RegExp(r'\.xlsx$'), '.pdf'),
        );
  static Future<void> _share(Uint8List bytes, String name) => downloadDocument(
    bytes,
    name,
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
}
