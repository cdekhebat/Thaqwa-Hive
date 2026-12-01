import 'package:flutter_test/flutter_test.dart';
import 'package:thaqwa_hive/core/branch_label.dart';

void main() {
  test('uses stored branch name and removes internal location prefixes', () {
    expect(branchNameOnly('location_balakong'), 'Balakong');
    expect(branchNameOnly('location_bandar_seri_putra'), 'Bandar Seri Putra');
    expect(
      branchNameOnly('location_subang_ara_damansara', 'Subang-Ara Damansara'),
      'Subang-Ara Damansara',
    );
    expect(
      branchNameOnly('location_balakong', 'BLK-01 | Balakong'),
      'Balakong',
    );
    expect(branchNameOnly(''), 'Unknown branch');
  });
}
