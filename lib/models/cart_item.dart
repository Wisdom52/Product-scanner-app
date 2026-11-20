import 'shop_item.dart';

/// Temporary line item in the active POS Cashier cart.
class CartItem {
  final ShopItem shopItem;
  int quantity;

  CartItem({
    required this.shopItem,
    this.quantity = 1,
  });

  double get subtotal => shopItem.effectivePrice * quantity;
  double get totalCost => shopItem.costPrice * quantity;
}

