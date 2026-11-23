class OrderItemLine {
  const OrderItemLine({
    required this.id,
    required this.itemName,
    required this.category,
    required this.unit,
    required this.supplier,
    required this.requestedQty,
    required this.approvedQty,
    required this.status,
  });

  final String id;
  final String itemName;
  final String category;
  final String unit;
  final String supplier;
  final double requestedQty;
  final double approvedQty;
  final String status;

  factory OrderItemLine.fromMap(String id, Map<String, dynamic> data) {
    return OrderItemLine(
      id: id,
      itemName: '${data['item_name'] ?? ''}',
      category: '${data['category'] ?? 'Uncategorized'}',
      unit: '${data['unit_type'] ?? ''}',
      supplier: '${data['supplier'] ?? 'Admin Store'}',
      requestedQty: _number(data['requested_qty']),
      approvedQty: _number(data['approved_qty']),
      status: '${data['status'] ?? 'pending'}',
    );
  }

  static double _number(dynamic value) {
    if (value is int) return value.toDouble();
    if (value is double) return value;
    return double.tryParse('$value') ?? 0;
  }
}
