import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../models/product.dart';
import '../../services/database_helper.dart' show ImportResult;

/// Admin access to the master product catalog stored in Supabase.
///
/// Mirrors the product methods of `DatabaseHelper` so the admin screens work
/// unchanged, but reads and writes the shared online catalog that every shop
/// pulls from.
class CatalogService {
  static final CatalogService instance = CatalogService._();
  CatalogService._();

  static const int _pageSize = 1000; // PostgREST default max rows per request

  SupabaseClient get _db => SupabaseConfig.client;

  Map<String, dynamic> _writable(Product p) => {
        'barcode': p.barcode.trim(),
        'name': p.name.trim(),
        'brand': p.brand.trim().isEmpty ? 'General' : p.brand.trim(),
        'category': p.category.trim().isEmpty ? 'Other' : p.category.trim(),
        'unit_size': p.unitSize.trim().isEmpty ? 'Standard' : p.unitSize.trim(),
      };

  Future<Product?> getProductByBarcode(String barcode) async {
    final row = await _db.from('products').select().eq('barcode', barcode.trim()).maybeSingle();
    return row == null ? null : Product.fromMap(row);
  }

  Future<bool> barcodeExists(String barcode) async {
    final count = await _db.from('products').count(CountOption.exact).eq('barcode', barcode.trim());
    return count > 0;
  }

  Future<int> insertProduct(Product product) async {
    if (await barcodeExists(product.barcode)) {
      throw Exception('A product with barcode "${product.barcode}" already exists in the database.');
    }
    final row = await _db.from('products').insert(_writable(product)).select('id').single();
    return row['id'] as int;
  }

  Future<int> updateProduct(Product product) async {
    if (product.id == null) throw Exception('Cannot update product without an ID.');
    final rows = await _db
        .from('products')
        .update({..._writable(product), 'updated_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', product.id!)
        .select('id');
    return rows.length;
  }

  Future<int> deleteProduct(int id) async {
    final rows = await _db.from('products').delete().eq('id', id).select('id');
    return rows.length;
  }

  Future<ImportResult> importProductsBatch(
    List<Product> products, {
    bool overwriteExisting = false,
  }) async {
    final errors = <String>[];
    final valid = <String, Map<String, dynamic>>{};

    for (final p in products) {
      final barcode = p.barcode.trim();
      if (barcode.isEmpty) {
        errors.add('Skipped row: empty barcode for product "${p.name}"');
        continue;
      }
      if (p.name.trim().isEmpty) {
        errors.add('Skipped row: empty product name for barcode "$barcode"');
        continue;
      }
      valid[barcode] = _writable(p); // last row wins for duplicate barcodes
    }

    // Which barcodes already exist?
    final existing = <String>{};
    final barcodes = valid.keys.toList();
    for (var i = 0; i < barcodes.length; i += 200) {
      final chunk = barcodes.sublist(i, (i + 200).clamp(0, barcodes.length));
      final rows = await _db.from('products').select('barcode').inFilter('barcode', chunk);
      existing.addAll(rows.map((r) => r['barcode'] as String));
    }

    final now = DateTime.now().toUtc().toIso8601String();
    final toWrite = <Map<String, dynamic>>[];
    var inserted = 0, updated = 0, skipped = 0;
    for (final entry in valid.entries) {
      if (existing.contains(entry.key)) {
        if (overwriteExisting) {
          toWrite.add({...entry.value, 'updated_at': now});
          updated++;
        } else {
          skipped++;
        }
      } else {
        toWrite.add(entry.value);
        inserted++;
      }
    }

    for (var i = 0; i < toWrite.length; i += 500) {
      final chunk = toWrite.sublist(i, (i + 500).clamp(0, toWrite.length));
      await _db.from('products').upsert(chunk, onConflict: 'barcode');
    }

    return ImportResult(
      totalRows: products.length,
      insertedCount: inserted,
      updatedCount: updated,
      skippedCount: skipped,
      errorMessages: errors,
    );
  }

  Future<List<Product>> getProducts({
    String? searchQuery,
    String? category,
    String sortBy = 'name_asc',
    int? limit,
  }) async {
    final results = <Product>[];
    var from = 0;

    while (true) {
      var query = _db.from('products').select();

      if (searchQuery != null && searchQuery.trim().isNotEmpty) {
        // Strip characters that have meaning in PostgREST filter syntax.
        final term = searchQuery.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ');
        query = query.or('barcode.ilike.%$term%,name.ilike.%$term%,brand.ilike.%$term%');
      }
      if (category != null && category.trim().isNotEmpty && category.toLowerCase() != 'all') {
        query = query.eq('category', category.trim());
      }

      final PostgrestTransformBuilder<List<Map<String, dynamic>>> ordered;
      switch (sortBy) {
        case 'date_desc':
          ordered = query.order('created_at', ascending: false);
          break;
        case 'brand_asc':
          ordered = query.order('brand', ascending: true).order('name', ascending: true);
          break;
        case 'name_desc':
          ordered = query.order('name', ascending: false);
          break;
        case 'name_asc':
        default:
          ordered = query.order('name', ascending: true);
      }

      final want = limit == null ? _pageSize : (limit - results.length).clamp(0, _pageSize);
      if (want == 0) break;
      final rows = await ordered.range(from, from + want - 1);
      results.addAll(rows.map(Product.fromMap));
      if (rows.length < want) break;
      from += rows.length;
    }
    return results;
  }

  Future<List<String>> getCategories() async {
    final rows = await _db.rpc('catalog_categories') as List<dynamic>;
    return rows.map((r) => r is Map ? r.values.first as String : r as String).toList();
  }

  Future<int> getTotalProductsCount() => _db.from('products').count(CountOption.exact);

  Future<int> getTotalCategoriesCount() async => (await getCategories()).length;

  Future<List<Product>> getRecentlyAddedProducts({int limit = 6}) async {
    final rows = await _db.from('products').select().order('created_at', ascending: false).limit(limit);
    return rows.map(Product.fromMap).toList();
  }

  // ── Shops directory (administrative details only) ───────────────────────

  /// Registered shops as listed by their phones: name, owner, contact,
  /// location, currency, branch count and registration/last-seen dates.
  Future<List<Map<String, dynamic>>> getShops() async {
    final rows = await _db.from('shops').select().order('name', ascending: true);
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<int> getShopsCount() => _db.from('shops').count(CountOption.exact);

  /// Number of product requests each shop has sent, keyed by shop id.
  Future<Map<String, int>> getRequestCountsByShop() async {
    final counts = <String, int>{};
    var from = 0;
    while (true) {
      final rows = await _db
          .from('product_requests')
          .select('shop_id')
          .not('shop_id', 'is', null)
          .range(from, from + _pageSize - 1);
      for (final r in rows) {
        final id = r['shop_id'] as String;
        counts[id] = (counts[id] ?? 0) + 1;
      }
      if (rows.length < _pageSize) break;
      from += rows.length;
    }
    return counts;
  }

  // ── Product requests from shops ─────────────────────────────────────────

  /// Live list of requests (newest first), updated in real time.
  Stream<List<Map<String, dynamic>>> watchRequests() {
    return _db
        .from('product_requests')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false);
  }

  /// Approve a request — adds the product to the catalog (optionally with
  /// admin-corrected details) and marks the request approved.
  Future<void> approveRequest(
    int requestId, {
    String? name,
    String? brand,
    String? category,
    String? unitSize,
  }) async {
    await _db.rpc('approve_product_request', params: {
      'request_id': requestId,
      'p_name': name,
      'p_brand': brand,
      'p_category': category,
      'p_unit_size': unitSize,
    });
  }

  Future<void> rejectRequest(int requestId) async {
    await _db.from('product_requests').update({
      'status': 'rejected',
      'reviewed_at': DateTime.now().toUtc().toIso8601String(),
    }).eq('id', requestId);
  }

  Future<void> deleteRequest(int requestId) async {
    await _db.from('product_requests').delete().eq('id', requestId);
  }
}
