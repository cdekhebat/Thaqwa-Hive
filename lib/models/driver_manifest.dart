class DriverAssignment {
  const DriverAssignment({
    required this.id,
    required this.branchId,
    required this.branchName,
    required this.date,
    required this.status,
    required this.revision,
    this.adjusted = false,
    this.createdAtText = '',
  });

  final String id;
  final String branchId;
  final String branchName;
  final String date;
  final String status;
  final int revision;
  final bool adjusted;
  final String createdAtText;
}

class DriverManifestLine {
  const DriverManifestLine({
    required this.id,
    required this.orderId,
    required this.branchId,
    required this.branchName,
    required this.date,
    required this.orderStatus,
    required this.itemId,
    required this.itemName,
    required this.category,
    required this.unit,
    required this.supplier,
    this.pasarSupplier,
    required this.approvedQty,
    required this.purchasedQty,
    required this.purchasedUnit,
    required this.deliveredQty,
    required this.deliveredUnit,
    this.purchaseConfirmed = false,
  });

  final String id;
  final String orderId;
  final String branchId;
  final String branchName;
  final String date;
  final String orderStatus;
  final String itemId;
  final String itemName;
  final String category;
  final String unit;
  final String supplier;
  final String? pasarSupplier;
  final double approvedQty;
  final double purchasedQty;
  final String purchasedUnit;
  final double deliveredQty;
  final String deliveredUnit;
  final bool purchaseConfirmed;
}

class DriverManifest {
  const DriverManifest({
    required this.assignments,
    required this.lines,
    this.branches = const {},
  });

  final List<DriverAssignment> assignments;
  final List<DriverManifestLine> lines;
  final Map<String, String> branches;

  List<String> get dates =>
      assignments.map((order) => order.date).toSet().toList()
        ..sort((a, b) => b.compareTo(a));

  List<DriverManifestLine> purchaseLines(
    String date, {
    bool includeConfirmed = false,
  }) {
    final result = lines
        .where(
          (line) =>
              line.date == date &&
              (line.orderStatus == 'assigned' ||
                  (includeConfirmed &&
                      ['collected', 'completed'].contains(line.orderStatus))) &&
              (includeConfirmed || !line.purchaseConfirmed) &&
              line.approvedQty > 0,
        )
        .toList();
    result.sort((a, b) {
      final byItem = a.itemName.toLowerCase().compareTo(
        b.itemName.toLowerCase(),
      );
      if (byItem != 0) return byItem;
      final byBranch = a.branchName.toLowerCase().compareTo(
        b.branchName.toLowerCase(),
      );
      if (byBranch != 0) return byBranch;
      return a.id.compareTo(b.id);
    });
    return result;
  }

  List<DriverAssignment> deliveryOrders(String date) =>
      assignments
          .where(
            (order) =>
                order.date == date &&
                ['collected', 'completed'].contains(order.status),
          )
          .toList()
        ..sort((a, b) => a.branchName.compareTo(b.branchName));

  List<DriverManifestLine> linesForOrder(String orderId) =>
      lines.where((line) => line.orderId == orderId).toList()
        ..sort((a, b) => a.itemName.compareTo(b.itemName));
}
