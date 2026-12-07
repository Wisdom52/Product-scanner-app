import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'secure_store.dart';
import 'shop_auth_service.dart';

/// App PIN lock for a shop that stays signed in on the phone.
///
/// The PIN protects the shop's records if the phone is lost or picked up:
/// the app asks for it when it starts and after it was in the background for
/// more than [relockAfter]. Five wrong PINs sign the shop out (the owner then
/// logs in again with the account password). Only a PBKDF2 hash of the PIN
/// is kept, in the phone's secure storage.
class AppLockService extends ChangeNotifier with WidgetsBindingObserver {
  static final AppLockService instance = AppLockService._();
  AppLockService._();

  static const relockAfter = Duration(minutes: 2);
  static const maxAttempts = 5;
  static const _iterations = 60000;

  static const _kHash = 'app_pin_hash';
  static const _kSalt = 'app_pin_salt';
  static const _kFailures = 'app_pin_failures';

  bool _hasPin = false;
  bool _locked = false;
  int _failures = 0;
  DateTime? _backgroundSince;
  bool _observing = false;

  /// A PIN is set on this phone.
  bool get hasPin => _hasPin;

  /// The PIN screen must be shown before the shop.
  bool get locked => _hasPin && _locked;

  int get attemptsLeft => maxAttempts - _failures;

  Future<void> init() async {
    _hasPin = await SecureStore.read(_kHash) != null;
    _failures = int.tryParse(await SecureStore.read(_kFailures) ?? '') ?? 0;
    _locked = _hasPin;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _backgroundSince ??= DateTime.now();
      case AppLifecycleState.resumed:
        final since = _backgroundSince;
        _backgroundSince = null;
        if (_hasPin && since != null && DateTime.now().difference(since) > relockAfter) {
          _locked = true;
          notifyListeners();
        }
      default:
        break;
    }
  }

  /// Why [pin] can't be used, or null if it's acceptable.
  static String? validatePin(String? pin) {
    final p = pin ?? '';
    if (!RegExp(r'^\d{4,6}$').hasMatch(p)) return 'Use 4 to 6 digits';
    if (RegExp(r'^(\d)\1+$').hasMatch(p)) return 'Don\'t repeat one digit';
    const up = '01234567890', down = '09876543210';
    if (up.contains(p) || down.contains(p)) return 'Don\'t use a sequence like 1234';
    return null;
  }

  /// Set (or replace) the PIN and unlock.
  Future<bool> setPin(String pin) async {
    final rnd = Random.secure();
    final salt = Uint8List.fromList(List.generate(16, (_) => rnd.nextInt(256)));
    final hash = await compute(_hashPin, _PinInput(pin, salt));
    final ok = await SecureStore.write(_kSalt, base64Encode(salt)) &&
        await SecureStore.write(_kHash, base64Encode(hash)) &&
        await SecureStore.write(_kFailures, '0');
    if (!ok) return false;
    _hasPin = true;
    _locked = false;
    _failures = 0;
    notifyListeners();
    return true;
  }

  /// Check [pin]. Returns true when unlocked, false when wrong, and null when
  /// too many wrong PINs signed the shop out.
  Future<bool?> unlock(String pin) async {
    final hashB64 = await SecureStore.read(_kHash);
    final saltB64 = await SecureStore.read(_kSalt);
    if (hashB64 == null || saltB64 == null) {
      // The PIN data is gone (e.g. secure storage reset): sign in again.
      await ShopAuthService.instance.handleSessionEnded('Please log in again.');
      return null;
    }
    final hash = await compute(_hashPin, _PinInput(pin, base64Decode(saltB64)));
    if (_equal(hash, base64Decode(hashB64))) {
      _failures = 0;
      _locked = false;
      await SecureStore.write(_kFailures, '0');
      notifyListeners();
      return true;
    }
    _failures++;
    await SecureStore.write(_kFailures, '$_failures');
    if (_failures >= maxAttempts) {
      await ShopAuthService.instance.handleSessionEnded(
          'Too many wrong PINs. Log in with your password to continue.');
      return null;
    }
    notifyListeners();
    return false;
  }

  /// Forget the PIN (sign-out, or the owner chose not to stay signed in).
  Future<void> clear() async {
    await SecureStore.write(_kHash, null);
    await SecureStore.write(_kSalt, null);
    await SecureStore.write(_kFailures, null);
    _hasPin = false;
    _locked = false;
    _failures = 0;
    notifyListeners();
  }

  static bool _equal(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }

  static Uint8List _hashPin(_PinInput input) => pbkdf2Sha256(utf8.encode(input.pin), input.salt, _iterations);

  /// PBKDF2-HMAC-SHA256 with a 32-byte output (RFC 8018).
  @visibleForTesting
  static Uint8List pbkdf2Sha256(List<int> password, List<int> salt, int iterations) {
    final hmac = Hmac(sha256, password);
    var u = hmac.convert([...salt, 0, 0, 0, 1]).bytes;
    final out = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmac.convert(u).bytes;
      for (var j = 0; j < out.length; j++) {
        out[j] ^= u[j];
      }
    }
    return out;
  }
}

class _PinInput {
  final String pin;
  final List<int> salt;
  const _PinInput(this.pin, this.salt);
}
