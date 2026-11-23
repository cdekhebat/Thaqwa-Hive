class DailyTransaction {
  const DailyTransaction({
    required this.id,
    required this.branchId,
    required this.date,
    required this.purchase,
    required this.cashInHand,
    required this.totalSales,
    required this.salesExclusiveTax,
    required this.serviceTax,
    required this.cigarettesSold,
    required this.denominationTotal,
    required this.notes,
    this.raw = const {},
  });

  final String id;
  final String branchId;
  final String date;
  final double purchase;
  final double cashInHand;
  final double totalSales;
  final double salesExclusiveTax;
  final double serviceTax;
  final double cigarettesSold;
  final double denominationTotal;
  final String notes;
  final Map<String, dynamic> raw;

  factory DailyTransaction.fromMap(String id, Map<String, dynamic> data) {
    return DailyTransaction(
      id: id,
      branchId: '${data['branch_id'] ?? ''}',
      date: '${data['date'] ?? ''}',
      purchase: _number(data['purchase']),
      cashInHand: _number(data['cash_in_hand']),
      totalSales: _number(data['total_sales']),
      salesExclusiveTax: _number(data['sales_exclusive_tax']),
      serviceTax: _number(data['service_tax']),
      cigarettesSold: _number(data['cigarettes_sold']),
      denominationTotal: _number(data['denomination_total']),
      notes: '${data['notes'] ?? ''}',
      raw: Map<String, dynamic>.from(data),
    );
  }

  static double _number(dynamic value) {
    if (value is int) return value.toDouble();
    if (value is double) return value;
    return double.tryParse('$value') ?? 0;
  }
}
