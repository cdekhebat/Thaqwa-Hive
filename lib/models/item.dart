class Item {
  const Item({
    required this.id,
    required this.name,
    required this.category,
    required this.unit,
    required this.supplier,
    this.pasarSupplier,
  });

  final String id;
  final String name;
  final String category;
  final String unit;
  final String supplier;
  final String? pasarSupplier;

  factory Item.fromMap(String id, Map<String, dynamic> data) {
    return Item(
      id: id,
      name: '${data['name'] ?? id}',
      category: '${data['category'] ?? 'Uncategorized'}',
      unit: '${data['unit_type'] ?? ''}',
      supplier: '${data['supplier'] ?? 'Admin Store'}',
      pasarSupplier: data['pasar_supplier'] as String?,
    );
  }
}
