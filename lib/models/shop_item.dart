/// ShopItem represents a product stocked in a specific shop.
/// Master fields (name, brand, category, unitSize) come directly from the master products SQLite table.
/// Shop-specific fields (sellingPrice, costPrice, stockQuantity, lowStockThreshold, offers & discounts) belong to the shop owner.
class ShopItem {
  final int? id;
  final int shopId;
  final String barcode;
  final double sellingPrice;
  final double costPrice;
  final double? discountPrice;
  final bool isOfferActive;
  final String? offerLabel;
  final int stockQuantity;
  final int lowStockThreshold;
  final String shelfLocation;
  final DateTime updatedAt;

  // Joined from master `products` table
  final String productName;
  final String brand;
  final String category;
  final String unitSize;

  /// The shop's own code for a loose or unbranded item (see StoreBarcode).
  final bool isStoreItem;

  ShopItem({
    this.id,
    required this.shopId,
    required this.barcode,
    required this.sellingPrice,
    this.costPrice = 0.0,
    this.discountPrice,
    this.isOfferActive = false,
    this.offerLabel,
    required this.stockQuantity,
    this.lowStockThreshold = 5,
    this.shelfLocation = '',
    DateTime? updatedAt,
    required this.productName,
    required this.brand,
    required this.category,
    required this.unitSize,
    this.isStoreItem = false,
  }) : updatedAt = updatedAt ?? DateTime.now();

  bool get isLowStock => stockQuantity <= lowStockThreshold && stockQuantity > 0;
  bool get isOutOfStock => stockQuantity <= 0;

  /// Whether a promotional offer / discount is currently active
  bool get hasActiveDiscount =>
      isOfferActive &&
      discountPrice != null &&
      discountPrice! > 0 &&
      discountPrice! < sellingPrice;

  /// Effective price charged at checkout (discounted if active, otherwise regular selling price)
  double get effectivePrice => hasActiveDiscount ? discountPrice! : sellingPrice;

  /// Amount saved per unit under active offer
  double get discountAmount => hasActiveDiscount ? (sellingPrice - discountPrice!) : 0.0;

  /// Percentage saved under active offer (e.g. 20 for 20% off)
  double get discountPercent =>
      (hasActiveDiscount && sellingPrice > 0) ? ((discountAmount / sellingPrice) * 100) : 0.0;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'shop_id': shopId,
      'barcode': barcode.trim(),
      'selling_price': sellingPrice,
      'cost_price': costPrice,
      if (discountPrice != null) 'discount_price': discountPrice,
      'is_offer_active': isOfferActive ? 1 : 0,
      if (offerLabel != null) 'offer_label': offerLabel!.trim(),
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
      discountPrice: (map['discount_price'] as num?)?.toDouble(),
      isOfferActive: (map['is_offer_active'] as int? ?? 0) == 1,
      offerLabel: map['offer_label'] as String?,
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
      isStoreItem: map['store_shop_id'] != null,
    );
  }

  ShopItem copyWith({
    int? id,
    int? shopId,
    String? barcode,
    double? sellingPrice,
    double? costPrice,
    double? discountPrice,
    bool? isOfferActive,
    String? offerLabel,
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
      discountPrice: discountPrice ?? this.discountPrice,
      isOfferActive: isOfferActive ?? this.isOfferActive,
      offerLabel: offerLabel ?? this.offerLabel,
      stockQuantity: stockQuantity ?? this.stockQuantity,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      shelfLocation: shelfLocation ?? this.shelfLocation,
      updatedAt: updatedAt ?? this.updatedAt,
      productName: productName ?? this.productName,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      unitSize: unitSize ?? this.unitSize,
      isStoreItem: isStoreItem,
    );
  }
}

