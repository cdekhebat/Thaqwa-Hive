import 'dart:io';
import 'dart:typed_data';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/modules/excel_export/workbook_export.dart';
import 'package:thaqwa_hive/modules/item_import/item_import_spreadsheet.dart';
import 'package:thaqwa_hive/modules/pdf_export/pdf_export_service.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/orders/order_workspace_screen.dart';
import 'package:thaqwa_hive/widgets/export_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  for (final role in ['SV', 'PM']) {
    testWidgets('$role order download asks for Excel or PDF', (tester) async {
      final db = FakeFirebaseFirestore();
      await db.collection('branch_orders').doc('o').set({
        'branch_id': 'b1',
        'date': '2026-11-30',
        'status': 'completed',
        'revision': 0,
      });
      await db.collection('order_items').doc('i').set({
        'branch_order_id': 'o',
        'branch_id': 'b1',
        'item_name': 'Sawi',
        'supplier': 'Pasar',
        'unit_type': 'kg',
        'delivered_qty': 2,
      });
      final user = AppUser(
        uid: role,
        email: 'user@example.test',
        name: role,
        role: role,
        branchId: 'b1',
        driverCode: '',
      );
      await tester.pumpWidget(
        MaterialApp(
          home: OrderWorkspaceScreen(user: user, orderId: 'o', database: db),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Download'));
      await tester.pumpAndSettle();
      expect(find.text('Download as'), findsOneWidget);
      expect(find.text('Download Excel'), findsOneWidget);
      expect(find.text('Download PDF'), findsOneWidget);
    });
  }
  testWidgets('download menu offers both formats', (tester) async {
    ExportFormat? selected;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExportMenu(
            label: 'Download template',
            onSelected: (format) => selected = format,
          ),
        ),
      ),
    );
    await tester.tap(find.text('Download template'));
    await tester.pumpAndSettle();
    expect(find.text('Download Excel'), findsOneWidget);
    await tester.tap(find.text('Download PDF'));
    await tester.pumpAndSettle();
    expect(selected, ExportFormat.pdf);
  });

  test(
    'creates PDF files for order, report, daily and all templates',
    () async {
      final order = WorkbookExport.orderBytes(
        {
          'branch_id': 'location_balakong',
          'date': '2026-11-30',
          'status': 'completed',
          'pm_edited': true,
          'pm_change_reason': 'Delivery corrected',
        },
        [
          for (var i = 0; i < 75; i++)
            {
              'supplier': 'Pasar',
              'item_name': 'Long item name for branch inventory $i',
              'category': 'Vegetables',
              'unit_type': 'kg',
              'requested_qty': 3.5,
              'approved_qty': 2.5,
              'collected_qty': 4,
              'collected_unit': 'kg',
              'delivered_qty': 3,
              'delivered_unit': 'kg',
              'post_delivery_edited': true,
            },
        ],
      );
      final cases = <String, Uint8List>{
        'order': order,
        'report': WorkbookExport.reportBytes(
          totals: [
            {
              'branch': 'Balakong',
              'item': 'Sawi',
              'delivered': '3 kg',
              'final': '2.5 kg',
              'adjustment': '-0.5 kg',
            },
          ],
          details: [
            {
              'date': '2026-11-30',
              'branch': 'Balakong',
              'item': 'Sawi',
              'final': '2.5 kg',
            },
          ],
          period: 'November 2026',
          supplier: 'Pasar',
          view: 'Item',
        ),
        'daily': WorkbookExport.dailyBytes({
          'date': '2026-11-30',
          'branch_id': 'location_balakong',
          'denominations': {'rm_50': 2},
        }),
        'purchase': WorkbookExport.purchaseTotalsBytes('2026-11-30', [
          {'supplier': 'Pasar', 'item_name': 'Sawi', 'approved_qty': 2.5},
        ]),
        for (final target in ItemImportTarget.values)
          target.name: ItemImportSpreadsheet.templateBytes(target),
      };
      for (final entry in cases.entries) {
        final pdf = await PdfExportService.fromWorkbook(
          entry.value,
          title: 'Inventory Report',
        );
        expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
        expect(pdf.length, greaterThan(1000));
        if (entry.key == 'order' &&
            Platform.environment['THAQWA_PDF_PREVIEW'] == '1') {
          await File(
            '${Directory.systemTemp.path}/thaqwa_order_preview.pdf',
          ).writeAsBytes(pdf);
        }
      }
    },
  );
}
