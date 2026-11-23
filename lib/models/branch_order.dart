class BranchOrder {
  const BranchOrder({
    required this.id,
    required this.branchId,
    required this.status,
    required this.date,
    required this.createdAtText,
  });

  final String id;
  final String branchId;
  final String status;
  final String date;
  final String createdAtText;

  factory BranchOrder.fromMap(String id, Map<String, dynamic> data) {
    return BranchOrder(
      id: id,
      branchId: '${data['branch_id'] ?? ''}',
      status: '${data['status'] ?? 'pending'}',
      date: '${data['date'] ?? ''}',
      createdAtText: '${data['created_at'] ?? ''}',
    );
  }
}
