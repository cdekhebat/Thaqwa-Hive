import '../models/item.dart';

/// The Pasar purchase groups from the supplier list supplied by the owner.
const pasarSupplierNames = <String>[
  'Outside Supplier',
  'Melon-Fruits',
  'CTG',
  'Ayisha',
  'Lucky Star',
  'Tomato Supplier',
];

const pasarSupplierItems = <String, List<String>>{
  'Outside Supplier': [
    'Sawi',
    'Bayam',
    'Kangkong',
    'Kailan',
    'Udang - Tomyam',
    'Udang - Big Size',
    'Ikan Keli',
    'Ikan- SONTHA KARI',
  ],
  'Melon-Fruits': [
    'Orange - Kotak',
    'Orange - Biji',
    'Apple - Biji',
    'Apple - Kotak',
    'Water Melon',
    'Lemon - Biji',
    'Lemon - Kotak',
    'Mangga Juice',
    'Nenas',
    'Nenas Sarawak',
    'Pisang',
    'Strabery',
  ],
  'CTG': [
    'Limau Nipis',
    'Beans',
    'Jagung Muda',
    'Kobis',
    'Brokoli',
    'Karot',
    'Halia - Big - Kotak',
    'Halia - Small - Kotak',
    'CILI API MERA - 1kg kota',
    'Cili Padi',
    'Ubi Kentang',
    'D - Ketumbar',
    'D - Soup',
    'D - Bawang',
    'D - Kari',
    'D - Pandan',
    'D - Limau',
    'D - Pisang',
    'Daun Kucai',
    'Daun Asam',
    'Daun Kunyit',
    'Batang Soup',
    'Serai',
    'Lengkuas',
    'Bawang Putih',
    'Bawang Holand',
  ],
  'Ayisha': [
    'Bendi',
    'Limau Kasturi',
    'Timun',
    'Kacang Panjang',
    'Awarakkai',
    'Short Beans',
    'Labu - Air',
    'Ular',
    'Petola',
    'Peria',
    'LABU MANIS (Pumpkin)',
    'Baby Kailan',
    'Beetroot - Sontha Kari',
    'Mangga',
    'Kayu',
    'Halia Bentong',
    'D - Pudina',
    'Cindawan',
    'Sengkuang',
    'Tauhu',
    'Tauge',
    'Tempeh',
    'Abc Kacang - Mixed Veg',
    'Salad',
  ],
  'Lucky Star': [
    'Kambing Perut',
    'Daging - Kicap',
    'Daging - Tomyam',
    'Tulang',
    'Daging Ekur',
    'Ikan - Bawal',
    '3*6--SOTONG-pandari',
    '6*10--SOTONG-pandari',
    '10*20--BLOCK - SOTONG - tomyam',
    '10*20--KOTAK - SOTONG - tomyam',
    'AYAM ISI - (Per pkt 2kg)',
  ],
  'Tomato Supplier': [
    'Cili Hijau',
    'Cili Merah',
    'Terung Panjang',
    'Terung Bulat',
    'Tomato',
    'Japan Timun',
    'Lobak Putih',
    'Labu Siam',
    'Capsicum - Green',
  ],
};

String? pasarSupplierForName(String name) {
  final key = (_legacyNames[name] ?? name).trim().toLowerCase();
  for (final entry in pasarSupplierItems.entries) {
    if (entry.value.any((item) => item.toLowerCase() == key)) return entry.key;
  }
  return null;
}

/// Names that were imported before the source list distinguished variants.
const _legacyNames = <String, String>{
  'Orange': 'Orange - Kotak',
  'BLOCK - SOTONG - tomyam': '10*20--BLOCK - SOTONG - tomyam',
  'KOTAK - SOTONG - tomyam': '10*20--KOTAK - SOTONG - tomyam',
};

List<Item> buildPasarCatalog(List<Item> existing) {
  final result = <Item>[];
  for (final item in existing.where((item) => item.supplier == 'Pasar')) {
    final name = _legacyNames[item.name] ?? item.name;
    final group = pasarSupplierForName(name);
    if (group == null) continue;
    result.add(
      Item(
        id: item.id,
        name: name,
        category: item.category,
        unit: item.unit,
        supplier: 'Pasar',
        pasarSupplier: group,
      ),
    );
  }
  const additions = <(String, String, String, String)>[
    ('item_pasar_orange_biji', 'Orange - Biji', 'Fruits', 'biji'),
    ('item_pasar_strabery', 'Strabery', 'Fruits', 'pkt'),
    ('item_pasar_daun_kunyit', 'Daun Kunyit', 'Vegetables', 'g'),
    ('item_pasar_bawang_holand', 'Bawang Holand', 'Vegetables', 'guni'),
    (
      'item_pasar_sotong_pandari_3x6',
      '3*6--SOTONG-pandari',
      'Seafood',
      'kotak',
    ),
    (
      'item_pasar_sotong_pandari_6x10',
      '6*10--SOTONG-pandari',
      'Seafood',
      'kotak',
    ),
    ('item_pasar_japan_timun', 'Japan Timun', 'Vegetables', 'kg'),
  ];
  for (final (id, name, category, unit) in additions) {
    result.add(
      Item(
        id: id,
        name: name,
        category: category,
        unit: unit,
        supplier: 'Pasar',
        pasarSupplier: pasarSupplierForName(name),
      ),
    );
  }
  return result;
}
