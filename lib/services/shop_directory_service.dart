import 'dart:math';
import 'package:flutter/foundation.dart';
import '../config/supabase_config.dart';
import '../models/shop.dart';
import 'database_helper.dart';

/// Shares a shop's **administrative details only** (name, owner, contact,
/// location, currency, branch count, registration date) with the admin's
/// directory in Supabase.
///
/// Sales, stock, prices, customers, debts and expenses never leave the phone.
///
/// A shop joins the directory the first time someone logs into it on the
/// phone (so the demo shop seeded on fresh installs isn't published).
class ShopDirectoryService {
  static final ShopDirectoryService instance = ShopDirectoryService._();
  ShopDirectoryService._();

  static const _table = 'shop_cloud_ids';
  bool _tableReady = false;

  /// Last payload sent per shop this session, to avoid redundant uploads.
  final Map<int, String> _lastSent = {};

  Future<void> _ensureTable() async {
    if (_tableReady) return;
    final db = await DatabaseHelper.instance.database;
    await db.execute('''
      CREATE TABLE IF NOT EXISTS $_table (
        shop_id INTEGER PRIMARY KEY,
        cloud_id TEXT NOT NULL
      )
    ''');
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

  /// Directory id for [shop] (branches resolve to their main shop), or null
  /// if the shop hasn't joined the directory yet.
  Future<String?> cloudIdFor(Shop? shop) async {
    if (shop == null) return null;
    final mainId = shop.isBranch ? shop.parentId : shop.id;
    if (mainId == null) return null;
    return _getCloudId(mainId);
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
    };
    final signature = params.toString();
    if (_lastSent[shop.id!] == signature) return;

    await SupabaseConfig.client
        .rpc('register_shop', params: params)
        .timeout(const Duration(seconds: 8));
    _lastSent[shop.id!] = signature;
  }

  /// Refresh every registered shop's details (and remove shops that were
  /// deleted on this phone). Called periodically by the background sync.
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
        } else {
          await _push(shop, cloudId);
        }
      }
    } catch (e) {
      debugPrint('Shop directory sync skipped: $e');
    }
  }
}
