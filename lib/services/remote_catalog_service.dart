import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/product.dart';
import '../models/shop.dart';
import 'database_helper.dart';
import 'app_mode_service.dart';
import 'insights_service.dart';
import 'shop_auth_service.dart';
import 'shop_directory_service.dart';

/// Thrown when the online database cannot be reached (no internet, server
/// down, or Supabase not configured).
class OnlineUnavailableException implements Exception {
  final String message;
  const OnlineUnavailableException([this.message = 'No internet connection']);
  @override
  String toString() => message;
}

/// The administrator suspended or deactivated this shop's online services.
class ShopSuspendedException implements Exception {
  final String reason;
  const ShopSuspendedException([this.reason = '']);
  @override
  String toString() => reason.isEmpty
      ? 'Your shop\'s online services are suspended. Contact StockPulse support.'
      : 'Your shop\'s online services are suspended: $reason';
}

/// A request this shop sent and how the admin answered it.
class ShopRequestStatus {
  final int id;
  final String kind; // new / correction
  final String barcode;
  final String name;
  final String status; // pending / approved / rejected
  final String? rejectionReason;
  final String? resolution; // added / updated / corrected / linked
  final DateTime createdAt;
  final DateTime? reviewedAt;

  const ShopRequestStatus({
    required this.id,
    required this.kind,
    required this.barcode,
    required this.name,
    required this.status,
    this.rejectionReason,
    this.resolution,
    required this.createdAt,
    this.reviewedAt,
  });

  factory ShopRequestStatus.fromMap(Map<String, dynamic> m) => ShopRequestStatus(
        id: m['id'] as int,
        kind: m['kind'] as String? ?? 'new',
        barcode: m['barcode'] as String? ?? '',
        name: m['name'] as String? ?? '',
        status: m['status'] as String? ?? 'pending',
        rejectionReason: m['rejection_reason'] as String?,
        resolution: m['resolution'] as String?,
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
        reviewedAt: DateTime.tryParse(m['reviewed_at'] as String? ?? '')?.toLocal(),
      );
}

/// Result of submitting a product request to the admin.
enum RequestSubmitResult {
  /// Delivered to the admin's online database.
  sent,

  /// No connection — saved on the device and will be sent automatically.
  queuedOffline,
}

/// Shop-side access to the central (admin) online database.
///
/// Flow:
///  1. Scans are resolved from the local SQLite catalog (works offline).
///  2. On a miss, [lookupBarcode] pulls the product from the admin's online
///     catalog and the caller caches it in SQLite.
///  3. If it is not online either, [submitProductRequest] sends the shop's
///     product details to the admin; offline requests are queued in SQLite
///     and delivered later by [syncPendingRequests].
class RemoteCatalogService {
  static final RemoteCatalogService instance = RemoteCatalogService._();
  RemoteCatalogService._();

  static const Duration _timeout = Duration(seconds: 8);

  SupabaseClient _client() {
    if (!SupabaseConfig.isReady) {
      throw const OnlineUnavailableException('Online database is not configured');
    }
    return SupabaseConfig.client;
  }

  /// Look up a barcode in the admin's master catalog.
  /// Returns null if the product is not in the catalog.
  /// Throws [OnlineUnavailableException] if the catalog can't be reached.
  /// Throws [ShopSuspendedException] if the admin suspended this shop.
  Future<Product?> lookupBarcode(String barcode, {Shop? shop}) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;
    _throwIfBlocked(shop);
    final client = _client();

    try {
      Map<String, dynamic>? row;
      try {
        // Finds main and extra barcodes, and counts the lookup (found /
        // missed) for the admin's coverage report. No sales data is sent.
        final res = await client
            .rpc('lookup_product', params: {
              'p_token': ShopAuthService.instance.sessionToken,
              'p_barcode': clean,
            })
            .timeout(_timeout);
        row = res is Map ? res.cast<String, dynamic>() : null;
      } on PostgrestException catch (e) {
        if (e.message.contains('shop_blocked')) {
          throw ShopSuspendedException(ShopDirectoryService.instance.statusFor(shop)?.reason ?? '');
        }
        rethrow;
      }
      if (row == null) return null;

      // Strip the server id: the local SQLite catalog assigns its own.
      final p = Product.fromMap(row);
      return Product(
        barcode: p.barcode,
        name: p.name,
        brand: p.brand,
        category: p.category,
        unitSize: p.unitSize,
      );
    } on PostgrestException {
      rethrow;
    } on ShopSuspendedException {
      rethrow;
    } catch (_) {
      throw const OnlineUnavailableException();
    }
  }

  void _throwIfBlocked(Shop? shop) {
    final status = ShopDirectoryService.instance.statusFor(shop);
    if (status != null && status.isBlocked) throw ShopSuspendedException(status.reason);
  }

  /// Send a missing product to the admin for review. If the device is
  /// offline the request is stored locally and sent later.
  Future<RequestSubmitResult> submitProductRequest({
    required String barcode,
    required String name,
    required String brand,
    required String category,
    required String unitSize,
    String notes = '',
    Shop? shop,
    String kind = 'new',
  }) async {
    _throwIfBlocked(shop);
    final payload = <String, dynamic>{
      'kind': kind,
      'barcode': barcode.trim(),
      'name': name.trim(),
      'brand': brand.trim(),
      'category': category.trim(),
      'unit_size': unitSize.trim(),
      'notes': notes.trim(),
    };

    try {
      await _sendRequest(payload, shop);
      return RequestSubmitResult.sent;
    } on OnlineUnavailableException {
      await DatabaseHelper.instance.insertProductRequest({
        ...payload,
        'brand': payload['brand'] == '' ? 'General' : payload['brand'],
        'category': payload['category'] == '' ? 'Other' : payload['category'],
        'unit_size': payload['unit_size'] == '' ? 'Standard' : payload['unit_size'],
        'shop_name': shop?.name ?? '',
        'shop_location': shop?.location ?? '',
        'shop_id': shop?.id,
      });
    }
    return RequestSubmitResult.queuedOffline;
  }

  /// Send a request through submit_product_request(): the server takes the
  /// shop's name and location from the signed-in account. Not signed in
  /// counts as offline (the request waits on the phone).
  Future<void> _sendRequest(Map<String, dynamic> payload, Shop? shop) async {
    final token = ShopAuthService.instance.sessionToken;
    if (token == null) throw const OnlineUnavailableException('Not signed in');
    final client = _client();
    dynamic res;
    try {
      res = await client.rpc('submit_product_request', params: {
        'p_token': token,
        'p_kind': payload['kind'] ?? 'new',
        'p_barcode': payload['barcode'],
        'p_name': payload['name'],
        'p_brand': payload['brand'] ?? '',
        'p_category': payload['category'] ?? '',
        'p_unit_size': payload['unit_size'] ?? '',
        'p_notes': payload['notes'] ?? '',
      }).timeout(_timeout);
    } on PostgrestException {
      rethrow;
    } catch (_) {
      throw const OnlineUnavailableException();
    }
    if (res is Map && res['success'] == true) return;
    final error = (res is Map ? res['error'] as String? : null) ?? 'The request could not be sent.';
    if (res is Map && res['blocked'] == true) {
      throw ShopSuspendedException(ShopDirectoryService.instance.statusFor(shop)?.reason ?? '');
    }
    if (res is Map && res['signed_out'] == true) {
      await ShopAuthService.instance.handleSessionEnded(error);
      throw const OnlineUnavailableException('Not signed in');
    }
    throw PostgrestException(message: error);
  }

  bool _syncing = false;

  /// Deliver requests that were saved while offline. Returns how many were
  /// sent. Safe to call often; stops quietly at the first network failure.
  Future<int> syncPendingRequests() async {
    if (_syncing || !SupabaseConfig.isReady) return 0;
    _syncing = true;
    var sent = 0;
    try {
      final queued = await DatabaseHelper.instance.getProductRequests(status: 'pending');
      for (final row in queued.reversed) {
        final shopId = row['shop_id'] as int?;
        final shop = shopId != null ? await DatabaseHelper.instance.getShopById(shopId) : null;
        final payload = <String, dynamic>{
          'kind': row['kind'] ?? 'new',
          'barcode': row['barcode'],
          'name': row['name'],
          'brand': row['brand'],
          'category': row['category'],
          'unit_size': row['unit_size'],
          'notes': row['notes'] ?? '',
        };
        try {
          await _sendRequest(payload, shop);
        } on OnlineUnavailableException {
          break; // still offline (or signed out) — try again later
        } on ShopSuspendedException {
          break;
        } on PostgrestException {
          continue; // rejected by the server — keep it locally, try next
        }
        await DatabaseHelper.instance.deleteProductRequest(row['id'] as int);
        sent++;
      }
    } finally {
      _syncing = false;
    }
    return sent;
  }

  // ── Answers from the admin ──────────────────────────────────────────────

  /// Requests the admin answered that the merchant hasn't looked at yet.
  final ValueNotifier<int> unseenAnswers = ValueNotifier(0);

  String _seenKey(String cloudId) => 'requests_seen_at:$cloudId';

  /// Requests [shop] (or its main shop) sent, newest first, with the admin's
  /// answers. Returns an empty list if the shop isn't registered online yet.
  Future<List<ShopRequestStatus>> fetchMyRequests(Shop? shop) async {
    final client = _client();
    final token = ShopAuthService.instance.sessionToken;
    if (token == null) return const [];
    try {
      final rows = await client.rpc('shop_requests', params: {'p_token': token}).timeout(_timeout);
      return [for (final r in (rows as List)) ShopRequestStatus.fromMap((r as Map).cast<String, dynamic>())];
    } on PostgrestException {
      rethrow;
    } catch (_) {
      throw const OnlineUnavailableException();
    }
  }

  /// Count answers newer than the last time the merchant opened the list.
  Future<void> refreshUnseenAnswers(Shop? shop) async {
    try {
      final shopId = await ShopDirectoryService.instance.cloudIdFor(shop);
      if (shopId == null) {
        unseenAnswers.value = 0;
        return;
      }
      final seenRaw = await DatabaseHelper.instance.getSetting(_seenKey(shopId));
      final seen = DateTime.tryParse(seenRaw ?? '');
      final list = await fetchMyRequests(shop);
      unseenAnswers.value = list
          .where((r) => r.reviewedAt != null && (seen == null || r.reviewedAt!.isAfter(seen)))
          .length;
    } catch (_) {
      // Offline: keep the last count.
    }
  }

  /// The merchant opened the list: everything so far counts as seen.
  Future<void> markAnswersSeen(Shop? shop) async {
    final shopId = await ShopDirectoryService.instance.cloudIdFor(shop);
    if (shopId == null) return;
    await DatabaseHelper.instance.setSetting(_seenKey(shopId), DateTime.now().toIso8601String());
    unseenAnswers.value = 0;
  }

  Timer? _timer;

  /// Refresh this phone's shop directory entries and account status, deliver
  /// queued requests, then check for answers from the admin.
  Future<void> syncAll() async {
    await ShopDirectoryService.instance.syncAll();
    await syncPendingRequests();
    final mode = AppModeService.instance;
    if (mode.isShopOwner) await refreshUnseenAnswers(mode.currentMainShop);
    if (mode.isShopOwner) await InsightsService.instance.sync();
  }

  /// Start background sync: once now, then periodically.
  void startBackgroundSync({Duration every = const Duration(minutes: 3)}) {
    if (!SupabaseConfig.isReady) return;
    unawaited(syncAll());
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => syncAll());
  }
}
