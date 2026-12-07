import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';
import '../../models/product.dart';
import '../../services/database_helper.dart' show ImportResult;

/// An extra barcode of a product (pack size, merged duplicate, linked request).
class ExtraBarcode {
  final String barcode;
  final int productId;
  final String label;
  final DateTime createdAt;

  const ExtraBarcode(this.barcode, this.productId, this.label, this.createdAt);

  factory ExtraBarcode.fromMap(Map<String, dynamic> m) => ExtraBarcode(
        m['barcode'] as String,
        m['product_id'] as int,
        m['label'] as String? ?? '',
        DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

/// A category or brand with the number of active products using it.
class TaxonomyEntry {
  final int id;
  final String name;
  final int productCount;
  const TaxonomyEntry(this.id, this.name, this.productCount);
}

/// One entry of the audit log.
class AuditEntry {
  final int id;
  final String actorEmail;
  final String action;
  final String entityType;
  final String? entityId;
  final String? summary;
  final Map<String, dynamic>? oldData;
  final Map<String, dynamic>? newData;
  final DateTime createdAt;

  const AuditEntry({
    required this.id,
    required this.actorEmail,
    required this.action,
    required this.entityType,
    this.entityId,
    this.summary,
    this.oldData,
    this.newData,
    required this.createdAt,
  });

  factory AuditEntry.fromMap(Map<String, dynamic> m) => AuditEntry(
        id: m['id'] as int,
        actorEmail: m['actor_email'] as String? ?? '',
        action: m['action'] as String? ?? '',
        entityType: m['entity_type'] as String? ?? '',
        entityId: m['entity_id'] as String?,
        summary: m['summary'] as String?,
        oldData: (m['old_data'] as Map?)?.cast<String, dynamic>(),
        newData: (m['new_data'] as Map?)?.cast<String, dynamic>(),
        createdAt: DateTime.tryParse(m['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );

  /// Fields whose value differs between [oldData] and [newData].
  Map<String, (Object?, Object?)> get changes {
    const ignored = {'updated_at', 'created_at', 'id'};
    final keys = {...?oldData?.keys, ...?newData?.keys}.difference(ignored);
    final out = <String, (Object?, Object?)>{};
    for (final k in keys) {
      final a = oldData?[k];
      final b = newData?[k];
      if ('$a' != '$b') out[k] = (a, b);
    }
    return out;
  }
}

/// A barcode scanned in the portal by any administrator.
class AdminScan {
  final String barcode;
  final String? productName;
  final bool matched;
  final String adminEmail;
  final DateTime scannedAt;

  const AdminScan(this.barcode, this.productName, this.matched, this.adminEmail, this.scannedAt);

  factory AdminScan.fromMap(Map<String, dynamic> m) => AdminScan(
        m['barcode'] as String? ?? '',
        m['product_name'] as String?,
        m['matched'] as bool? ?? false,
        m['admin_email'] as String? ?? '',
        DateTime.tryParse(m['scanned_at'] as String? ?? '')?.toLocal() ?? DateTime.now(),
      );
}

/// Admin access to the master product catalog stored in Supabase.
class CatalogService {
  static final CatalogService instance = CatalogService._();
  CatalogService._();

  static const int _pageSize = 1000; // PostgREST default max rows per request

  SupabaseClient get _db => SupabaseConfig.client;

  String get _now => DateTime.now().toUtc().toIso8601String();

  Map<String, dynamic> _writable(Product p) => {
        'barcode': p.barcode.trim(),
        'name': p.name.trim(),
        'brand': p.brand.trim().isEmpty ? 'General' : p.brand.trim(),
        'category': p.category.trim().isEmpty ? 'Other' : p.category.trim(),
        'unit_size': p.unitSize.trim().isEmpty ? 'Standard' : p.unitSize.trim(),
      };

  // ── Lookups ───────────────────────────────────────────────────────────────

  /// Active product for a main or extra barcode.
  Future<Product?> getProductByBarcode(String barcode) async {
    final code = barcode.trim();
    final row = await _db.from('products').select().eq('barcode', code).isFilter('deleted_at', null).maybeSingle();
    if (row != null) return Product.fromMap(row);
    final extra = await _db.from('product_barcodes').select('product_id').eq('barcode', code).maybeSingle();
    if (extra == null) return null;
    return getProductById(extra['product_id'] as int);
  }

  Future<Product?> getProductById(int id) async {
    final row = await _db.from('products').select().eq('id', id).maybeSingle();
    return row == null ? null : Product.fromMap(row);
  }

  /// Explains why [barcode] cannot be used for a new product, or null if free.
  Future<String?> barcodeConflict(String barcode, {int? ignoreProductId}) async {
    final code = barcode.trim();
    final row = await _db.from('products').select('id, name, deleted_at').eq('barcode', code).maybeSingle();
    if (row != null && row['id'] != ignoreProductId) {
      return row['deleted_at'] != null
          ? 'Barcode $code belongs to "${row['name']}", which is in the trash. Restore it from Catalog → Trash.'
          : 'Barcode $code is already in the catalog as "${row['name']}".';
    }
    final extra = await _db.from('product_barcodes').select('product_id').eq('barcode', code).maybeSingle();
    if (extra != null && extra['product_id'] != ignoreProductId) {
      final owner = await getProductById(extra['product_id'] as int);
      return 'Barcode $code is an extra barcode of "${owner?.name ?? 'another product'}".';
    }
    return null;
  }

  Future<bool> barcodeExists(String barcode) async => await barcodeConflict(barcode) != null;

  // ── Create / update / trash ───────────────────────────────────────────────

  Future<int> insertProduct(Product product) async {
    final conflict = await barcodeConflict(product.barcode);
    if (conflict != null) throw Exception(conflict);
    final row = await _db.from('products').insert(_writable(product)).select('id').single();
    return row['id'] as int;
  }

  Future<int> updateProduct(Product product) async {
    if (product.id == null) throw Exception('Cannot update product without an ID.');
    final rows = await _db.from('products').update(_writable(product)).eq('id', product.id!).select('id');
    return rows.length;
  }

  /// Correct a product's main barcode. With [keepOld], the old barcode stays
  /// as an extra barcode so shops that already use it still find the product.
  Future<void> changeBarcode(Product product, String newBarcode, {bool keepOld = false}) async {
    final code = newBarcode.trim();
    if (code.isEmpty || code == product.barcode) return;
    final conflict = await barcodeConflict(code, ignoreProductId: product.id);
    if (conflict != null) throw Exception(conflict);
    await _db.from('products').update({'barcode': code}).eq('id', product.id!);
    if (keepOld) {
      await _db.from('product_barcodes').insert({
        'barcode': product.barcode,
        'product_id': product.id,
        'label': 'Previous barcode',
      });
    }
  }

  /// Restore a product to an earlier version from its history.
  Future<void> restoreVersion(int productId, Map<String, dynamic> old) async {
    await _db.from('products').update({
      for (final k in const ['name', 'brand', 'category', 'unit_size'])
        if (old[k] is String) k: old[k],
    }).eq('id', productId);
  }

  /// Move a product to the trash. Shops stop finding it; it can be restored.
  Future<int> deleteProduct(int id) => trashProducts([id]);

  Future<int> trashProducts(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final rows = await _db.from('products').update({'deleted_at': _now}).inFilter('id', ids).select('id');
    return rows.length;
  }

  Future<int> restoreProducts(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final rows = await _db.from('products').update({'deleted_at': null}).inFilter('id', ids).select('id');
    return rows.length;
  }

  /// Permanently delete trashed products (super admins only).
  Future<int> purgeProducts(List<int> ids) async {
    if (ids.isEmpty) return 0;
    final rows = await _db
        .from('products')
        .delete()
        .inFilter('id', ids)
        .not('deleted_at', 'is', null)
        .select('id');
    return rows.length;
  }

  /// Set the category and/or brand of many products at once.
  Future<int> bulkUpdate(List<int> ids, {String? category, String? brand}) async {
    final values = <String, dynamic>{
      if (category != null && category.trim().isNotEmpty) 'category': category.trim(),
      if (brand != null && brand.trim().isNotEmpty) 'brand': brand.trim(),
    };
    if (ids.isEmpty || values.isEmpty) return 0;
    final rows = await _db.from('products').update(values).inFilter('id', ids).select('id');
    return rows.length;
  }

  // ── Import ────────────────────────────────────────────────────────────────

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

    // Which barcodes already exist (as main barcodes, or as extra barcodes)?
    final existing = <String>{};
    final extra = <String>{};
    final barcodes = valid.keys.toList();
    for (var i = 0; i < barcodes.length; i += 200) {
      final chunk = barcodes.sublist(i, (i + 200).clamp(0, barcodes.length));
      final rows = await _db.from('products').select('barcode').inFilter('barcode', chunk);
      existing.addAll(rows.map((r) => r['barcode'] as String));
      final extraRows = await _db.from('product_barcodes').select('barcode').inFilter('barcode', chunk);
      extra.addAll(extraRows.map((r) => r['barcode'] as String));
    }

    final toWrite = <Map<String, dynamic>>[];
    var inserted = 0, updated = 0, skipped = 0;
    for (final entry in valid.entries) {
      if (extra.contains(entry.key)) {
        errors.add('Skipped "${entry.key}": it is an extra barcode of an existing product');
        skipped++;
      } else if (existing.contains(entry.key)) {
        if (overwriteExisting) {
          // Re-importing a trashed product restores it.
          toWrite.add({...entry.value, 'deleted_at': null});
          updated++;
        } else {
          skipped++;
        }
      } else {
        toWrite.add({...entry.value, 'deleted_at': null});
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

  // ── Listing ───────────────────────────────────────────────────────────────

  /// Products in the catalog, or in the trash when [trashed] is true.
  Future<List<Product>> getProducts({
    String? searchQuery,
    String? category,
    String sortBy = 'name_asc',
    int? limit,
    bool trashed = false,
  }) async {
    final results = <Product>[];
    var from = 0;

    while (true) {
      var query = _db.from('products').select();
      query = trashed ? query.not('deleted_at', 'is', null) : query.isFilter('deleted_at', null);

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
          ordered = query.order(trashed ? 'deleted_at' : 'created_at', ascending: false);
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

  Future<int> getTotalProductsCount() =>
      _db.from('products').count(CountOption.exact).isFilter('deleted_at', null);

  Future<int> getTotalCategoriesCount() async => (await getCategories()).length;

  Future<List<Product>> getRecentlyAddedProducts({int limit = 6}) async {
    final rows = await _db
        .from('products')
        .select()
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(Product.fromMap).toList();
  }

  // ── Extra barcodes ────────────────────────────────────────────────────────

  Future<List<ExtraBarcode>> getExtraBarcodes(int productId) async {
    final rows = await _db.from('product_barcodes').select().eq('product_id', productId).order('created_at');
    return rows.map(ExtraBarcode.fromMap).toList();
  }

  Future<void> addExtraBarcode(int productId, String barcode, {String label = ''}) async {
    final conflict = await barcodeConflict(barcode);
    if (conflict != null) throw Exception(conflict);
    await _db.from('product_barcodes').insert({
      'barcode': barcode.trim(),
      'product_id': productId,
      'label': label.trim(),
    });
  }

  Future<void> removeExtraBarcode(String barcode) async {
    await _db.from('product_barcodes').delete().eq('barcode', barcode);
  }

  // ── History ───────────────────────────────────────────────────────────────

  Future<List<AuditEntry>> getProductHistory(int productId, {int limit = 50}) async {
    final rows = await _db
        .from('audit_log')
        .select()
        .eq('entity_type', 'product')
        .eq('entity_id', '$productId')
        .order('created_at', ascending: false)
        .limit(limit);
    return rows.map(AuditEntry.fromMap).toList();
  }

  // ── Data quality ──────────────────────────────────────────────────────────

  /// Groups of products that look like the same item (same name, brand, size).
  Future<List<List<Product>>> findDuplicates() async {
    final res = await _db.rpc('find_duplicate_products');
    return [
      for (final g in (res as List? ?? const []))
        [for (final p in ((g as Map)['products'] as List)) Product.fromMap((p as Map).cast<String, dynamic>())],
    ];
  }

  Future<void> mergeProducts({required int keepId, required int mergeId}) async {
    await _db.rpc('merge_products', params: {'p_keep_id': keepId, 'p_merge_id': mergeId});
  }

  /// Active products whose barcode is not a valid GTIN, with the issue
  /// ('check_digit' or 'non_standard').
  Future<List<(Product, String)>> productsWithBarcodeIssues() async {
    final res = await _db.rpc('products_with_barcode_issues');
    return [
      for (final m in (res as List? ?? const []))
        (Product.fromMap((m as Map).cast<String, dynamic>()), m['issue'] as String? ?? 'non_standard'),
    ];
  }

  /// [kind] is 'category' or 'brand'.
  Future<List<TaxonomyEntry>> getTaxonomy(String kind) async {
    final rows = await _db.rpc('taxonomy_usage', params: {'p_kind': kind}) as List<dynamic>;
    return [
      for (final r in rows)
        TaxonomyEntry((r as Map)['id'] as int, r['name'] as String, (r['product_count'] as num).toInt()),
    ];
  }

  Future<List<String>> getTaxonomyNames(String kind) async {
    final rows = await _db.from(kind == 'brand' ? 'brands' : 'categories').select('name').order('name');
    return rows.map((r) => r['name'] as String).toList();
  }

  Future<void> addTaxonomy(String kind, String name) async {
    await _db.from(kind == 'brand' ? 'brands' : 'categories').insert({'name': name.trim()});
  }

  /// Rename (or merge into an existing name). Returns products changed.
  Future<int> renameTaxonomy(String kind, String oldName, String newName) async {
    final n = await _db.rpc('rename_taxonomy', params: {'p_kind': kind, 'p_old': oldName, 'p_new': newName});
    return (n as num).toInt();
  }

  Future<void> deleteTaxonomy(String kind, int id) async {
    await _db.from(kind == 'brand' ? 'brands' : 'categories').delete().eq('id', id);
  }

  // ── Shops directory (administrative details only) ───────────────────────

  Future<List<Map<String, dynamic>>> getShops() async {
    // Through admin_shop_overview(): sign-in secrets are never returned, and
    // phone numbers only to support staff.
    const keep = [
      'id', 'name', 'owner_name', 'phone', 'location', 'currency', 'branch_count', 'registered_at',
      'last_seen_at', 'status', 'status_reason', 'verified_at', 'plan', 'billing_status', 'paid_until',
      'app_version', 'branch_names',
    ];
    final res = await _db.rpc('admin_shop_overview');
    return [
      for (final m in (res as List? ?? const []))
        {for (final k in keep) k: (m as Map)[k]},
    ];
  }

  Future<int> getShopsCount() => _db.from('shops').select('id').count(CountOption.exact).then((r) => r.count);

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

  /// Approve a request — adds or updates the product (with any admin
  /// corrections) and resolves other pending requests for the same barcode.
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

  /// Reject requests; the shop sees [reason].
  Future<int> rejectRequests(List<int> ids, {String? reason}) async {
    final n = await _db.rpc('reject_product_requests', params: {'p_ids': ids, 'p_reason': reason});
    return (n as num).toInt();
  }

  /// The requested barcode is another barcode of [productId]: add it as an
  /// extra barcode and resolve the requests.
  Future<void> linkRequest(int requestId, int productId, {String? label}) async {
    await _db.rpc('link_product_request', params: {
      'p_request_id': requestId,
      'p_product_id': productId,
      'p_label': label,
    });
  }

  Future<void> deleteRequest(int requestId) async {
    await _db.from('product_requests').delete().eq('id', requestId);
  }

  /// Active catalog products for the given barcodes (main or extra), keyed by
  /// the barcode asked for.
  Future<Map<String, Product>> productsForBarcodes(Iterable<String> barcodes) async {
    final codes = barcodes.toSet().toList();
    final out = <String, Product>{};
    for (var i = 0; i < codes.length; i += 200) {
      final chunk = codes.sublist(i, (i + 200).clamp(0, codes.length));
      final rows = await _db.from('products').select().inFilter('barcode', chunk).isFilter('deleted_at', null);
      for (final r in rows) {
        out[r['barcode'] as String] = Product.fromMap(r);
      }
      final extra = await _db.from('product_barcodes').select('barcode, product_id').inFilter('barcode', chunk);
      final ids = extra.map((e) => e['product_id'] as int).toSet().toList();
      if (ids.isEmpty) continue;
      final owners = await _db.from('products').select().inFilter('id', ids).isFilter('deleted_at', null);
      final byId = {for (final o in owners) o['id'] as int: Product.fromMap(o)};
      for (final e in extra) {
        final p = byId[e['product_id'] as int];
        if (p != null) out[e['barcode'] as String] = p;
      }
    }
    return out;
  }

  // ── Portal scan history (shared by all admins) ────────────────────────────

  Future<void> logScan({required String barcode, String? productName, required bool matched}) async {
    try {
      await _db.from('admin_scans').insert({
        'barcode': barcode,
        'product_name': productName,
        'matched': matched,
      });
    } catch (_) {
      // History is best effort.
    }
  }

  Future<List<AdminScan>> getRecentScans({int limit = 8}) async {
    final rows = await _db.from('admin_scans').select().order('scanned_at', ascending: false).limit(limit);
    return rows.map(AdminScan.fromMap).toList();
  }
}
