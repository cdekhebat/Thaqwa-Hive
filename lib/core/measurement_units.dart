class MeasurementUnits {
  const MeasurementUnits._();

  static const values = <String>[
    'kg',
    'g',
    'litre',
    'ml',
    'unit',
    'pack',
    'bag',
    'box',
    'carton',
    'bottle',
    'tray',
    'dozen',
    'tin',
    'piece',
    'roll',
    'tub',
    'kotak',
    'biji',
    'pkt',
    'guni',
    'ikat',
    'ektu',
    'pcs',
    'block',
    'kota',
    'cheef',
  ];

  static String normalize(Object? value) {
    final text = '$value'.trim().toLowerCase();
    return values.contains(text) ? text : 'unit';
  }
}
