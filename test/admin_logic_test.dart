import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/admin/services/catalog_service.dart';
import 'package:product_scanner_app/admin/utils/barcode_check.dart';

void main() {
  group('BarcodeCheck', () {
    test('accepts valid GTINs of every standard length', () {
      expect(BarcodeCheck.check('5901234123457'), BarcodeStatus.valid); // EAN-13
      expect(BarcodeCheck.check('6161100010214'), isNot(BarcodeStatus.nonStandard));
      expect(BarcodeCheck.check('96385074'), BarcodeStatus.valid); // EAN-8
      expect(BarcodeCheck.check('036000291452'), BarcodeStatus.valid); // UPC-A
      expect(BarcodeCheck.check('10012345678902'), BarcodeStatus.valid); // GTIN-14
    });

    test('flags a wrong check digit', () {
      expect(BarcodeCheck.check('5901234123458'), BarcodeStatus.badCheckDigit);
      expect(BarcodeCheck.check('036000291453'), BarcodeStatus.badCheckDigit);
      expect(BarcodeCheck.message('5901234123458'), contains('check digit'));
    });

    test('treats letters and unusual lengths as non-standard', () {
      expect(BarcodeCheck.check('ABC-123'), BarcodeStatus.nonStandard);
      expect(BarcodeCheck.check('12345'), BarcodeStatus.nonStandard);
      expect(BarcodeCheck.check(''), BarcodeStatus.nonStandard);
      expect(BarcodeCheck.message('5901234123457'), isNull);
    });

    test('ignores surrounding spaces', () {
      expect(BarcodeCheck.check(' 5901234123457 '), BarcodeStatus.valid);
    });
  });

  group('AuditEntry.changes', () {
    test('lists only fields whose value changed, ignoring timestamps', () {
      final e = AuditEntry(
        id: 1,
        actorEmail: 'a@b.c',
        action: 'product.update',
        entityType: 'product',
        createdAt: DateTime(2026),
        oldData: {'id': 5, 'name': 'Milk', 'brand': 'Brookside', 'updated_at': 'x'},
        newData: {'id': 5, 'name': 'Fresh Milk', 'brand': 'Brookside', 'updated_at': 'y'},
      );
      expect(e.changes.keys, ['name']);
      expect(e.changes['name'], ('Milk', 'Fresh Milk'));
    });
  });
}
