import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/services/app_lock_service.dart';
import 'package:product_scanner_app/services/export_service.dart';

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  group('PBKDF2-HMAC-SHA256', () {
    // Test vectors from RFC 7914 §11 (dkLen 64; we compare the first block).
    test('matches the RFC 7914 vector (1 iteration)', () {
      final out = AppLockService.pbkdf2Sha256(utf8.encode('passwd'), utf8.encode('salt'), 1);
      expect(_hex(out), '55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc');
    });

    test('matches the RFC 7914 vector (80000 iterations)', () {
      final out = AppLockService.pbkdf2Sha256(utf8.encode('Password'), utf8.encode('NaCl'), 80000);
      expect(_hex(out), '4ddcd8f60b98be21830cee5ef22701f9641a4418d04c0414aeff08876b34ab56');
    });
  });

  group('App PIN rules', () {
    test('accepts 4 to 6 digits', () {
      expect(AppLockService.validatePin('2580'), isNull);
      expect(AppLockService.validatePin('739214'), isNull);
    });

    test('rejects weak or malformed PINs', () {
      for (final bad in ['', '123', '1234567', '12a4', '0000', '1111', '1234', '4321', '345678', '9876']) {
        expect(AppLockService.validatePin(bad), isNotNull, reason: bad);
      }
    });
  });

  group('CSV formula protection', () {
    test('prefixes cells that spreadsheets would run as formulas', () {
      for (final v in ['=HYPERLINK("x")', '+254712345678', '-2+3', '@SUM(A1)', '\tx', '\rx']) {
        expect(ExportService.csvSafe(v), "'$v");
        expect(ExportService.csvUnsafe(ExportService.csvSafe(v)), v);
      }
    });

    test('leaves ordinary text and numbers alone', () {
      expect(ExportService.csvSafe('Sugar 1kg'), 'Sugar 1kg');
      expect(ExportService.csvUnsafe("Mama's Kiosk"), "Mama's Kiosk");
      final csv = ExportService.toCsv([
        ['name', 'qty'],
        ['=1+1', -5],
      ]);
      expect(csv, contains("'=1+1"));
      expect(csv, contains('-5'));
      expect(csv, isNot(contains("'-5")));
    });
  });
}
