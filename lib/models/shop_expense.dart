/// Represents an operating expense incurred by a shop (e.g. rent, utilities, wages, supplies).
class ShopExpense {
  final int? id;
  final int shopId;
  final String title;
  final double amount;
  final String category;
  final String paymentMethod;
  final DateTime expenseDate;
  final String? notes;
  final DateTime createdAt;

  const ShopExpense({
    this.id,
    required this.shopId,
    required this.title,
    required this.amount,
    this.category = 'Other Expenses',
    this.paymentMethod = 'Cash',
    required this.expenseDate,
    this.notes,
    required this.createdAt,
  });

  static const List<String> categories = [
    'Rent',
    'Utilities (Water, Power)',
    'Staff Wages & Salaries',
    'Transport & Delivery',
    'Packaging & Supplies',
    'Repairs & Maintenance',
    'Meals & Refreshments',
    'Airtime & Internet',
    'Licenses & Permits',
    'Other Expenses',
  ];

  static const List<String> paymentMethods = [
    'Cash',
    'M-Pesa',
    'Bank Transfer',
    'Other',
  ];

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'shop_id': shopId,
      'title': title,
      'amount': amount,
      'category': category,
      'payment_method': paymentMethod,
      'expense_date': expenseDate.toIso8601String(),
      if (notes != null) 'notes': notes,
      'created_at': createdAt.toIso8601String(),
    };
  }

  factory ShopExpense.fromMap(Map<String, dynamic> map) {
    return ShopExpense(
      id: map['id'] as int?,
      shopId: map['shop_id'] as int? ?? 1,
      title: map['title'] as String? ?? 'Expense',
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      category: map['category'] as String? ?? 'Other Expenses',
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      expenseDate: map['expense_date'] != null
          ? DateTime.tryParse(map['expense_date'].toString()) ?? DateTime.now()
          : DateTime.now(),
      notes: map['notes'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }

  ShopExpense copyWith({
    int? id,
    int? shopId,
    String? title,
    double? amount,
    String? category,
    String? paymentMethod,
    DateTime? expenseDate,
    String? notes,
    DateTime? createdAt,
  }) {
    return ShopExpense(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      category: category ?? this.category,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      expenseDate: expenseDate ?? this.expenseDate,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
