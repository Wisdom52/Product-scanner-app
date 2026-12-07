/// GTIN barcode validation (GTIN-8, UPC-A, EAN-13, GTIN-14).
///
/// Mirrors `public.gtin_is_valid()` in supabase/schema.sql.
enum BarcodeStatus {
  /// A standard retail barcode whose check digit is correct.
  valid,

  /// Standard length and digits only, but the last (check) digit is wrong —
  /// almost always a typing or scanning mistake.
  badCheckDigit,

  /// Not a standard retail barcode (letters, or an unusual length). Fine for
  /// shop-internal codes, but worth a second look.
  nonStandard,
}

class BarcodeCheck {
  static const _gtinLengths = {8, 12, 13, 14};

  static BarcodeStatus check(String raw) {
    final code = raw.trim();
    if (!RegExp(r'^[0-9]+$').hasMatch(code) || !_gtinLengths.contains(code.length)) {
      return BarcodeStatus.nonStandard;
    }
    var sum = 0;
    for (var i = 1; i < code.length; i++) {
      final digit = code.codeUnitAt(code.length - 1 - i) - 48;
      sum += digit * (i.isOdd ? 3 : 1);
    }
    final expected = (10 - sum % 10) % 10;
    return expected == code.codeUnitAt(code.length - 1) - 48
        ? BarcodeStatus.valid
        : BarcodeStatus.badCheckDigit;
  }

  /// Short human explanation, or null for a valid barcode.
  static String? message(String raw) {
    switch (check(raw)) {
      case BarcodeStatus.valid:
        return null;
      case BarcodeStatus.badCheckDigit:
        return 'The check digit is wrong. This is usually a typing or scanning mistake.';
      case BarcodeStatus.nonStandard:
        return 'Not a standard retail barcode (EAN-8/13, UPC-A or GTIN-14). '
            'Fine for shop-internal codes.';
    }
  }
}
