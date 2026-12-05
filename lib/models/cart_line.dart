import 'item.dart';

class CartLine {
  CartLine({required this.item, this.qty = 1});

  final Item item;
  double qty;
}
