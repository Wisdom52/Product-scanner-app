import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/screens/auth/auth_widgets.dart';
import 'package:product_scanner_app/services/password_policy.dart';

void main() {
  group('Duka login phone validation', () {
    test('accepts Kenyan mobile numbers in common formats', () {
      for (final n in ['712 345 678', '0712345678', '254712345678', '+254 712 345 678', '110 345 678']) {
        expect(validateKenyanPhone(n), isNull, reason: n);
      }
    });

    test('rejects empty, short and non-mobile numbers', () {
      expect(validateKenyanPhone(''), isNotNull);
      expect(validateKenyanPhone('71234'), isNotNull);
      expect(validateKenyanPhone('212345678'), isNotNull);
      expect(validateKenyanPhone('07123456789'), isNotNull);
    });

    test('kenyanPhoneE164 gives one form for every way of typing', () {
      for (final n in ['712 345 678', '0712345678', '254712345678', '+254 712 345 678']) {
        expect(kenyanPhoneE164(n), '+254712345678', reason: n);
      }
    });

    test('phoneDigits strips formatting', () {
      expect(phoneDigits('+254 712-345 678'), '254712345678');
    });
  });

  group('Shop password policy', () {
    test('accepts a reasonable password', () {
      expect(PasswordPolicy.problems('Maziwa2025!rafiki'), isEmpty);
      expect(PasswordPolicy.problems('tomato7juice'), isEmpty);
    });

    test('rejects short, letters-only, digits-only and over-long passwords', () {
      expect(PasswordPolicy.validate('ab12'), isNotNull);
      expect(PasswordPolicy.validate('onlyletters'), isNotNull);
      expect(PasswordPolicy.validate('1234567890'), isNotNull);
      expect(PasswordPolicy.validate('a1' * 40), isNotNull);
    });

    test('rejects common passwords regardless of case', () {
      expect(PasswordPolicy.validate('Password123'), isNotNull);
      expect(PasswordPolicy.validate('KENYA2026'), isNotNull);
    });

    test('rejects passwords containing the phone number or shop name', () {
      expect(PasswordPolicy.validate('x712345678y', phone: '+254712345678'), isNotNull);
      expect(PasswordPolicy.validate('Sunrise2026', shopName: 'Sun rise'), isNotNull);
      expect(PasswordPolicy.validate('Sunrise2026', shopName: 'Baraka Mart'), isNull);
    });

    test('strength grows with length and variety', () {
      expect(PasswordPolicy.strength(''), 0);
      expect(PasswordPolicy.strength('abc'), 1);
      expect(PasswordPolicy.strength('tomato7juice'), greaterThanOrEqualTo(3));
      expect(PasswordPolicy.strength('Tomato7-Juice-Box'), 4);
    });
  });
}
