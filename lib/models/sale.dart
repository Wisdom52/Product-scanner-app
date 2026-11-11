/// Represents a completed point-of-sale transaction / order.
class Sale {
  final int? id;
  final int shopId;
  final String receiptNumber;
  final double totalAmount;
  final double totalCost;
  final int itemsCount;
  final String paymentMethod; // Cash, M-Pesa, Card
  final DateTime createdAt;

  Sale({
    this.id,
    required this.shopId,
    required this.receiptNumber,
    required this.totalAmount,
    this.totalCost = 0.0,
    required this.itemsCount,
    this.paymentMethod = 'Cash',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  double get profit => totalAmount - totalCost;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'shop_id': shopId,
      'receipt_number': receiptNumber,
      'total_amount': totalAmount,
      'total_cost': totalCost,
      'items_count': itemsCount,
      'payment_method': paymentMethod,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Sale.fromMap(Map<String, dynamic> map) {
    return Sale(
      id: map['id'] as int?,
      shopId: map['shop_id'] as int? ?? 1,
      receiptNumber: map['receipt_number'] as String? ?? '',
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0.0,
      totalCost: (map['total_cost'] as num?)?.toDouble() ?? 0.0,
      itemsCount: map['items_count'] as int? ?? 0,
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Represents an item line recorded in a sale.
class SaleItem {
  final int? id;
  final int? saleId;
  final String barcode;
  final String productName;
  final String unitSize;
  final int quantity;
  final double unitPrice;
  final double subtotal;

  SaleItem({
    this.id,
    this.saleId,
    required this.barcode,
    required this.productName,
    required this.unitSize,
    required this.quantity,
    required this.unitPrice,
    required this.subtotal,
  });

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      if (saleId != null) 'sale_id': saleId,
      'barcode': barcode,
      'product_name': productName,
      'unit_size': unitSize,
      'quantity': quantity,
      'unit_price': unitPrice,
      'subtotal': subtotal,
    };
  }

  factory SaleItem.fromMap(Map<String, dynamic> map) {
    return SaleItem(
      id: map['id'] as int?,
      saleId: map['sale_id'] as int?,
      barcode: map['barcode'] as String? ?? '',
      productName: map['product_name'] as String? ?? '',
      unitSize: map['unit_size'] as String? ?? '',
      quantity: map['quantity'] as int? ?? 1,
      unitPrice: (map['unit_price'] as num?)?.toDouble() ?? 0.0,
      subtotal: (map['subtotal'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

