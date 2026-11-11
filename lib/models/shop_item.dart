/// ShopItem represents a product stocked in a specific shop.
/// Master fields (name, brand, category, unitSize) come directly from the master products SQLite table.
/// Shop-specific fields (sellingPrice, costPrice, stockQuantity, lowStockThreshold) belong to the shop owner.
class ShopItem {
  final int? id;
  final int shopId;
  final String barcode;
  final double sellingPrice;
  final double costPrice;
  final int stockQuantity;
  final int lowStockThreshold;
  final String shelfLocation;
  final DateTime updatedAt;

  // Joined from master `products` table
  final String productName;
  final String brand;
  final String category;
  final String unitSize;

  ShopItem({
    this.id,
    required this.shopId,
    required this.barcode,
    required this.sellingPrice,
    this.costPrice = 0.0,
    required this.stockQuantity,
    this.lowStockThreshold = 5,
    this.shelfLocation = '',
    DateTime? updatedAt,
    required this.productName,
    required this.brand,
    required this.category,
    required this.unitSize,
  }) : updatedAt = updatedAt ?? DateTime.now();

  bool get isLowStock => stockQuantity <= lowStockThreshold && stockQuantity > 0;
  bool get isOutOfStock => stockQuantity <= 0;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'shop_id': shopId,
      'barcode': barcode.trim(),
      'selling_price': sellingPrice,
      'cost_price': costPrice,
      'stock_quantity': stockQuantity,
      'low_stock_threshold': lowStockThreshold,
      'shelf_location': shelfLocation.trim(),
      'updated_at': updatedAt.toIso8601String(),
    };
  }

  factory ShopItem.fromJoinedMap(Map<String, dynamic> map) {
    return ShopItem(
      id: map['id'] as int?,
      shopId: map['shop_id'] as int? ?? 1,
      barcode: map['barcode'] as String? ?? '',
      sellingPrice: (map['selling_price'] as num?)?.toDouble() ?? 0.0,
      costPrice: (map['cost_price'] as num?)?.toDouble() ?? 0.0,
      stockQuantity: map['stock_quantity'] as int? ?? 0,
      lowStockThreshold: map['low_stock_threshold'] as int? ?? 5,
      shelfLocation: map['shelf_location'] as String? ?? '',
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      productName: map['name'] as String? ?? map['product_name'] as String? ?? 'Unknown Product',
      brand: map['brand'] as String? ?? '',
      category: map['category'] as String? ?? '',
      unitSize: map['unit_size'] as String? ?? '',
    );
  }

  ShopItem copyWith({
    int? id,
    int? shopId,
    String? barcode,
    double? sellingPrice,
    double? costPrice,
    int? stockQuantity,
    int? lowStockThreshold,
    String? shelfLocation,
    DateTime? updatedAt,
    String? productName,
    String? brand,
    String? category,
    String? unitSize,
  }) {
    return ShopItem(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      barcode: barcode ?? this.barcode,
      sellingPrice: sellingPrice ?? this.sellingPrice,
      costPrice: costPrice ?? this.costPrice,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      shelfLocation: shelfLocation ?? this.shelfLocation,
      updatedAt: updatedAt ?? this.updatedAt,
      productName: productName ?? this.productName,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      unitSize: unitSize ?? this.unitSize,
    );
  }
}

