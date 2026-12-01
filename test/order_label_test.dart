import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/order_label.dart';

void main() {
  test('order labels use local time and omit missing details', () {
    final time = DateTime(2026, 11, 30, 9, 5);
    expect(orderTimeLabel(Timestamp.fromDate(time)), '09:05');
    expect(orderTimeLabel(null), '');
    expect(
      orderDetails(['2026-11-30', '', 'Pasar', '09:05']),
      '2026-11-30 | Pasar | 09:05',
    );
  });
}
