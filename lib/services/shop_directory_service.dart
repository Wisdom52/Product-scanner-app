import 'package:flutter/foundation.dart';
import 'package:sqflite/sqflite.dart';
import '../config/app_info.dart';
import '../config/supabase_config.dart';
import '../models/shop.dart';
import 'database_helper.dart';
import 'shop_auth_service.dart';

/// Account status the administrator set for a shop.
class ShopAccountStatus {
  /// unverified, verified, suspended or deactivated.
  final String status;
  final String reason;
  const ShopAccountStatus(this.status, this.reason);

  bool get isBlocked => status == 'suspended' || status == 'deactivated';
}

/// Links shops on this phone to their online accounts, shares a shop's
/// **administrative details only** (name, owner, location, currency,
/// branches, app version) with the admin's directory in Supabase, and
/// receives the account status the admin set (e.g. suspended).
///
/// Sales, stock, prices, customers, debts and expenses never leave the phone.
///
/// Every update is made with the signed-in owner's session token (see
/// [ShopAuthService]), so a phone can only change its own shop.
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

  Future<String?> _getCloudId(int shopId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(_table, where: 'shop_id = ?', whereArgs: [shopId], limit: 1);
    return rows.isEmpty ? null : rows.first['cloud_id'] as String;
  }

  static int? _mainId(Shop? shop) => shop == null ? null : (shop.isBranch ? shop.parentId : shop.id);

  /// Online account id for [shop] (branches resolve to their main shop), or
  /// null if the shop isn't linked to an account.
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

  /// Link the local (SQLite) shop [localShopId] to the online account [cloudId].
  Future<void> linkLocalShop(int localShopId, String cloudId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    // An online account maps to one local shop on this phone.
    await db.delete(_table, where: 'cloud_id = ? AND shop_id != ?', whereArgs: [cloudId, localShopId]);
    await db.insert(
      _table,
      {'shop_id': localShopId, 'cloud_id': cloudId},
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  /// Local shop linked to the online account [cloudId], if any.
  Future<int?> localShopIdForCloud(String cloudId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    final rows = await db.query(_table, where: 'cloud_id = ?', whereArgs: [cloudId], limit: 1);
    return rows.isEmpty ? null : rows.first['shop_id'] as int;
  }

  /// Remove the link for a shop deleted on this phone.
  Future<void> unlinkLocalShop(int localShopId) async {
    await _ensureTable();
    final db = await DatabaseHelper.instance.database;
    await db.delete(_table, where: 'shop_id = ?', whereArgs: [localShopId]);
    _lastSent.remove(localShopId);
    _status.remove(localShopId);
  }

  /// Remember the account status reported by the server.
  Future<void> recordStatus(int localShopId, String status, String reason) async {
    await _ensureTable();
    await _saveStatus(localShopId, ShopAccountStatus(status, reason));
  }

  /// Send [mainShop]'s details to its online account. Best effort: silently
  /// does nothing when offline or when [mainShop] isn't the signed-in shop.
  Future<void> ensureRegistered(Shop mainShop) async {
    final token = ShopAuthService.instance.sessionToken;
    if (!SupabaseConfig.isReady || token == null || mainShop.id == null || mainShop.isBranch) return;
    try {
      final cloudId = await _getCloudId(mainShop.id!);
      if (cloudId == null || cloudId != ShopAuthService.instance.cloudShopId) return;
      await _push(mainShop, token);
    } catch (e) {
      debugPrint('Shop directory update skipped: $e');
    }
  }

  Future<void> _push(Shop shop, String token) async {
    final branches = await DatabaseHelper.instance.getBranches(shop.id!);
    final params = {
      'p_token': token,
      'p_name': shop.name,
      'p_owner_name': shop.ownerName,
      'p_location': shop.location,
      'p_currency': shop.currency,
      'p_branch_count': branches.length,
      'p_app_version': AppInfo.version,
      'p_branch_names': [for (final b in branches) b.name],
    };
    final signature = params.toString();
    // Skip identical payloads within the same app session.
    if (_lastSent[shop.id!] == signature && _status.containsKey(shop.id!)) return;

    final result = await SupabaseConfig.client
        .rpc('register_shop', params: params)
        .timeout(const Duration(seconds: 8));
    if (result is! Map) return;
    if (result['signed_out'] == true) {
      // The session was ended (password changed, or signed out elsewhere).
      await ShopAuthService.instance.handleSessionEnded(result['error'] as String?);
      return;
    }
    _lastSent[shop.id!] = signature;
    if (result['success'] == true) {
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

  /// Refresh the signed-in shop's details and account status. Called by the
  /// background sync.
  Future<void> syncAll() async {
    final token = ShopAuthService.instance.sessionToken;
    final cloudId = ShopAuthService.instance.cloudShopId;
    if (!SupabaseConfig.isReady || token == null || cloudId == null) return;
    try {
      final localId = await localShopIdForCloud(cloudId);
      if (localId == null) return;
      final shop = await DatabaseHelper.instance.getShopById(localId);
      if (shop == null) return;
      _lastSent.remove(localId); // always refresh: picks up status changes
      await _push(shop, token);
    } catch (e) {
      debugPrint('Shop directory sync skipped: $e');
    }
  }
}
