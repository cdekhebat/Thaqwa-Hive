class ExcelExportService {
  String ordersCsv(List<Map<String, dynamic>> rows) {
    final buffer = StringBuffer();
    buffer.writeln(
      'Date,Branch,Item,Category,Requested Qty,Approved Qty,Unit,Supplier,Status',
    );
    for (final row in rows) {
      buffer.writeln(
        [
          row['date'] ?? '',
          row['branch_id'] ?? '',
          row['item_name'] ?? '',
          row['category'] ?? '',
          row['requested_qty'] ?? '',
          row['approved_qty'] ?? '',
          row['unit_type'] ?? '',
          row['supplier'] ?? '',
          row['status'] ?? '',
        ].map(_csvCell).join(','),
      );
    }
    return buffer.toString();
  }

  String _csvCell(Object? value) {
    final text = '$value'.replaceAll('"', '""');
    if (text.contains(',') || text.contains('\n') || text.contains('"')) {
      return '"$text"';
    }
    return text;
  }
}
