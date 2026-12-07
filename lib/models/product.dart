/// Product model representing an item in the local SQLite database.
/// Strictly enforces the 5 required fields as defined in the project specification:
/// 1. Barcode (unique, auto-populated by scanner)
/// 2. Product Name
/// 3. Brand
/// 4. Product Category
/// 5. Unit / Package Size
class Product {
  final int? id;
  final String barcode;
  final String name;
  final String brand;
  final String category;
  final String unitSize;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// Set when the product is in the online catalog's trash (admin portal
  /// only). Never stored in the shop's local database.
  final DateTime? deletedAt;

  bool get isDeleted => deletedAt != null;

  /// For a store item (the shop's own code for loose or unbranded goods):
  /// the local id of the main shop that made it. Null for catalog products.
  /// Store items exist only on the shop's phone and are never sent online.
  final int? storeShopId;

  bool get isStoreItem => storeShopId != null;

  Product({
    this.id,
    required this.barcode,
    required this.name,
    required this.brand,
    required this.category,
    required this.unitSize,
    DateTime? createdAt,
    DateTime? updatedAt,
    this.deletedAt,
    this.storeShopId,
  })  : createdAt = createdAt ?? DateTime.now(),
        updatedAt = updatedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'barcode': barcode.trim(),
      'name': name.trim(),
      'brand': brand.trim(),
      'category': category.trim(),
      'unit_size': unitSize.trim(),
      'created_at': createdAt.toIso8601String(),
      'updated_at': updatedAt.toIso8601String(),
      if (storeShopId != null) 'store_shop_id': storeShopId,
    };
  }

  factory Product.fromMap(Map<String, dynamic> map) {
    return Product(
      id: map['id'] as int?,
      barcode: map['barcode'] as String? ?? '',
      name: map['name'] as String? ?? '',
      brand: map['brand'] as String? ?? '',
      category: map['category'] as String? ?? '',
      unitSize: map['unit_size'] as String? ?? '',
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      updatedAt: map['updated_at'] != null
          ? DateTime.tryParse(map['updated_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      deletedAt: map['deleted_at'] is String ? DateTime.tryParse(map['deleted_at'] as String) : null,
      storeShopId: map['store_shop_id'] as int?,
    );
  }

  Product copyWith({
    int? id,
    String? barcode,
    String? name,
    String? brand,
    String? category,
    String? unitSize,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) {
    return Product(
      id: id ?? this.id,
      barcode: barcode ?? this.barcode,
      name: name ?? this.name,
      brand: brand ?? this.brand,
      category: category ?? this.category,
      unitSize: unitSize ?? this.unitSize,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deletedAt: deletedAt,
      storeShopId: storeShopId,
    );
  }
}
