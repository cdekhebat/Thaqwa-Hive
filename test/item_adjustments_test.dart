import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/app_theme.dart';
import 'package:thaqwa_hive/core/item_adjustments.dart';
import 'package:thaqwa_hive/models/app_user.dart';
import 'package:thaqwa_hive/screens/orders/order_workspace_screen.dart';

void main() {
  final normal = {
    'item_name': 'Carrot',
    'requested_qty': 4,
    'approved_qty': 4,
    'collected_qty': 4,
    'delivered_qty': 4,
    'unit_type': 'kg',
    'collected_unit': 'kg',
    'delivered_unit': 'kg',
    'purchase_confirmed': true,
    'delivery_confirmed': true,
  };
  test('detects changes without marking normal confirmations', () {
    final routine = [
      {
        'action': 'confirm delivery',
        'changes': [
          {'item': 'Carrot', 'before': 4, 'after': 4, 'unit': 'kg'},
        ],
      },
    ];
    expect(itemWasAdjusted(normal, 'completed', routine), isFalse);
    expect(
      itemWasAdjusted({...normal, 'approved_qty': 3}, 'verified', []),
      isTrue,
    );
    expect(
      itemWasAdjusted({...normal, 'collected_qty': 2}, 'collected', []),
      isTrue,
    );
    expect(
      itemWasAdjusted({...normal, 'delivered_qty': 6}, 'completed', []),
      isTrue,
    );
    expect(
      itemWasAdjusted({...normal, 'collected_unit': 'g'}, 'collected', []),
      isTrue,
    );
    expect(
      itemWasAdjusted({...normal, 'final_source': 'sv'}, 'collected', []),
      isTrue,
    );
    expect(
      itemWasAdjusted(
        {...normal, 'post_delivery_edited': true},
        'completed',
        [],
      ),
      isTrue,
    );
    final changedBack = [
      {
        'action': 'edit',
        'changes': [
          {'item': 'Carrot', 'before': 2, 'after': 4, 'unit': 'kg'},
        ],
      },
    ];
    expect(itemWasAdjusted(normal, 'completed', changedBack), isTrue);
    expect(
      itemWasAdjusted(normal, 'completed', changedBack, uniqueName: false),
      isFalse,
    );
    expect(
      itemWasAdjusted(normal, 'pending', [
        {'action': 'add item', 'note': 'Carrot'},
      ]),
      isTrue,
    );
    expect(
      itemWasAdjusted(
        {
          ...normal,
          'approved_qty': 0,
          'collected_qty': 0,
          'delivered_qty': 0,
          'purchase_confirmed': false,
          'delivery_confirmed': false,
        },
        'pending',
        [],
      ),
      isFalse,
    );
  });

  for (final role in ['SV', 'PM', 'Driver']) {
    for (final dark in [false, true]) {
      testWidgets(
        '$role order history highlights only adjusted rows in ${dark ? 'dark' : 'light'} mode',
        (tester) async {
          final db = FakeFirebaseFirestore();
          await db.collection('branches').doc('b1').set({'name': 'Balakong'});
          await db.collection('branch_orders').doc('o1').set({
            'branch_id': 'b1',
            'status': 'completed',
            'revision': 0,
          });
          await db.collection('order_items').doc('changed').set({
            ...normal,
            'branch_order_id': 'o1',
            'branch_id': 'b1',
            'item_name': 'Onion',
            'delivered_qty': 2,
            'supplier': 'Pasar',
          });
          await db.collection('order_items').doc('normal').set({
            ...normal,
            'branch_order_id': 'o1',
            'branch_id': 'b1',
            'supplier': 'Pasar',
          });
          await db
              .collection('branch_orders')
              .doc('o1')
              .collection('events')
              .doc('e1')
              .set({
                'at': Timestamp.now(),
                'changes': [
                  {'item': 'Onion', 'before': 4, 'after': 2},
                ],
              });
          final user = AppUser(
            uid: role,
            email: '$role@example.test',
            name: role,
            role: role,
            branchId: 'b1',
            driverCode: '',
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: dark ? AppTheme.dark() : AppTheme.light(),
              home: OrderWorkspaceScreen(
                user: user,
                orderId: 'o1',
                database: db,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(find.text('Adjusted'), findsOneWidget);
          expect(
            tester.widget<Text>(find.text('Adjusted')).style!.color,
            dark ? const Color(0xFFE2AA59) : const Color(0xFF9A5808),
          );
          final adjusted = tester.widget<Container>(
            find.byKey(const Key('order-item-changed')),
          );
          final unchanged = tester.widget<Container>(
            find.byKey(const Key('order-item-normal')),
          );
          expect(
            (adjusted.decoration! as BoxDecoration).color,
            (unchanged.decoration! as BoxDecoration).color,
          );
          expect(
            (adjusted.decoration! as BoxDecoration).border,
            isNot((unchanged.decoration! as BoxDecoration).border),
          );
          expect((adjusted.decoration! as BoxDecoration).color!.a, 1);
          expect(find.textContaining('Delivery difference: 2'), findsOneWidget);
        },
      );
    }
  }
}
