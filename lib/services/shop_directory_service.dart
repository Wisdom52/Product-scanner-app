import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../config/app_info.dart';
import '../config/supabase_config.dart';
import '../models/shop.dart';
import 'database_helper.dart';

/// Account status the administrator set for a shop.
class ShopAccountStatus {
  /// unverified, verified, suspended or deactivated.
  final String status;
  final String reason;
  const ShopAccountStatus(this.status, this.reason);

  bool get isBlocked => status == 'suspended' || status == 'deactivated';
}

/// Shares a shop's **administrative details only** (name, owner, contact,
/// location, currency, branches, registration date, app version) with the
/// admin's directory in Supabase, and receives the account status the admin
/// set (e.g. suspended).
///
/// Sales, stock, prices, customers, debts and expenses never leave the phone.
///
/// A shop joins the directory the first time someone logs into it on the
/// phone (so the demo shop seeded on fresh installs isn't published).
class ShopDirectoryService extends ChangeNotifier {
  static final ShopDirectoryService instance = ShopDirectoryService._();
  ShopDirectoryService._();

  static const _table = 'shop_cloud_ids';
  bool _tableReady = false;

  /// Last payload sent per shop this session, to avoid redundant uploads.
  final Map<int, String> _lastSent = {};

  /// Account status per local main-shop id (also kept in SQLite so a
  /// suspension notice survives restarts while offline).
  final Map<int, ShopAccountStatus> _status = {};

  Future<void> _ensureTable() async {
    if (_tableReady) return;
    final db = await DatabaseHelper.instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_table (
        shop_id INTEGER PRIMARY KEY,
        cloud_id TEXT NOT NULL
      )
    ''');
    try {
      await db.execute('ALTER TABLE $_table ADD COLUMN account_status TEXT');
    } catch (_) {}
    try {
      await db.execute('ALTER TABLE $_table ADD COLUMN status_reason TEXT');
    } catch (_) {}
    final rows = await db.query(_table);
    for (final r in rows) {
      final s = r['account_status'] as String?;
      if (s != null) _status[r['shop_id'] as int] = ShopAccountStatus(s, r['status_reason'] as String? ?? '');
    }
    _tableReady = true;
  }

  static String _newUuid() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variant
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  Future<String?> _getCloudId(int shopId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(_table, where: 'shop_id = ?', whereArgs: [shopId], limit: 1);
    return rows.isEmpty ? null : rows.first['cloud_id'] as String;
  }

  Future<String> _getOrCreateCloudId(int shopId) async {
    final existing = await _getCloudId(shopId);
    if (existing != null) return existing;
    final id = _newUuid();
    final db = await DatabaseHelper.instance.database;
    await db.insert(_table, {'shop_id': shopId, 'cloud_id': id});
    return id;
  }

  static int? _mainId(Shop? shop) => shop == null ? null : (shop.isBranch ? shop.parentId : shop.id);

  /// Directory id for [shop] (branches resolve to their main shop), or null
  /// if the shop hasn't joined the directory yet.
  Future<String?> cloudIdFor(Shop? shop) async {
    final mainId = _mainId(shop);
    if (mainId == null) return null;
    return _getCloudId(mainId);
  }

  /// Last known account status for [shop] (or its main shop).
  ShopAccountStatus? statusFor(Shop? shop) {
    final mainId = _mainId(shop);
    return mainId == null ? null : _status[mainId];
  }

  /// Loads saved statuses; call once at start-up.
  Future<void> init() async {
    try {
      await _ensureTable();
      notifyListeners();
    } catch (e) {
      debugPrint('Shop directory init skipped: $e');
    }
  }

  /// Add/update [mainShop] in the admin directory. Best effort: silently
  /// does nothing when offline.
  Future<void> ensureRegistered(Shop mainShop) async {
    if (!SupabaseConfig.isReady || mainShop.id == null || mainShop.isBranch) return;
    try {
      final cloudId = await _getOrCreateCloudId(mainShop.id!);
      await _push(mainShop, cloudId);
    } catch (e) {
      debugPrint('Shop directory registration skipped: $e');
    }
  }

  Future<void> _push(Shop shop, String cloudId) async {
    final branches = await DatabaseHelper.instance.getBranches(shop.id!);
    final params = {
      'p_id': cloudId,
      'p_name': shop.name,
      'p_owner_name': shop.ownerName,
      'p_phone': shop.phone,
      'p_location': shop.location,
      'p_currency': shop.currency,
      'p_branch_count': branches.length,
      'p_registered_at': shop.createdAt.toUtc().toIso8601String(),
      'p_app_version': AppInfo.version,
      'p_branch_names': [for (final b in branches) b.name],
      'p_password': '',
    };
    final signature = params.toString();
    // Re-send at least every sync cycle once per session for fresh status,
    // but skip identical payloads within the same session.
    if (_lastSent[shop.id!] == signature && _status.containsKey(shop.id!)) return;

    final result = await SupabaseConfig.client
        .rpc('register_shop', params: params)
        .timeout(const Duration(seconds: 8));
    _lastSent[shop.id!] = signature;
    if (result is Map) {
      await _saveStatus(shop.id!, ShopAccountStatus(
        result['status'] as String? ?? 'unverified',
        result['reason'] as String? ?? '',
      ));
    }
  }

  Future<void> _saveStatus(int shopId, ShopAccountStatus status) async {
    final old = _status[shopId];
    _status[shopId] = status;
    final db = await DatabaseHelper.instance.database;
    await db.update(
      _table,
      {'account_status': status.status, 'status_reason': status.reason},
      where: 'shop_id = ?',
      whereArgs: [shopId],
    );
    if (old?.status != status.status || old?.reason != status.reason) notifyListeners();
  }

  /// Refresh every registered shop's details and account status (and remove
  /// shops that were deleted on this phone). Called by the background sync.
  Future<void> syncAll() async {
    if (!SupabaseConfig.isReady) return;
    try {
      await _ensureTable();
      final db = await DatabaseHelper.instance.database;
      final rows = await db.query(_table);
      for (final row in rows) {
        final shopId = row['shop_id'] as int;
        final cloudId = row['cloud_id'] as String;
        final shop = await DatabaseHelper.instance.getShopById(shopId);
        if (shop == null) {
          await SupabaseConfig.client
              .rpc('deregister_shop', params: {'p_id': cloudId})
              .timeout(const Duration(seconds: 8));
          await db.delete(_table, where: 'shop_id = ?', whereArgs: [shopId]);
          _lastSent.remove(shopId);
          _status.remove(shopId);
        } else {
          _lastSent.remove(shopId); // always refresh: picks up status changes
          await _push(shop, cloudId);
        }
      }
    } catch (e) {
      debugPrint('Shop directory sync skipped: $e');
    }
  }

  /// Register a new shop account online with Supabase.
  /// Authentication and registration happen on Supabase database.
  Future<Map<String, dynamic>> registerOnline({
    required String name,
    required String ownerName,
    required String phone,
    required String location,
    required String currency,
    required String password,
  }) async {
    if (!SupabaseConfig.isReady) {
      return {
        'success': false,
        'error': 'Online database is not configured. Connect to the internet to register your shop.',
      };
    }
    try {
      final cloudId = _newUuid();
      final res = await SupabaseConfig.client.rpc('register_shop', params: {
        'p_id': cloudId,
        'p_name': name.trim(),
        'p_owner_name': ownerName.trim(),
        'p_phone': phone.trim(),
        'p_location': location.trim(),
        'p_currency': currency.trim(),
        'p_branch_count': 0,
        'p_app_version': AppInfo.version,
        'p_branch_names': <String>[],
        'p_password': password.trim(),
      }).timeout(const Duration(seconds: 10));

      if (res is Map) {
        final map = Map<String, dynamic>.from(res);
        if (map['success'] == false) {
          return map;
        }
        map['cloud_id'] = cloudId;
        return {'success': true, 'shop': map, 'cloud_id': cloudId};
      }
      return {'success': false, 'error': 'Invalid response from server.'};
    } catch (e) {
      return {'success': false, 'error': 'Could not reach server: $e'};
    }
  }

  /// Authenticate a shop account online against Supabase.
  /// If successful, returns `{'success': true, 'shop': Map}`.
  Future<Map<String, dynamic>> loginOnline({
    required String name,
    required String phone,
    required String password,
  }) async {
    if (!SupabaseConfig.isReady) {
      return {
        'success': false,
        'error': 'Online database is not configured. Please connect to the internet to log in.',
      };
    }
    try {
      final res = await SupabaseConfig.client.rpc('shop_login', params: {
        'p_name': name.trim(),
        'p_phone': phone.trim(),
        'p_password': password,
      }).timeout(const Duration(seconds: 10));

      if (res is Map) {
        return Map<String, dynamic>.from(res);
      }
      return {'success': false, 'error': 'Invalid response from server'};
    } catch (e) {
      return {'success': false, 'error': 'Could not reach server. Check your internet connection.'};
    }
  }

  /// Store cloud ID mapping for a local shop
  Future<void> associateCloudId(int localShopId, String cloudId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    await db.insert(
      _table,
      {'shop_id': localShopId, 'cloud_id': cloudId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }
}
