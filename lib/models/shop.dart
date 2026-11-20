/// Shop model representing a merchant/retailer store account or branch.
class Shop {
  final int? id;
  final String name;
  final String ownerName;
  final String phone;
  final String location;
  final String currency;
  final int? parentId; // null = Main Shop, non-null = Branch belonging to a Main Shop
  final DateTime createdAt;

  Shop({
    this.id,
    required this.name,
    required this.ownerName,
    this.phone = '',
    this.location = '',
    this.currency = 'KES',
    this.parentId,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  /// Whether this store is a branch of another main shop
  bool get isBranch => parentId != null;

  /// Whether this store is a primary/main shop account
  bool get isMainShop => parentId == null;

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name.trim(),
      'owner_name': ownerName.trim(),
      'phone': phone.trim(),
      'location': location.trim(),
      'currency': currency.trim().toUpperCase(),
      'parent_id': parentId,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory Shop.fromMap(Map<String, dynamic> map) {
    return Shop(
      id: map['id'] as int?,
      name: map['name'] as String? ?? 'Unnamed Shop',
      ownerName: map['owner_name'] as String? ?? 'Shop Owner',
      phone: map['phone'] as String? ?? '',
      location: map['location'] as String? ?? '',
      currency: map['currency'] as String? ?? 'KES',
      parentId: map['parent_id'] as int?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  Shop copyWith({
    int? id,
    String? name,
    String? ownerName,
    String? phone,
    String? location,
    String? currency,
    int? parentId,
    bool clearParentId = false,
    DateTime? createdAt,
  }) {
    return Shop(
      id: id ?? this.id,
      name: name ?? this.name,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      location: location ?? this.location,
      currency: currency ?? this.currency,
      parentId: clearParentId ? null : (parentId ?? this.parentId),
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
