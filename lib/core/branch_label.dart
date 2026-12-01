String branchNameOnly(String id, [String? name]) {
  final value = name?.trim() ?? '';
  if (value.isNotEmpty && value != id) {
    return value.contains(' | ') ? value.split(' | ').last.trim() : value;
  }
  final readable = id
      .replaceFirst(RegExp(r'^location_', caseSensitive: false), '')
      .replaceAll('_', ' ')
      .trim();
  if (readable.isEmpty) return 'Unknown branch';
  return readable.toLowerCase().replaceAllMapped(
    RegExp(r'(^|[\s-])([a-z])'),
    (match) => '${match[1]}${match[2]!.toUpperCase()}',
  );
}

String branchDisplayName(Map<String, dynamic> data, String id) {
  final name = '${data['name'] ?? id}';
  final code = '${data['short_name'] ?? ''}'.trim();
  final number = '${data['number'] ?? ''}'.trim();
  if (code.isEmpty || number.isEmpty) return name;
  return '$code-${number.padLeft(2, '0')} | $name';
}

String compactBranchLabel(String id, String name) {
  if (name.contains(' | ')) return name.split(' | ').first;
  final idMatch = RegExp(
    r'^branch[_ -]?(\d+)$',
    caseSensitive: false,
  ).firstMatch(id);
  final nameMatch = RegExp(
    r'^branch\s+(\d+)\b',
    caseSensitive: false,
  ).firstMatch(name);
  final number = idMatch?.group(1) ?? nameMatch?.group(1);
  return number == null ? id : number.padLeft(2, '0');
}
