import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Small wrapper around the platform's secure storage (Android Keystore /
/// iOS Keychain) for secrets: the shop session token and the app PIN.
///
/// Reads never throw: a storage failure reads as "nothing saved", and a
/// failed write returns false so callers can fall back to not remembering
/// the secret (never to plain storage).
class SecureStore {
  SecureStore._();

  static const FlutterSecureStorage _storage = FlutterSecureStorage();

  /// Replaced in tests.
  @visibleForTesting
  static Map<String, String>? testBackend;

  static Future<String?> read(String key) async {
    if (testBackend != null) return testBackend![key];
    try {
      return await _storage.read(key: key);
    } catch (e) {
      debugPrint('Secure storage read failed: $e');
      return null;
    }
  }

  /// Saves [value] (null deletes). Returns false if it couldn't be saved.
  static Future<bool> write(String key, String? value) async {
    if (testBackend != null) {
      value == null ? testBackend!.remove(key) : testBackend![key] = value;
      return true;
    }
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
      return true;
    } catch (e) {
      debugPrint('Secure storage write failed: $e');
      return false;
    }
  }
}
