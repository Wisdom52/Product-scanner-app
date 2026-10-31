/// ScanRecord model representing a scan log entry for recently scanned products.
class ScanRecord {
  final int? id;
  final String barcode;
  final String? productName;
  final bool isMatched;
  final DateTime scannedAt;

  ScanRecord({
    this.id,
    required this.barcode,
    this.productName,
    required this.isMatched,
    DateTime? scannedAt,
  }) : scannedAt = scannedAt ?? DateTime.now();

  Map<String, dynamic> toMap() {
    return {
      if (id != null) 'id': id,
      'barcode': barcode,
      'product_name': productName,
      'is_matched': isMatched ? 1 : 0,
      'scanned_at': scannedAt.toIso8601String(),
    };
  }

  factory ScanRecord.fromMap(Map<String, dynamic> map) {
    return ScanRecord(
      id: map['id'] as int?,
      barcode: map['barcode'] as String? ?? '',
      productName: map['product_name'] as String?,
      isMatched: (map['is_matched'] as int? ?? 0) == 1,
      scannedAt: map['scanned_at'] != null
          ? DateTime.tryParse(map['scanned_at'] as String) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}
