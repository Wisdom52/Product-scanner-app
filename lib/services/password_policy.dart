/// Password rules for shop accounts. The same rules are enforced by the
/// server (public.password_problem in supabase/schema.sql); this copy gives
/// instant feedback while the owner types.
///
/// Based on current guidance (NIST SP 800-63B / OWASP): a minimum length,
/// a block-list of common and easily guessed passwords, and no personal
/// details such as the phone number or shop name.
class PasswordPolicy {
  PasswordPolicy._();

  static const minLength = 8;

  /// bcrypt only uses the first 72 bytes of a password.
  static const maxLength = 72;

  /// Common passwords (and local favourites) that still meet the other rules.
  /// Kept in sync with public.password_problem().
  static const commonPasswords = {
    'password1', 'password12', 'password123', 'passw0rd', 'p@ssw0rd', 'p@ssword1',
    'abc12345', 'abcd1234', 'abc123456', 'a1234567', 'a12345678', '12345abc', '123456ab', '1234abcd',
    'qwerty123', 'qwerty12', 'qwerty1234', '1q2w3e4r', '1q2w3e4r5t', '1qaz2wsx', 'zaq12wsx', 'q1w2e3r4',
    'iloveyou1', 'iloveyou2', 'admin123', 'admin1234', 'welcome1', 'welcome123', 'letmein1', 'letmein123',
    'test1234', 'test12345', 'pass1234', 'changeme1', 'trustno1', 'master123', 'monkey123', 'dragon123',
    'sunshine1', 'princess1', 'football1', 'baseball1', 'jesus123', 'blessed1', 'love1234', 'god12345',
    'kenya123', 'kenya1234', 'kenya2024', 'kenya2025', 'kenya2026', 'nairobi1', 'nairobi123',
    'mombasa1', 'mombasa123', 'kisumu123', 'nakuru123', 'mpesa123', 'mpesa1234', 'safaricom1',
    'duka1234', 'duka12345', 'myduka123', 'shop1234', 'shop12345', 'myshop123', 'stockpulse1',
    'stockpulse123', 'jesus1234', 'mama1234', 'baba1234',
  };

  /// What is wrong with [password], or an empty list when it is acceptable.
  /// [phone] and [shopName] are the account's details, which the password
  /// must not contain.
  static List<String> problems(String password, {String phone = '', String shopName = ''}) {
    final issues = <String>[];
    if (password.length < minLength) issues.add('Use at least $minLength characters');
    if (password.length > maxLength) issues.add('Use at most $maxLength characters');
    if (!RegExp(r'[A-Za-z]').hasMatch(password) || !RegExp(r'[0-9]').hasMatch(password)) {
      issues.add('Mix letters and numbers');
    }
    if (commonPasswords.contains(password.toLowerCase())) {
      issues.add('This password is too common');
    }
    if (_containsPhone(password, phone)) issues.add('Don\'t use your phone number');
    if (_containsName(password, shopName)) issues.add('Don\'t use your shop name');
    return issues;
  }

  /// First problem as a form-field error, or null when acceptable.
  static String? validate(String? password, {String phone = '', String shopName = ''}) {
    final p = problems(password ?? '', phone: phone, shopName: shopName);
    return p.isEmpty ? null : p.first;
  }

  /// Rough strength from 0 (empty) to 4 (strong), for the strength bar.
  static int strength(String password) {
    if (password.isEmpty) return 0;
    if (password.length < minLength || commonPasswords.contains(password.toLowerCase())) return 1;
    var classes = 0;
    if (RegExp(r'[a-z]').hasMatch(password)) classes++;
    if (RegExp(r'[A-Z]').hasMatch(password)) classes++;
    if (RegExp(r'[0-9]').hasMatch(password)) classes++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) classes++;
    if (classes < 2) return 1;
    var score = 2;
    if (password.length >= 12) score++;
    if (classes >= 3) score++;
    return score.clamp(1, 4);
  }

  static bool _containsPhone(String password, String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length < 9) return false;
    final local = digits.substring(digits.length - 9); // 7XXXXXXXX
    return password.replaceAll(RegExp(r'[^0-9]'), '').contains(local);
  }

  static bool _containsName(String password, String shopName) {
    final name = shopName.toLowerCase().replaceAll(RegExp(r'\s+'), '');
    if (name.length < 4) return false;
    return password.toLowerCase().replaceAll(RegExp(r'\s+'), '').contains(name);
  }
}
