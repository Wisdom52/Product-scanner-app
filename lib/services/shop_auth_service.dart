import 'dart:async';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import '../config/app_info.dart';
import '../config/supabase_config.dart';
import '../models/shop.dart';
import 'app_lock_service.dart';
import 'app_mode_service.dart';
import 'database_helper.dart';
import 'insights_service.dart';
import 'secure_store.dart';
import 'shop_directory_service.dart';

/// A phone signed in to the shop's account (see [ShopAuthService.listSessions]).
class ShopSession {
  final String id;
  final String device;
  final DateTime? createdAt;
  final DateTime? lastUsedAt;
  final bool current;
  const ShopSession({required this.id, required this.device, this.createdAt, this.lastUsedAt, this.current = false});

  factory ShopSession.fromMap(Map<String, dynamic> m) => ShopSession(
        id: m['id'] as String? ?? '',
        device: (m['device'] as String?)?.trim().isNotEmpty == true ? m['device'] as String : 'Unknown device',
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal(),
        lastUsedAt: DateTime.tryParse(m['last_used_at'] as String? ?? '')?.toLocal(),
        current: m['current'] == true,
      );
}

/// Shop-owner accounts: sign up and sign in with a **phone number and
/// password**, checked by the Supabase database (passwords are stored there
/// only as bcrypt hashes — see supabase/schema.sql, "Shop accounts").
///
/// A successful sign-in returns a session token. It is kept in the phone's
/// secure storage (when "Keep me logged in" is ticked, together with an app
/// PIN — see [AppLockService]) so the shop reopens without internet, and is
/// checked against the server whenever the phone is online: signing out,
/// changing the password elsewhere, or an admin suspension takes effect there.
/// A shop that hasn't been checked for [offlineLimit] only reopens online.
class ShopAuthService extends ChangeNotifier {
  static final ShopAuthService instance = ShopAuthService._();
  ShopAuthService._();

  static const _kToken = 'shop_session_token';
  static const _kCloudId = 'shop_session_cloud_id';
  static const _kVerifiedAt = 'shop_session_verified_at';
  static const _timeout = Duration(seconds: 12);

  /// How long the shop may stay open on this phone without the server
  /// confirming the account (suspension, password change, sign-out
  /// elsewhere only take effect once it does).
  static const offlineLimit = Duration(days: 14);

  String? _token;
  String? _cloudShopId;
  bool _keptSignedIn = false;
  bool _mustChangePassword = false;

  /// The session is saved on this phone (so an app PIN is required).
  bool get keptSignedIn => _keptSignedIn;

  /// Support reset the password: the owner must choose a new one first.
  bool get mustChangePassword => _mustChangePassword;

  /// Session token of the signed-in shop (null when signed out).
  String? get sessionToken => _token;

  /// Online account id of the signed-in shop.
  String? get cloudShopId => _cloudShopId;

  /// Why the owner was signed out automatically (shown on the login screen).
  String? signedOutReason;

  /// Reopen the shop saved on this phone, if any. Works offline; the session
  /// is verified in the background once the server can be reached.
  Future<void> init() async {
    try {
      await DatabaseHelper.instance.removeSeededDemoShop();
      await DatabaseHelper.instance.removeSeededSampleProducts();
      await AppModeService.instance.refreshShops();

      await _migrateFromPlainSettings();
      await AppLockService.instance.init();

      _token = await SecureStore.read(_kToken);
      _cloudShopId = await SecureStore.read(_kCloudId);
      if (_token == null || _cloudShopId == null) {
        _token = _cloudShopId = null;
        await AppLockService.instance.clear();
        return;
      }
      _keptSignedIn = true;
      final localId = await ShopDirectoryService.instance.localShopIdForCloud(_cloudShopId!);
      final shop = localId == null ? null : await DatabaseHelper.instance.getShopById(localId);
      if (shop == null) {
        await _clearSession();
        return;
      }

      final verifiedAt = DateTime.tryParse(await SecureStore.read(_kVerifiedAt) ?? '');
      final stale = verifiedAt == null || DateTime.now().difference(verifiedAt) > offlineLimit;
      if (stale) {
        // Too long without the server confirming the account: only reopen
        // once it does.
        final result = await _verifySession();
        if (result == _Check.ended) return;
        if (result == _Check.offline) {
          _token = _cloudShopId = null;
          _keptSignedIn = false;
          signedOutReason = 'Connect to the internet to reopen your shop. For your security, '
              'StockPulse checks your account at least every ${offlineLimit.inDays} days.';
          return;
        }
        AppModeService.instance.loginAsShop(shop);
      } else {
        AppModeService.instance.loginAsShop(shop);
        unawaited(_verifySession());
      }
    } catch (e) {
      debugPrint('Shop session restore skipped: $e');
    }
  }

  /// Older versions kept the token in the app's database: move it to
  /// secure storage.
  Future<void> _migrateFromPlainSettings() async {
    final db = DatabaseHelper.instance;
    final oldToken = await db.getSetting(_kToken);
    final oldCloud = await db.getSetting(_kCloudId);
    if (oldToken != null && oldCloud != null && await SecureStore.read(_kToken) == null) {
      await SecureStore.write(_kToken, oldToken);
      await SecureStore.write(_kCloudId, oldCloud);
    }
    if (oldToken != null || oldCloud != null) {
      await db.setSetting(_kToken, null);
      await db.setSetting(_kCloudId, null);
    }
  }

  /// A short label for this phone in the owner's "Signed-in devices" list.
  static String get deviceLabel {
    if (kIsWeb) return 'Web browser';
    try {
      final os = Platform.operatingSystem;
      final name = '${os[0].toUpperCase()}${os.substring(1)}';
      return '$name phone · StockPulse ${AppInfo.version}';
    } catch (_) {
      return 'Phone · StockPulse ${AppInfo.version}';
    }
  }

  Future<_Check> _verifySession() async {
    final token = _token;
    if (!SupabaseConfig.isReady || token == null) return _Check.offline;
    try {
      final res = await SupabaseConfig.client
          .rpc('shop_session', params: {'p_token': token})
          .timeout(_timeout);
      if (res is! Map || _token != token) return _Check.offline;
      if (res['success'] == true && res['shop'] is Map) {
        final shop = Map<String, dynamic>.from(res['shop'] as Map);
        if (_keptSignedIn) await SecureStore.write(_kVerifiedAt, DateTime.now().toIso8601String());
        _setMustChange(shop);
        await InsightsService.instance.applyAccount(shop);
        final localId = await ShopDirectoryService.instance.localShopIdForCloud(shop['id'] as String);
        if (localId != null) {
          await ShopDirectoryService.instance.recordStatus(
              localId, shop['status'] as String? ?? 'unverified', shop['reason'] as String? ?? '');
        }
        return _Check.ok;
      } else if (res['success'] == false) {
        await handleSessionEnded(res['error'] as String?);
        return _Check.ended;
      }
    } catch (e) {
      debugPrint('Shop session check skipped (offline?): $e');
    }
    return _Check.offline;
  }

  void _setMustChange(Map<String, dynamic> shop) {
    final v = shop['must_change_password'] == true;
    if (v != _mustChangePassword) {
      _mustChangePassword = v;
      notifyListeners();
    }
  }

  /// Sign in. Returns an error message, or null on success.
  Future<String?> signIn({
    required String phone,
    required String password,
    bool keepSignedIn = true,
  }) async {
    if (!SupabaseConfig.isReady) return _noServer;
    try {
      final res = await SupabaseConfig.client.rpc('shop_sign_in', params: {
        'p_phone': phone.trim(),
        'p_password': password,
        'p_device': deviceLabel,
      }).timeout(_timeout);
      return await _startSession(res, keepSignedIn: keepSignedIn);
    } catch (e) {
      debugPrint('Shop sign-in failed: $e');
      return networkErrorMessage(e);
    }
  }

  /// Open a new shop account and sign in to it. Returns an error message, or
  /// null on success.
  Future<String?> signUp({
    required String phone,
    required String password,
    required String shopName,
    required String ownerName,
    String location = '',
    String currency = 'KES',
  }) async {
    if (!SupabaseConfig.isReady) return _noServer;
    try {
      final res = await SupabaseConfig.client.rpc('shop_sign_up', params: {
        'p_phone': phone.trim(),
        'p_password': password,
        'p_name': shopName.trim(),
        'p_owner_name': ownerName.trim(),
        'p_location': location.trim(),
        'p_currency': currency,
        'p_app_version': AppInfo.version,
        'p_device': deviceLabel,
      }).timeout(_timeout);
      return await _startSession(res, keepSignedIn: true);
    } catch (e) {
      debugPrint('Shop sign-up failed: $e');
      return networkErrorMessage(e);
    }
  }

  Future<String?> _startSession(dynamic res, {required bool keepSignedIn}) async {
    if (res is! Map) return 'Unexpected response from the server. Please try again.';
    if (res['success'] != true) return res['error'] as String? ?? 'Sign-in failed. Please try again.';
    final token = res['token'] as String?;
    final cloud = res['shop'];
    if (token == null || cloud is! Map) return 'Unexpected response from the server. Please try again.';

    final shop = await _openLocalShop(Map<String, dynamic>.from(cloud));
    _token = token;
    _cloudShopId = cloud['id'] as String;
    signedOutReason = null;
    _mustChangePassword = cloud['must_change_password'] == true;
    // A new sign-in starts without a PIN; one is set before the shop opens
    // when the session is kept on the phone.
    await AppLockService.instance.clear();
    _keptSignedIn = keepSignedIn &&
        await SecureStore.write(_kToken, _token) &&
        await SecureStore.write(_kCloudId, _cloudShopId) &&
        await SecureStore.write(_kVerifiedAt, DateTime.now().toIso8601String());
    if (!_keptSignedIn) await _forgetSaved();
    AppModeService.instance.loginAsShop(shop);
    notifyListeners();
    return null;
  }

  /// The local shop for an online account: the one already on this phone, or
  /// a new one created from the account's details (first sign-in here).
  /// Stock, sales and other records stay on the phone that made them.
  Future<Shop> _openLocalShop(Map<String, dynamic> cloud) async {
    final cloudId = cloud['id'] as String;
    final dir = ShopDirectoryService.instance;
    final localId = await dir.localShopIdForCloud(cloudId);
    Shop? shop = localId == null ? null : await DatabaseHelper.instance.getShopById(localId);
    if (shop == null) {
      final created = Shop(
        name: (cloud['name'] as String?)?.trim().isNotEmpty == true ? cloud['name'] as String : 'My Shop',
        ownerName: cloud['owner_name'] as String? ?? '',
        phone: cloud['phone'] as String? ?? '',
        location: cloud['location'] as String? ?? '',
        currency: cloud['currency'] as String? ?? 'KES',
        createdAt: DateTime.tryParse(cloud['registered_at'] as String? ?? '')?.toLocal(),
      );
      final id = await DatabaseHelper.instance.insertShop(created);
      shop = created.copyWith(id: id);
      await dir.linkLocalShop(id, cloudId);
    }
    await InsightsService.instance.applyAccount(cloud);
    await dir.recordStatus(shop.id!, cloud['status'] as String? ?? 'unverified', cloud['reason'] as String? ?? '');
    await AppModeService.instance.refreshShops();
    return shop;
  }

  /// Sign out on this phone (the shop's data stays on the phone for the next
  /// sign-in).
  Future<void> signOut() async {
    final token = _token;
    await _clearSession();
    AppModeService.instance.signOut();
    notifyListeners();
    if (token != null && SupabaseConfig.isReady) {
      try {
        await SupabaseConfig.client
            .rpc('shop_sign_out', params: {'p_token': token})
            .timeout(const Duration(seconds: 6));
      } catch (_) {} // offline: the server session lapses on its own
    }
  }

  /// The server no longer accepts this phone's session.
  Future<void> handleSessionEnded(String? reason) async {
    if (_token == null) return;
    signedOutReason = reason ?? 'Your session has ended. Please log in again.';
    await _clearSession();
    AppModeService.instance.signOut();
    notifyListeners();
  }

  /// Change the account password (signs out the shop's other devices).
  /// Returns an error message, or null on success.
  Future<String?> changePassword(String current, String newPassword) async {
    final token = _token;
    if (token == null) return 'You are not signed in.';
    if (!SupabaseConfig.isReady) return _noServer;
    try {
      final res = await SupabaseConfig.client.rpc('shop_change_password', params: {
        'p_token': token,
        'p_current': current,
        'p_new': newPassword,
      }).timeout(_timeout);
      if (res is Map && res['success'] == true) {
        _mustChangePassword = false;
        notifyListeners();
        return null;
      }
      final error = (res is Map ? res['error'] as String? : null) ?? 'Could not change the password.';
      if (res is Map && res['signed_out'] == true) await handleSessionEnded(error);
      return error;
    } catch (e) {
      return networkErrorMessage(e);
    }
  }

  /// The phones signed in to this shop's account. Throws a message string on
  /// failure.
  Future<List<ShopSession>> listSessions() async {
    final res = await _call('shop_list_sessions', {});
    return [
      for (final m in (res['sessions'] as List? ?? const []))
        ShopSession.fromMap(Map<String, dynamic>.from(m as Map)),
    ];
  }

  /// Sign out one device ([id] from [listSessions]) or, when null, every
  /// device except this one. Returns how many were signed out. Throws a
  /// message string on failure.
  Future<int> endSessions([String? id]) async {
    final res = await _call('shop_end_sessions', {'p_id': id});
    return res['ended'] as int? ?? 0;
  }

  Future<Map> _call(String fn, Map<String, dynamic> params) async {
    final token = _token;
    if (token == null) throw 'You are not signed in.';
    if (!SupabaseConfig.isReady) throw _noServer;
    dynamic res;
    try {
      res = await SupabaseConfig.client.rpc(fn, params: {'p_token': token, ...params}).timeout(_timeout);
    } catch (e) {
      debugPrint('$fn failed: $e');
      throw networkErrorMessage(e);
    }
    if (res is! Map) throw 'Unexpected response from the server. Please try again.';
    if (res['success'] != true) {
      final error = res['error'] as String? ?? 'Something went wrong. Please try again.';
      if (res['signed_out'] == true) await handleSessionEnded(error);
      throw error;
    }
    return res;
  }

  /// Stop remembering the session on this phone (the shop stays open until
  /// the app is closed or the owner signs out).
  Future<void> forgetSavedSession() async {
    await _forgetSaved();
    await AppLockService.instance.clear();
    _keptSignedIn = false;
    notifyListeners();
  }

  Future<void> _forgetSaved() async {
    await SecureStore.write(_kToken, null);
    await SecureStore.write(_kCloudId, null);
    await SecureStore.write(_kVerifiedAt, null);
  }

  /// Close the signed-in shop's online account (used when the owner deletes
  /// the shop). Needs internet. Returns an error message, or null on success.
  Future<String?> closeAccount() async {
    final token = _token;
    if (token == null) return 'You are not signed in.';
    if (!SupabaseConfig.isReady) return _noServer;
    try {
      await SupabaseConfig.client
          .rpc('deregister_shop', params: {'p_token': token})
          .timeout(_timeout);
      final localId = _cloudShopId == null
          ? null
          : await ShopDirectoryService.instance.localShopIdForCloud(_cloudShopId!);
      if (localId != null) await ShopDirectoryService.instance.unlinkLocalShop(localId);
      await _clearSession();
      notifyListeners();
      return null;
    } catch (e) {
      return networkErrorMessage(e);
    }
  }

  Future<void> _clearSession() async {
    _token = null;
    _cloudShopId = null;
    _keptSignedIn = false;
    _mustChangePassword = false;
    await _forgetSaved();
    await AppLockService.instance.clear();
    await InsightsService.instance.clearLocal();
  }

  static const _noServer =
      'The StockPulse server is not configured in this build, so you can\'t sign in yet.';
  static const _unreachable =
      'Couldn\'t reach StockPulse. Check your internet connection and try again.';
  static const _serverError =
      'StockPulse\'s server couldn\'t complete this request. Please try again later, '
      'or contact StockPulse support if it keeps happening.';

  /// The message for a failed server call. A server-side error (the server
  /// was reached but rejected the call, e.g. its database is out of date) is
  /// not reported as a connection problem.
  static String networkErrorMessage(Object e) =>
      e is PostgrestException ? _serverError : _unreachable;
}

enum _Check { ok, ended, offline }
