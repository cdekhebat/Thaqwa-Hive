import 'dart:io';

import 'package:excel/excel.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/modules/excel_export/workbook_export.dart';
import 'package:thaqwa_hive/services/workflow_service.dart';

void main() {
  test('collected Balaji workbook opens with visible items', () {
    final bytes = WorkbookExport.orderBytes(
      {
        'branch_id': 'location_balakong',
        'date': '2026-11-30',
        'status': 'collected',
        'quantity_adjusted': true,
      },
      [
        {
          'supplier': 'Balaji',
          'item_name': '100 Plus 325 ml',
          'unit_type': 'tin',
          'requested_qty': 3,
          'approved_qty': 3,
          'collected_qty': 2,
          'collected_unit': 'tin',
          'sv_received_qty': 1,
          'sv_received_unit': 'tin',
          'final_source': 'sv',
        },
        {
          'supplier': 'Balaji',
          'item_name': 'Adabi Perencah Sup 1 kg',
          'unit_type': 'pack',
          'requested_qty': 2,
          'approved_qty': 2,
          'collected_qty': 2,
          'collected_unit': 'pack',
        },
      ],
    );
    final workbook = Excel.decodeBytes(bytes);
    expect(workbook.tables.keys.first, 'All Items');
    expect(
      workbook['All Items'].rows[3][0]!.value.toString(),
      '100 Plus 325 ml',
    );
    expect(workbook['All Items'].rows[3][1]!.value.toString(), 'Balaji');
    expect(workbook['Balaji'].rows[3][0]!.value.toString(), '100 Plus 325 ml');
    expect(
      workbook['Balaji'].rows[4][0]!.value.toString(),
      'Adabi Perencah Sup 1 kg',
    );
    if (Platform.environment['THAQWA_EXCEL_PREVIEW'] == '1') {
      File('${Directory.systemTemp.path}/thaqwa_balaji_preview.xlsx').writeAsBytesSync(bytes);
    }
  });
  test(
    'PM saved adjustments export correct values at each order stage',
    () async {
      const pm = AppUser(
        uid: 'pm',
        email: 'pm@example.test',
        name: 'PM',
        role: 'PM',
        branchId: '',
        driverCode: '',
      );
      for (final status in ['verified', 'collected', 'completed']) {
        final db = FakeFirebaseFirestore();
        await db.collection('branch_orders').doc('o').set({
          'branch_id': 'location_balakong',
          'date': '2026-11-30',
          'status': status,
          'revision': 0,
          'pm_edit_count': 0,
        });
        await db.collection('order_items').doc('i').set({
          'branch_order_id': 'o',
          'branch_id': 'location_balakong',
          'item_name': 'Sawi',
          'supplier': 'Pasar',
          'unit_type': 'kg',
          'requested_qty': 3,
          'approved_qty': 4,
          'collected_qty': 5,
          'collected_unit': 'kg',
          'delivered_qty': 7,
          'delivered_unit': 'kg',
          'rejection_reason': '',
        });
        await WorkflowService(db).save(
          user: pm,
          orderId: 'o',
          revision: 0,
          action: 'manager_edit',
          quantities: {'i': 9},
          units: {'i': 'pack'},
          changeReason: 'Corrected count',
        );
        final order = (await db.collection('branch_orders').doc('o').get())
            .data()!;
        final item = (await db.collection('order_items').doc('i').get())
            .data()!;
        final book = Excel.decodeBytes(
          WorkbookExport.orderBytes(order, [item]),
        );
        final row = book['Pasar'].rows[3];
        expect(book['Pasar'].rows[2][2]!.value.toString(), 'Current unit');
        expect(row[2]!.value.toString(), 'pack');
        expect(row[3]!.value, anyOf(IntCellValue(3), DoubleCellValue(3)));
        expect(row[4]!.value, anyOf(IntCellValue(9), DoubleCellValue(9)));
        expect(row[5]!.value, anyOf(IntCellValue(5), DoubleCellValue(5)));
        expect(row[6]!.value.toString(), 'kg');
        expect(row[7]!.value, anyOf(IntCellValue(7), DoubleCellValue(7)));
        expect(row[8]!.value.toString(), 'kg');
        if (status == 'completed') {
          expect(row[9]!.value, anyOf(IntCellValue(9), DoubleCellValue(9)));
          expect(row[10]!.value.toString(), 'pack');
        } else if (status == 'collected') {
          expect(row[9]!.value, anyOf(IntCellValue(5), DoubleCellValue(5)));
          expect(row[10]!.value.toString(), 'kg');
        } else {
          expect(row[9]?.value, isNull);
        }
      }
    },
  );
  test('order workbooks open on a populated shop for every status', () {
    for (final status in ['pending', 'verified', 'collected', 'completed']) {
      final book = Excel.decodeBytes(
        WorkbookExport.orderBytes(
          {
            'branch_id': 'location_balakong',
            'date': '2026-11-30',
            'status': status,
          },
          [
            {
              'supplier': 'Admin Store',
              'item_name': 'Rice',
              'unit_type': 'bag',
              'requested_qty': 4,
              'approved_qty': 5,
              'collected_qty': 6,
              'collected_unit': 'box',
              'delivered_qty': 7,
              'delivered_unit': 'pack',
              'final_source': 'sv',
              'sv_received_qty': 6,
              'sv_received_unit': 'pack',
            },
          ],
        ),
      );
      expect(book.tables.keys.first, 'All Items');
      expect(book['All Items'].rows[3][0]!.value.toString(), 'Rice');
      final rows = book['Admin Store'].rows;
      expect(rows[1][0]!.value.toString(), 'Balakong');
      expect(rows[3][0]!.value.toString(), 'Rice');
      expect(rows[3][6]!.value.toString(), 'box');
      expect(rows[3][8]!.value.toString(), 'pack');
      if (status == 'completed' || status == 'collected') {
        expect(rows[3][9]!.value, anyOf(IntCellValue(6), DoubleCellValue(6)));
        expect(rows[3][10]!.value.toString(), 'pack');
      } else {
        expect(rows[3][9]?.value, isNull);
      }
    }
  });
  test('collected order uses collected quantity and unit until corrected', () {
    final book = Excel.decodeBytes(
      WorkbookExport.orderBytes(
        {'status': 'collected'},
        [
          {
            'supplier': 'Balaji',
            'item_name': 'Kaya',
            'unit_type': 'pack',
            'collected_qty': 8,
            'collected_unit': 'box',
            'delivered_qty': 0,
          },
        ],
      ),
    );
    final line = book['Balaji'].rows[3];
    expect(line[9]!.value, anyOf(IntCellValue(8), DoubleCellValue(8)));
    expect(line[10]!.value.toString(), 'box');
  });
  test('unrecognized supplier items are retained in Other', () {
    final book = Excel.decodeBytes(
      WorkbookExport.orderBytes(
        {'status': 'completed'},
        [
          {'supplier': 'Legacy', 'item_name': 'Old item', 'delivered_qty': 3},
        ],
      ),
    );
    expect(book.tables.keys.first, 'All Items');
    expect(book['All Items'].rows[3][0]!.value.toString(), 'Old item');
    expect(book['Other'].rows[3][0]!.value.toString(), 'Old item');
  });
  test('completed PM adjustments export the final corrected quantity', () {
    final book = Excel.decodeBytes(
      WorkbookExport.orderBytes(
        {
          'status': 'completed',
          'pm_edited': true,
          'pm_change_reason': 'Corrected count',
        },
        [
          {
            'supplier': 'Pasar',
            'item_name': 'Sawi',
            'unit_type': 'kg',
            'approved_qty': 8,
            'delivered_qty': 10,
            'post_delivery_edited': true,
          },
        ],
      ),
    );
    final rows = book['Pasar'].rows;
    expect(rows[1][3]!.value.toString(), 'Adjusted');
    expect(rows[1][4]!.value.toString(), 'PM reason: Corrected count');
    expect(rows[3][9]!.value, anyOf(IntCellValue(8), DoubleCellValue(8)));
  });
  test(
    'daily cash count exports visible numeric values without recalculation',
    () {
      final book = Excel.decodeBytes(
        WorkbookExport.dailyBytes({
          'branch_id': 'b1',
          'date': '2026-11-30',
          'denominations': {'rm_50': 2, 'rm_10': 3},
        }),
      );
      expect(book.tables.keys.first, 'Total');
      expect(
        book['Cash Count'].rows[1][2]!.value,
        anyOf(IntCellValue(100), DoubleCellValue(100)),
      );
      expect(
        book['Cash Count'].rows[3][2]!.value,
        anyOf(IntCellValue(130), DoubleCellValue(130)),
      );
    },
  );
  test(
    'purchase totals export contains the actual requested and approved quantities',
    () {
      final book = Excel.decodeBytes(
        WorkbookExport.purchaseTotalsBytes('2026-11-30', [
          {
            'supplier': 'Pasar',
            'item_name': 'Sawi',
            'unit_type': 'kg',
            'requested_qty': 3,
            'approved_qty': 5,
          },
        ]),
      );
      final row = book['Purchase Totals'].rows[3];
      expect(row[1]!.value.toString(), 'Sawi');
      expect(row[4]!.value, anyOf(IntCellValue(3), DoubleCellValue(3)));
      expect(row[5]!.value, anyOf(IntCellValue(5), DoubleCellValue(5)));
    },
  );
}
