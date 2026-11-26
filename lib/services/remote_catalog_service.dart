import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../models/product.dart';
import '../models/shop.dart';
import 'database_helper.dart';
import 'shop_directory_service.dart';

/// Thrown when the online database cannot be reached (no internet, server
/// down, or Supabase not configured).
class OnlineUnavailableException implements Exception {
  final String message;
  const OnlineUnavailableException([this.message = 'No internet connection']);
  @override
  String toString() => message;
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
  Future<Product?> lookupBarcode(String barcode) async {
    final clean = barcode.trim();
    if (clean.isEmpty) return null;
    final client = _client();

    try {
      final row = await client
          .from('products')
          .select()
          .eq('barcode', clean)
          .maybeSingle()
          .timeout(_timeout);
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
    } catch (_) {
      throw const OnlineUnavailableException();
    }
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
  }) async {
    final payload = <String, dynamic>{
      'barcode': barcode.trim(),
      'name': name.trim(),
      'brand': brand.trim().isEmpty ? 'General' : brand.trim(),
      'category': category.trim().isEmpty ? 'Other' : category.trim(),
      'unit_size': unitSize.trim().isEmpty ? 'Standard' : unitSize.trim(),
      'shop_name': shop?.name ?? 'Shop Merchant',
      'shop_phone': shop?.phone ?? '',
      'shop_location': shop?.location ?? '',
      'notes': notes.trim(),
    };

    try {
      final shopCloudId = await ShopDirectoryService.instance.cloudIdFor(shop);
      if (shopCloudId != null) payload['shop_id'] = shopCloudId;
      await _sendRequest(payload);
      return RequestSubmitResult.sent;
    } on OnlineUnavailableException {
      payload.remove('shop_id');
      await DatabaseHelper.instance.insertProductRequest({
        ...payload,
        'shop_id': shop?.id,
      });
      return RequestSubmitResult.queuedOffline;
    }
  }

  Future<void> _sendRequest(Map<String, dynamic> payload) async {
    final client = _client();
    try {
      await client.from('product_requests').insert(payload).timeout(_timeout);
    } on PostgrestException {
      rethrow;
    } catch (_) {
      throw const OnlineUnavailableException();
    }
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
          'barcode': row['barcode'],
          'name': row['name'],
          'brand': row['brand'],
          'category': row['category'],
          'unit_size': row['unit_size'],
          'shop_name': row['shop_name'] ?? shop?.name ?? 'Shop Merchant',
          'shop_phone': shop?.phone ?? '',
          'shop_location': shop?.location ?? '',
          'notes': row['notes'] ?? '',
        };
        final shopCloudId = await ShopDirectoryService.instance.cloudIdFor(shop);
        if (shopCloudId != null) payload['shop_id'] = shopCloudId;
        try {
          await _sendRequest(payload);
        } on OnlineUnavailableException {
          break; // still offline — try again later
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

  Timer? _timer;

  /// Refresh this phone's shop directory entries, then deliver queued requests.
  Future<void> syncAll() async {
    await ShopDirectoryService.instance.syncAll();
    await syncPendingRequests();
  }

  /// Start background sync: once now, then periodically.
  void startBackgroundSync({Duration every = const Duration(minutes: 3)}) {
    if (!SupabaseConfig.isReady) return;
    unawaited(syncAll());
    _timer?.cancel();
    _timer = Timer.periodic(every, (_) => syncAll());
  }
}
