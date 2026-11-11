/// Shop model representing a merchant/retailer store account.
class Shop {
  final int? id;
  final String name;
  final String ownerName;
  final String phone;
  final String location;
  final String currency;
  final DateTime createdAt;

  Shop({
    this.id,
    required this.name,
    required this.ownerName,
    this.phone = '',
    this.location = '',
    this.currency = 'KES',
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'name': name.trim(),
      'owner_name': ownerName.trim(),
      'phone': phone.trim(),
      'location': location.trim(),
      'currency': currency.trim().toUpperCase(),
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
    DateTime? createdAt,
  }) {
    return Shop(
      id: id ?? this.id,
      name: name ?? this.name,
      ownerName: ownerName ?? this.ownerName,
      phone: phone ?? this.phone,
      location: location ?? this.location,
      currency: currency ?? this.currency,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}

