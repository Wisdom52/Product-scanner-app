import 'dart:async';
import 'package:flutter/foundation.dart';
import '../config/app_info.dart';
import '../config/supabase_config.dart';
import '../models/shop.dart';
import 'app_mode_service.dart';
import 'database_helper.dart';
import 'insights_service.dart';
import 'shop_directory_service.dart';

/// Shop-owner accounts: sign up and sign in with a **phone number and
/// password**, checked by the Supabase database (passwords are stored there
/// only as bcrypt hashes — see supabase/schema.sql, "Shop accounts").
///
/// A successful sign-in returns a session token. It is kept on the phone (when
/// "Keep me logged in" is ticked) so the shop reopens without internet, and is
/// checked against the server whenever the phone is online: signing out,
/// changing the password elsewhere, or an admin suspension takes effect there.
class ShopAuthService extends ChangeNotifier {
  static final ShopAuthService instance = ShopAuthService._();
  ShopAuthService._();

  static const _kToken = 'shop_session_token';
  static const _kCloudId = 'shop_session_cloud_id';
  static const _timeout = Duration(seconds: 12);

  String? _token;
  String? _cloudShopId;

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

      _token = await DatabaseHelper.instance.getSetting(_kToken);
      _cloudShopId = await DatabaseHelper.instance.getSetting(_kCloudId);
      if (_token == null || _cloudShopId == null) {
        _token = _cloudShopId = null;
        return;
      }
      final localId = await ShopDirectoryService.instance.localShopIdForCloud(_cloudShopId!);
      final shop = localId == null ? null : await DatabaseHelper.instance.getShopById(localId);
      if (shop == null) {
        await _clearSession();
        return;
      }
      AppModeService.instance.loginAsShop(shop);
      unawaited(_verifySession());
    } catch (e) {
      debugPrint('Shop session restore skipped: $e');
    }
  }

  Future<void> _verifySession() async {
    final token = _token;
    if (!SupabaseConfig.isReady || token == null) return;
    try {
      final res = await SupabaseConfig.client
          .rpc('shop_session', params: {'p_token': token})
          .timeout(_timeout);
      if (res is! Map || _token != token) return;
      if (res['success'] == true && res['shop'] is Map) {
        final shop = Map<String, dynamic>.from(res['shop'] as Map);
        await InsightsService.instance.applyAccount(shop);
        final localId = await ShopDirectoryService.instance.localShopIdForCloud(shop['id'] as String);
        if (localId != null) {
          await ShopDirectoryService.instance.recordStatus(
              localId, shop['status'] as String? ?? 'unverified', shop['reason'] as String? ?? '');
        }
      } else if (res['success'] == false) {
        await handleSessionEnded(res['error'] as String?);
      }
    } catch (e) {
      debugPrint('Shop session check skipped (offline?): $e');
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
      }).timeout(_timeout);
      return await _startSession(res, keepSignedIn: keepSignedIn);
    } catch (e) {
      debugPrint('Shop sign-in failed: $e');
      return _unreachable;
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
      }).timeout(_timeout);
      return await _startSession(res, keepSignedIn: true);
    } catch (e) {
      debugPrint('Shop sign-up failed: $e');
      return _unreachable;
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
    if (keepSignedIn) {
      await DatabaseHelper.instance.setSetting(_kToken, _token);
      await DatabaseHelper.instance.setSetting(_kCloudId, _cloudShopId);
    } else {
      await DatabaseHelper.instance.setSetting(_kToken, null);
      await DatabaseHelper.instance.setSetting(_kCloudId, null);
    }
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
      if (res is Map && res['success'] == true) return null;
      return (res is Map ? res['error'] as String? : null) ?? 'Could not change the password.';
    } catch (e) {
      return _unreachable;
    }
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
      return _unreachable;
    }
  }

  Future<void> _clearSession() async {
    _token = null;
    _cloudShopId = null;
    await DatabaseHelper.instance.setSetting(_kToken, null);
    await DatabaseHelper.instance.setSetting(_kCloudId, null);
    await InsightsService.instance.clearLocal();
  }

  static const _noServer =
      'The StockPulse server is not configured in this build, so you can\'t sign in yet.';
  static const _unreachable =
      'Couldn\'t reach StockPulse. Check your internet connection and try again.';
}
