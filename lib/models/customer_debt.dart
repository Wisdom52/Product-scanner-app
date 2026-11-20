/// Represents customer credit / debt when buying on credit at the Cashier (POS).
class CustomerDebt {
  final int? id;
  final int shopId;
  final int? saleId;
  final String? receiptNumber;
  final String customerName;
  final String? customerPhone;
  final double totalAmount;
  final double amountPaid;
  final String status; // 'unpaid', 'partially_paid', 'reconciled'
  final DateTime? dueDate;
  final String? notes;
  final DateTime createdAt;
  final DateTime? reconciledAt;

  CustomerDebt({
    this.id,
    required this.shopId,
    this.saleId,
    this.receiptNumber,
    required this.customerName,
    this.customerPhone,
    required this.totalAmount,
    this.amountPaid = 0.0,
    this.status = 'unpaid',
    this.dueDate,
    this.notes,
    DateTime? createdAt,
    this.reconciledAt,
  }) : createdAt = createdAt ?? DateTime.now();

  double get remainingAmount => (totalAmount - amountPaid).clamp(0.0, double.infinity);
  bool get isReconciled => status == 'reconciled' || remainingAmount <= 0.001;
  bool get isOverdue => !isReconciled && dueDate != null && DateTime.now().isAfter(dueDate!);

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'shop_id': shopId,
      if (saleId != null) 'sale_id': saleId,
      if (receiptNumber != null) 'receipt_number': receiptNumber,
      'customer_name': customerName,
      if (customerPhone != null) 'customer_phone': customerPhone,
      'total_amount': totalAmount,
      'amount_paid': amountPaid,
      'status': status,
      if (dueDate != null) 'due_date': dueDate!.toIso8601String(),
      if (notes != null) 'notes': notes,
      'created_at': createdAt.toIso8601String(),
      if (reconciledAt != null) 'reconciled_at': reconciledAt!.toIso8601String(),
    };
  }

  factory CustomerDebt.fromMap(Map<String, dynamic> map) {
    return CustomerDebt(
      id: map['id'] as int?,
      shopId: map['shop_id'] as int? ?? 1,
      saleId: map['sale_id'] as int?,
      receiptNumber: map['receipt_number'] as String?,
      customerName: map['customer_name'] as String? ?? 'Customer',
      customerPhone: map['customer_phone'] as String?,
      totalAmount: (map['total_amount'] as num?)?.toDouble() ?? 0.0,
      amountPaid: (map['amount_paid'] as num?)?.toDouble() ?? 0.0,
      status: map['status'] as String? ?? 'unpaid',
      dueDate: map['due_date'] != null ? DateTime.tryParse(map['due_date'] as String) : null,
      notes: map['notes'] as String?,
      createdAt: map['created_at'] != null
          ? DateTime.tryParse(map['created_at'] as String) ?? DateTime.now()
          : DateTime.now(),
      reconciledAt: map['reconciled_at'] != null ? DateTime.tryParse(map['reconciled_at'] as String) : null,
    );
  }

  CustomerDebt copyWith({
    int? id,
    int? shopId,
    int? saleId,
    String? receiptNumber,
    String? customerName,
    String? customerPhone,
    double? totalAmount,
    double? amountPaid,
    String? status,
    DateTime? dueDate,
    String? notes,
    DateTime? createdAt,
    DateTime? reconciledAt,
  }) {
    return CustomerDebt(
      id: id ?? this.id,
      shopId: shopId ?? this.shopId,
      saleId: saleId ?? this.saleId,
      receiptNumber: receiptNumber ?? this.receiptNumber,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      totalAmount: totalAmount ?? this.totalAmount,
      amountPaid: amountPaid ?? this.amountPaid,
      status: status ?? this.status,
      dueDate: dueDate ?? this.dueDate,
      notes: notes ?? this.notes,
      createdAt: createdAt ?? this.createdAt,
      reconciledAt: reconciledAt ?? this.reconciledAt,
    );
  }
}

/// Represents an individual payment made toward clearing a customer's debt.
class DebtPayment {
  final int? id;
  final int debtId;
  final double amount;
  final String paymentMethod;
  final String? notes;
  final DateTime paidAt;

  DebtPayment({
    this.id,
    required this.debtId,
    required this.amount,
    this.paymentMethod = 'Cash',
    this.notes,
    DateTime? paidAt,
  }) : paidAt = paidAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'debt_id': debtId,
      'amount': amount,
      'payment_method': paymentMethod,
      if (notes != null) 'notes': notes,
      'paid_at': paidAt.toIso8601String(),
    };
  }

  factory DebtPayment.fromMap(Map<String, dynamic> map) {
    return DebtPayment(
      id: map['id'] as int?,
      debtId: map['debt_id'] as int? ?? 0,
      amount: (map['amount'] as num?)?.toDouble() ?? 0.0,
      paymentMethod: map['payment_method'] as String? ?? 'Cash',
      notes: map['notes'] as String?,
      paidAt: map['paid_at'] != null
          ? DateTime.tryParse(map['paid_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
