double? _quantity(Object? value) =>
    value is num ? value.toDouble() : double.tryParse('$value');

String _unit(Object? value) => '${value ?? ''}'.trim().toLowerCase();

bool _different(Object? first, Object? second) {
  final a = _quantity(first), b = _quantity(second);
  return a != null && b != null && a != b;
}

/// Legacy audit entries identify items by name, so callers must ensure the
/// name is unique within the order before using those entries.
bool itemWasAdjusted(
  Map<String, dynamic> item,
  String status,
  Iterable<Map<String, dynamic>> events, {
  bool uniqueName = true,
}) {
  if (item['post_delivery_edited'] == true || item['final_source'] == 'sv') {
    return true;
  }
  if (['verified', 'assigned', 'collected', 'completed'].contains(status) &&
      _different(item['requested_qty'], item['approved_qty'])) {
    return true;
  }
  if (item['purchase_confirmed'] == true ||
      ['collected', 'completed'].contains(status)) {
    if (_different(item['approved_qty'], item['collected_qty'])) return true;
    final previous = _unit(item['unit_type']);
    final next = _unit(item['collected_unit']);
    if (previous.isNotEmpty && next.isNotEmpty && previous != next) return true;
  }
  if (status == 'completed' || item['delivery_confirmed'] == true) {
    if (_different(item['collected_qty'], item['delivered_qty'])) return true;
    final previous = _unit(item['collected_unit'] ?? item['unit_type']);
    final next = _unit(item['delivered_unit']);
    if (previous.isNotEmpty && next.isNotEmpty && previous != next) return true;
  }
  if (!uniqueName) return false;
  final name = '${item['item_name'] ?? ''}'.trim().toLowerCase();
  if (name.isEmpty) return false;
  for (final event in events) {
    if (event['action'] == 'add item' &&
        '${event['note'] ?? ''}'.trim().toLowerCase() == name) {
      return true;
    }
    final changes = event['changes'];
    if (changes is! List) continue;
    for (final change in changes.whereType<Map>()) {
      if ('${change['item'] ?? ''}'.trim().toLowerCase() != name) continue;
      if (_different(change['before'], change['after'])) return true;
      final beforeUnit = _unit(change['previous_unit']);
      final afterUnit = _unit(change['unit']);
      if (beforeUnit.isNotEmpty &&
          afterUnit.isNotEmpty &&
          beforeUnit != afterUnit) {
        return true;
      }
    }
  }
  return false;
}
