import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'pdf_download.dart';

class PdfExportService {
  static Future<Uint8List> fromWorkbook(
    Uint8List bytes, {
    required String title,
  }) async {
    final workbook = Excel.decodeBytes(bytes);
    final regular = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );
    final medium = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Medium.ttf'),
    );
    final document = pw.Document(
      theme: pw.ThemeData.withFont(base: regular, bold: medium),
    );
    final green = PdfColor.fromHex('#176B46');
    for (final entry in workbook.tables.entries) {
      // Supplier sections already contain the same order rows without duplication.
      if (entry.key == 'All Items' &&
          workbook.tables.keys.any(
            (name) =>
                ['Pasar', 'Balaji', 'Admin Store', 'Other'].contains(name),
          )) {
        continue;
      }
      final rows = entry.value.rows
          .map(
            (row) => row.map((cell) => cell?.value?.toString() ?? '').toList(),
          )
          .toList();
      while (rows.isNotEmpty &&
          rows.last.every((value) => value.trim().isEmpty)) {
        rows.removeLast();
      }
      if (rows.isEmpty) continue;
      final isInstructions = entry.key == 'Instructions';
      final hasTitle = rows.first.first.startsWith('ThaqwaHive');
      final headerIndex = hasTitle ? 2 : 0;
      if (!isInstructions && rows.length <= headerIndex) continue;
      final headers = isInstructions ? <String>[] : rows[headerIndex];
      final columnCount = headers.length;
      final content = isInstructions
          ? rows
          : rows
                .skip(headerIndex + 1)
                .where((row) => row.any((value) => value.trim().isNotEmpty))
                .toList();
      if (content.isEmpty &&
          ['Pasar', 'Balaji', 'Admin Store', 'Other'].contains(entry.key)) {
        continue;
      }
      final metadata = hasTitle && rows.length > 1
          ? rows[1].where((value) => value.trim().isNotEmpty).join('   |   ')
          : '';
      final wide = columnCount > 5;
      final widths = <int, pw.TableColumnWidth>{};
      for (var i = 0; i < columnCount; i++) {
        final header = headers[i].toLowerCase();
        widths[i] = pw.FlexColumnWidth(
          header.contains('item') ||
                  header.contains('description') ||
                  header.contains('reason') ||
                  header.contains('notes')
              ? 2
              : 1,
        );
      }
      document.addPage(
        pw.MultiPage(
          pageFormat: wide ? PdfPageFormat.a4.landscape : PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(28, 30, 28, 30),
          maxPages: 200,
          header: (_) => pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'THAQWA HIVE',
                style: pw.TextStyle(font: medium, color: green, fontSize: 9),
              ),
              pw.SizedBox(height: 5),
              pw.Text(
                title,
                style: pw.TextStyle(
                  font: medium,
                  fontSize: 18,
                  color: PdfColors.grey900,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Text(
                entry.key,
                style: pw.TextStyle(font: medium, fontSize: 11, color: green),
              ),
              if (metadata.isNotEmpty) ...[
                pw.SizedBox(height: 5),
                pw.Text(
                  metadata,
                  style: const pw.TextStyle(
                    fontSize: 9,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
              pw.SizedBox(height: 12),
            ],
          ),
          footer: (context) => pw.Align(
            alignment: pw.Alignment.centerRight,
            child: pw.Text(
              'Page ${context.pageNumber} / ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
          ),
          build: (_) => [
            if (isInstructions)
              for (final row in content)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 5),
                  child: pw.Text(
                    row.join(' '),
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                )
            else
              pw.TableHelper.fromTextArray(
                headers: headers,
                data: [
                  if (content.isEmpty) List.filled(columnCount, ''),
                  for (final row in content)
                    List.generate(
                      columnCount,
                      (index) => index < row.length ? row[index] : '',
                    ),
                ],
                columnWidths: widths,
                headerStyle: pw.TextStyle(
                  font: medium,
                  color: PdfColors.white,
                  fontSize: wide ? 7 : 9,
                ),
                headerDecoration: pw.BoxDecoration(color: green),
                cellStyle: pw.TextStyle(font: regular, fontSize: wide ? 7 : 9),
                cellPadding: const pw.EdgeInsets.symmetric(
                  horizontal: 5,
                  vertical: 5,
                ),
                border: pw.TableBorder.all(
                  color: PdfColors.grey300,
                  width: 0.5,
                ),
                oddRowDecoration: const pw.BoxDecoration(
                  color: PdfColors.grey100,
                ),
              ),
            if (!isInstructions && content.isEmpty)
              pw.Padding(
                padding: const pw.EdgeInsets.only(top: 8),
                child: pw.Text(
                  entry.key == 'Items'
                      ? 'Blank reference template. Use the Excel file to import items.'
                      : 'No items in this section.',
                  style: const pw.TextStyle(fontSize: 9),
                ),
              ),
          ],
        ),
      );
    }
    return document.save();
  }

  static Future<void> shareWorkbook(
    Uint8List bytes, {
    required String title,
    required String fileName,
  }) async {
    final pdf = await fromWorkbook(bytes, title: title);
    await downloadDocument(pdf, fileName, 'application/pdf');
  }
}
