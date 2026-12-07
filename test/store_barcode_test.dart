import 'dart:math';
import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/services/store_barcode.dart';

void main() {
  group('StoreBarcode check digit', () {
    test('matches real EAN-13 barcodes', () {
      expect(StoreBarcode.checkDigit('590123412345'), 7); // 5901234123457
      expect(StoreBarcode.checkDigit('400638133393'), 1); // 4006381333931
      expect(StoreBarcode.isValidEan13('5901234123457'), isTrue);
      expect(StoreBarcode.isValidEan13('5901234123458'), isFalse);
      expect(StoreBarcode.isValidEan13('590123412345'), isFalse);
    });
  });

  group('StoreBarcode.generate', () {
    test('makes valid in-store codes starting with 20', () {
      final random = Random(42);
      for (var i = 0; i < 200; i++) {
        final code = StoreBarcode.generate(random);
        expect(code.length, 13);
        expect(code.startsWith('20'), isTrue);
        expect(StoreBarcode.isValidEan13(code), isTrue, reason: code);
        expect(StoreBarcode.isInStoreCode(code), isTrue);
      }
    });

    test('codes are random', () {
      final codes = {for (var i = 0; i < 500; i++) StoreBarcode.generate()};
      expect(codes.length, 500);
    });

    test('manufacturer barcodes are not in-store codes', () {
      expect(StoreBarcode.isInStoreCode('5901234123457'), isFalse);
      expect(StoreBarcode.isInStoreCode('6161101600016'), isFalse);
    });
  });
}
