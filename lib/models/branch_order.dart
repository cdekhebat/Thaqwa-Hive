import '../core/order_label.dart';

class BranchOrder {
  const BranchOrder({
    required this.id,
    required this.branchId,
    required this.status,
    required this.date,
    required this.createdAtText,
    this.destination = '',
    this.adjusted = false,
  });

  final String id;
  final String branchId;
  final String status;
  final String date;
  final String createdAtText;
  final String destination;
  final bool adjusted;

  factory BranchOrder.fromMap(String id, Map<String, dynamic> data) {
    return BranchOrder(
      id: id,
      branchId: '${data['branch_id'] ?? ''}',
      status: '${data['status'] ?? 'pending'}',
      date: '${data['date'] ?? ''}',
      createdAtText: orderTimeLabel(data['created_at']),
      destination: '${data['destination'] ?? ''}',
      adjusted: data['quantity_adjusted'] == true || data['pm_edited'] == true,
    );
  }
}
