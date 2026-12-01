double finalReceivedQuantity(Map<String, dynamic> item) {
  if (item['final_source'] == 'sv') {
    return (item['sv_received_qty'] as num? ?? 0).toDouble();
  }
  if (item['post_delivery_edited'] == true) {
    return (item['approved_qty'] as num? ?? 0).toDouble();
  }
  return (item['delivered_qty'] as num? ?? 0).toDouble();
}

String finalReceivedUnit(Map<String, dynamic> item) {
  if (item['final_source'] == 'sv') {
    return '${item['sv_received_unit'] ?? 'unit'}';
  }
  if (item['post_delivery_edited'] == true) {
    return '${item['unit_type'] ?? 'unit'}';
  }
  return '${item['delivered_unit'] ?? item['unit_type'] ?? 'unit'}';
}

double receivedQuantityForStatus(Map<String, dynamic> item, String status) {
  if (status == 'collected' && item['final_source'] != 'sv') {
    return (item['collected_qty'] as num? ?? 0).toDouble();
  }
  return finalReceivedQuantity(item);
}

String receivedUnitForStatus(Map<String, dynamic> item, String status) {
  if (status == 'collected' && item['final_source'] != 'sv') {
    return '${item['collected_unit'] ?? item['unit_type'] ?? 'unit'}';
  }
  return finalReceivedUnit(item);
}
