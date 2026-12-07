import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../models/scan_record.dart';
import '../models/shop.dart';
import '../models/shop_item.dart';
import '../models/sale.dart';
import '../models/customer_debt.dart';
import '../models/shop_expense.dart';
import 'store_barcode.dart';

/// Summary result of an external product import transaction
class ImportResult {
  final int totalRows;
  final int insertedCount;
  final int updatedCount;
  final int skippedCount;
  final List<String> errorMessages;

  const ImportResult({
    required this.totalRows,
    required this.insertedCount,
    required this.updatedCount,
    required this.skippedCount,
    required this.errorMessages,
  });

  bool get isSuccess => errorMessages.isEmpty && (insertedCount > 0 || updatedCount > 0);
}

/// Local SQLite Database service for offline-first product and shop management.
class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._init();
  static Database? _database;

  DatabaseHelper._init();

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDB('stockpulse_products.db');
    return _database!;
  }

  Future<Database> _initDB(String filePath) async {
    final dbPath = await getDatabasesPath();
    final path = join(dbPath, filePath);

    return await openDatabase(
      path,
      version: 2,
      onCreate: _createDB,
      onUpgrade: _onUpgradeDB,
      onOpen: (db) async {
        try {
          await db.execute('ALTER TABLE shops ADD COLUMN parent_id INTEGER;');
        } catch (_) {}
        // Store items: the shop's own codes for loose / unbranded goods.
        try {
          await db.execute('ALTER TABLE products ADD COLUMN store_shop_id INTEGER;');
        } catch (_) {}
        try {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS app_settings (
              key TEXT PRIMARY KEY,
              value TEXT
            );
          ''');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE shop_inventory ADD COLUMN discount_price REAL;');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE shop_inventory ADD COLUMN is_offer_active INTEGER DEFAULT 0;');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE shop_inventory ADD COLUMN offer_label TEXT;');
        } catch (_) {}
        try {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS product_requests (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              barcode TEXT NOT NULL,
              name TEXT NOT NULL,
              brand TEXT NOT NULL,
              category TEXT NOT NULL,
              unit_size TEXT NOT NULL,
              shop_id INTEGER,
              shop_name TEXT,
              notes TEXT,
              status TEXT DEFAULT 'pending',
              created_at TEXT NOT NULL
            );
          ''');
        } catch (_) {}
        // 'new' = missing product, 'correction' = wrong details reported.
        try {
          await db.execute("ALTER TABLE product_requests ADD COLUMN kind TEXT DEFAULT 'new';");
        } catch (_) {}
        try {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS customer_debts (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              shop_id INTEGER NOT NULL,
              sale_id INTEGER,
              receipt_number TEXT,
              customer_name TEXT NOT NULL,
              customer_phone TEXT,
              total_amount REAL NOT NULL,
              amount_paid REAL NOT NULL DEFAULT 0.0,
              status TEXT NOT NULL DEFAULT 'unpaid',
              due_date TEXT,
              notes TEXT,
              created_at TEXT NOT NULL,
              reconciled_at TEXT,
              FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
            );
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS debt_payments (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              debt_id INTEGER NOT NULL,
              amount REAL NOT NULL,
              payment_method TEXT DEFAULT 'Cash',
              notes TEXT,
              paid_at TEXT NOT NULL,
              FOREIGN KEY (debt_id) REFERENCES customer_debts (id) ON DELETE CASCADE
            );
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_customer_debts_shop ON customer_debts (shop_id);
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_customer_debts_status ON customer_debts (status);
          ''');
          await db.execute('''
            CREATE TABLE IF NOT EXISTS shop_expenses (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              shop_id INTEGER NOT NULL,
              title TEXT NOT NULL,
              amount REAL NOT NULL,
              category TEXT NOT NULL,
              payment_method TEXT NOT NULL DEFAULT 'Cash',
              expense_date TEXT NOT NULL,
              notes TEXT,
              created_at TEXT NOT NULL,
              FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
            );
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_shop_expenses_shop ON shop_expenses (shop_id);
          ''');
          await db.execute('''
            CREATE INDEX IF NOT EXISTS idx_shop_expenses_date ON shop_expenses (expense_date);
          ''');
        } catch (_) {}
      },
    );
  }

  Future<void> _createDB(Database db, int version) async {
    // 1. Master Products table: enforces 5 core fields and barcode uniqueness
    await db.execute('''
      CREATE TABLE products (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL UNIQUE,
        name TEXT NOT NULL,
        brand TEXT NOT NULL,
        category TEXT NOT NULL,
        unit_size TEXT NOT NULL,
        created_at TEXT NOT NULL,
        updated_at TEXT NOT NULL
      )
    ''');

    // Index on barcode for instant scanning search
    await db.execute('''
      CREATE INDEX idx_products_barcode ON products (barcode);
    ''');

    // 2. Scan history table for Dashboard recent scan feed
    await db.execute('''
      CREATE TABLE scan_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL,
        product_name TEXT,
        is_matched INTEGER NOT NULL,
        scanned_at TEXT NOT NULL
      )
    ''');

    // 3. Shops table: Retailer accounts (main shops and branches)
    await db.execute('''
      CREATE TABLE shops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        phone TEXT,
        location TEXT,
        currency TEXT DEFAULT 'KES',
        parent_id INTEGER,
        created_at TEXT NOT NULL
      )
    ''');

    // 4. Shop Inventory table: References master products.barcode
    // Shop owners set prices and inventory; product names/details are linked
    await db.execute('''
      CREATE TABLE shop_inventory (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        shop_id INTEGER NOT NULL,
        barcode TEXT NOT NULL,
        selling_price REAL NOT NULL,
        cost_price REAL DEFAULT 0.0,
        discount_price REAL,
        is_offer_active INTEGER DEFAULT 0,
        offer_label TEXT,
        stock_quantity INTEGER NOT NULL DEFAULT 0,
        low_stock_threshold INTEGER DEFAULT 5,
        shelf_location TEXT,
        updated_at TEXT NOT NULL,
        UNIQUE(shop_id, barcode),
        FOREIGN KEY (barcode) REFERENCES products (barcode) ON DELETE CASCADE,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_shop_inventory_shop ON shop_inventory (shop_id);
    ''');
    await db.execute('''
      CREATE INDEX idx_shop_inventory_barcode ON shop_inventory (barcode);
    ''');

    // 5. Sales Transactions table
    await db.execute('''
      CREATE TABLE sales (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        shop_id INTEGER NOT NULL,
        receipt_number TEXT NOT NULL UNIQUE,
        total_amount REAL NOT NULL,
        total_cost REAL NOT NULL,
        items_count INTEGER NOT NULL,
        payment_method TEXT DEFAULT 'Cash',
        created_at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      )
    ''');

    // 6. Sale Line Items table
    await db.execute('''
      CREATE TABLE sale_items (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        sale_id INTEGER NOT NULL,
        barcode TEXT NOT NULL,
        product_name TEXT NOT NULL,
        unit_size TEXT NOT NULL,
        quantity INTEGER NOT NULL,
        unit_price REAL NOT NULL,
        subtotal REAL NOT NULL,
        FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE
      )
    ''');

    // 7. Customer Debts & Credit table
    await db.execute('''
      CREATE TABLE customer_debts (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        shop_id INTEGER NOT NULL,
        sale_id INTEGER,
        receipt_number TEXT,
        customer_name TEXT NOT NULL,
        customer_phone TEXT,
        total_amount REAL NOT NULL,
        amount_paid REAL NOT NULL DEFAULT 0.0,
        status TEXT NOT NULL DEFAULT 'unpaid',
        due_date TEXT,
        notes TEXT,
        created_at TEXT NOT NULL,
        reconciled_at TEXT,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE TABLE debt_payments (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        debt_id INTEGER NOT NULL,
        amount REAL NOT NULL,
        payment_method TEXT DEFAULT 'Cash',
        notes TEXT,
        paid_at TEXT NOT NULL,
        FOREIGN KEY (debt_id) REFERENCES customer_debts (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_customer_debts_shop ON customer_debts (shop_id);
    ''');

    await db.execute('''
      CREATE TABLE shop_expenses (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        shop_id INTEGER NOT NULL,
        title TEXT NOT NULL,
        amount REAL NOT NULL,
        category TEXT NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'Cash',
        expense_date TEXT NOT NULL,
        notes TEXT,
        created_at TEXT NOT NULL,
        FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
      )
    ''');

    await db.execute('''
      CREATE INDEX idx_shop_expenses_shop ON shop_expenses (shop_id);
    ''');
    await db.execute('''
      CREATE INDEX idx_shop_expenses_date ON shop_expenses (expense_date);
    ''');

    // Nothing is pre-seeded: products come from the online catalog or are
    // added by the shop, and each shop comes from its owner's online account.
  }

  Future<void> _onUpgradeDB(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Create shops table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS shops (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          name TEXT NOT NULL,
          owner_name TEXT NOT NULL,
          phone TEXT,
          location TEXT,
          currency TEXT DEFAULT 'KES',
          parent_id INTEGER,
          created_at TEXT NOT NULL
        )
      ''');

      // Create shop inventory table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS shop_inventory (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          shop_id INTEGER NOT NULL,
          barcode TEXT NOT NULL,
          selling_price REAL NOT NULL,
          cost_price REAL DEFAULT 0.0,
          discount_price REAL,
          is_offer_active INTEGER DEFAULT 0,
          offer_label TEXT,
          stock_quantity INTEGER NOT NULL DEFAULT 0,
          low_stock_threshold INTEGER DEFAULT 5,
          shelf_location TEXT,
          updated_at TEXT NOT NULL,
          UNIQUE(shop_id, barcode),
          FOREIGN KEY (barcode) REFERENCES products (barcode) ON DELETE CASCADE,
          FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
        )
      ''');

      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_shop_inventory_shop ON shop_inventory (shop_id);
      ''');
      await db.execute('''
        CREATE INDEX IF NOT EXISTS idx_shop_inventory_barcode ON shop_inventory (barcode);
      ''');

      // Create sales table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sales (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          shop_id INTEGER NOT NULL,
          receipt_number TEXT NOT NULL UNIQUE,
          total_amount REAL NOT NULL,
          total_cost REAL NOT NULL,
          items_count INTEGER NOT NULL,
          payment_method TEXT DEFAULT 'Cash',
          created_at TEXT NOT NULL,
          FOREIGN KEY (shop_id) REFERENCES shops (id) ON DELETE CASCADE
        )
      ''');

      // Create sale items table
      await db.execute('''
        CREATE TABLE IF NOT EXISTS sale_items (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          sale_id INTEGER NOT NULL,
          barcode TEXT NOT NULL,
          product_name TEXT NOT NULL,
          unit_size TEXT NOT NULL,
          quantity INTEGER NOT NULL,
          unit_price REAL NOT NULL,
          subtotal REAL NOT NULL,
          FOREIGN KEY (sale_id) REFERENCES sales (id) ON DELETE CASCADE
        )
      ''');
    }
  }

  /// Sample products (with made-up barcodes) that older versions added to
  /// the catalog on first launch.
  static const _seededSampleProducts = [
    ('6161100010214', 'Pembe Maize Meal Flour'),
    ('6161101200423', 'Brookside Dairy Best Whole Milk'),
    ('6161102938471', 'Royco Mchuzi Mix Beef Flavor'),
    ('6161103847291', 'Omo Fast Action Detergent Powder'),
    ('6161104928172', 'Geisha Beauty Soap Rose & Honey'),
    ('6161105829104', 'Kericho Gold Pure Kenya Black Tea'),
  ];

  /// Remove the sample products older versions seeded, unless a shop on this
  /// phone has stocked or sold them.
  Future<void> removeSeededSampleProducts() async {
    final db = await instance.database;
    for (final (barcode, name) in _seededSampleProducts) {
      final used = await db.rawQuery('''
        SELECT 1 FROM shop_inventory WHERE barcode = ?
        UNION SELECT 1 FROM sale_items WHERE barcode = ?
        LIMIT 1
      ''', [barcode, barcode]);
      if (used.isNotEmpty) continue;
      await db.delete('products', where: 'barcode = ? AND name = ?', whereArgs: [barcode, name]);
      await db.delete('scan_history', where: 'barcode = ?', whereArgs: [barcode]);
    }
  }

  /// Remove the demo shop ("Nairobi Central Mart") that older versions
  /// created on first launch, with its sample stock and sales. A shop that
  /// was linked to an online account is never touched.
  Future<void> removeSeededDemoShop() async {
    final db = await instance.database;
    final rows = await db.query(
      'shops',
      columns: ['id'],
      where: 'name = ? AND owner_name = ? AND phone = ? AND parent_id IS NULL',
      whereArgs: ['Nairobi Central Mart', 'John Kamau', '+254 712 345 678'],
    );
    for (final row in rows) {
      final id = row['id'] as int;
      try {
        final linked = await db.query('shop_cloud_ids', where: 'shop_id = ?', whereArgs: [id], limit: 1);
        if (linked.isNotEmpty) continue;
      } catch (_) {} // link table not created yet
      await db.transaction((txn) async {
        final shopIds = [id, ...(await txn.query('shops', columns: ['id'], where: 'parent_id = ?', whereArgs: [id]))
            .map((r) => r['id'] as int)];
        final marks = List.filled(shopIds.length, '?').join(',');
        await txn.delete('sale_items', where: 'sale_id IN (SELECT id FROM sales WHERE shop_id IN ($marks))', whereArgs: shopIds);
        await txn.delete('debt_payments', where: 'debt_id IN (SELECT id FROM customer_debts WHERE shop_id IN ($marks))', whereArgs: shopIds);
        for (final table in ['sales', 'customer_debts', 'shop_expenses', 'shop_inventory', 'product_requests']) {
          await txn.delete(table, where: 'shop_id IN ($marks)', whereArgs: shopIds);
        }
        await txn.delete('shops', where: 'id IN ($marks)', whereArgs: shopIds);
      });
    }
  }

  // ==========================================
  // --- Master Product Operations (ADMIN) ---
  // ==========================================

  /// Search a product by exact barcode (Core Scanning function)
  Future<Product?> getProductByBarcode(String barcode) async {
    final db = await instance.database;
    final results = await db.query(
      'products',
      where: 'barcode = ?',
      whereArgs: [barcode.trim()],
      limit: 1,
    );

    if (results.isNotEmpty) {
      return Product.fromMap(results.first);
    }
    return null;
  }

  /// Search a product by database primary key ID
  Future<Product?> getProductById(int id) async {
    final db = await instance.database;
    final results = await db.query(
      'products',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );

    if (results.isNotEmpty) {
      return Product.fromMap(results.first);
    }
    return null;
  }

  /// Check if a barcode already exists in the master database
  Future<bool> barcodeExists(String barcode) async {
    final db = await instance.database;
    final results = await db.rawQuery(
      'SELECT 1 FROM products WHERE barcode = ? LIMIT 1',
      [barcode.trim()],
    );
    return results.isNotEmpty;
  }

  /// Insert a new product into the master database. Returns the new record ID.
  Future<int> insertProduct(Product product) async {
    final db = await instance.database;

    final exists = await barcodeExists(product.barcode);
    if (exists) {
      throw Exception('A product with barcode "${product.barcode}" already exists in the database.');
    }

    return await db.insert(
      'products',
      product.toMap(),
      conflictAlgorithm: ConflictAlgorithm.abort,
    );
  }

  /// Update existing product information in master catalog
  Future<int> updateProduct(Product product) async {
    final db = await instance.database;
    if (product.id == null) {
      throw Exception('Cannot update product without an ID.');
    }

    final data = product.toMap();
    data['updated_at'] = DateTime.now().toIso8601String();

    return await db.update(
      'products',
      data,
      where: 'id = ?',
      whereArgs: [product.id],
    );
  }

  /// Delete a product record from master catalog
  Future<int> deleteProduct(int id) async {
    final db = await instance.database;
    return await db.delete(
      'products',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Batch import external product records into SQLite with conflict resolution.
  /// If [overwriteExisting] is true, existing barcodes will have their product details updated.
  /// If false, existing barcodes are preserved and counted as skipped.
  Future<ImportResult> importProductsBatch(
    List<Product> products, {
    bool overwriteExisting = false,
  }) async {
    final db = await instance.database;
    int inserted = 0;
    int updated = 0;
    int skipped = 0;
    final List<String> errors = [];

    await db.transaction((txn) async {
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

        final existing = await txn.query(
          'products',
          columns: ['id'],
          where: 'barcode = ?',
          whereArgs: [barcode],
          limit: 1,
        );

        final now = DateTime.now().toIso8601String();

        if (existing.isNotEmpty) {
          if (overwriteExisting) {
            final id = existing.first['id'] as int;
            await txn.update(
              'products',
              {
                'name': p.name.trim(),
                'brand': p.brand.trim().isEmpty ? 'General' : p.brand.trim(),
                'category': p.category.trim().isEmpty ? 'Other' : p.category.trim(),
                'unit_size': p.unitSize.trim().isEmpty ? 'Standard' : p.unitSize.trim(),
                'updated_at': now,
              },
              where: 'id = ?',
              whereArgs: [id],
            );
            updated++;
          } else {
            skipped++;
          }
        } else {
          await txn.insert(
            'products',
            {
              'barcode': barcode,
              'name': p.name.trim(),
              'brand': p.brand.trim().isEmpty ? 'General' : p.brand.trim(),
              'category': p.category.trim().isEmpty ? 'Other' : p.category.trim(),
              'unit_size': p.unitSize.trim().isEmpty ? 'Standard' : p.unitSize.trim(),
              'created_at': now,
              'updated_at': now,
            },
          );
          inserted++;
        }
      }
    });

    return ImportResult(
      totalRows: products.length,
      insertedCount: inserted,
      updatedCount: updated,
      skippedCount: skipped,
      errorMessages: errors,
    );
  }

  /// Retrieve all master products with optional search query, category filter, and sorting
  Future<List<Product>> getProducts({
    String? searchQuery,
    String? category,
    String sortBy = 'name_asc',
    int? limit,
  }) async {
    final db = await instance.database;

    final whereClauses = <String>[];
    final whereArgs = <dynamic>[];

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final term = '%${searchQuery.trim()}%';
      whereClauses.add('(barcode LIKE ? OR name LIKE ? OR brand LIKE ?)');
      whereArgs.addAll([term, term, term]);
    }

    if (category != null && category.trim().isNotEmpty && category.toLowerCase() != 'all') {
      whereClauses.add('category = ?');
      whereArgs.add(category.trim());
    }

    String orderBy;
    switch (sortBy) {
      case 'date_desc':
        orderBy = 'created_at DESC';
        break;
      case 'brand_asc':
        orderBy = 'brand ASC, name ASC';
        break;
      case 'name_desc':
        orderBy = 'name DESC';
        break;
      case 'name_asc':
      default:
        orderBy = 'name COLLATE NOCASE ASC';
        break;
    }

    final results = await db.query(
      'products',
      where: whereClauses.isEmpty ? null : whereClauses.join(' AND '),
      whereArgs: whereArgs.isEmpty ? null : whereArgs,
      orderBy: orderBy,
      limit: limit,
    );

    return results.map((map) => Product.fromMap(map)).toList();
  }

  /// Get distinct categories present in the database
  Future<List<String>> getCategories() async {
    final db = await instance.database;
    final results = await db.rawQuery(
      'SELECT DISTINCT category FROM products ORDER BY category ASC',
    );
    return results.map((row) => row['category'] as String).toList();
  }

  /// Get total count of registered products
  Future<int> getTotalProductsCount() async {
    final db = await instance.database;
    final result = await db.rawQuery('SELECT COUNT(*) as count FROM products');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Get total count of unique product categories
  Future<int> getTotalCategoriesCount() async {
    final db = await instance.database;
    final result = await db.rawQuery('SELECT COUNT(DISTINCT category) as count FROM products');
    return Sqflite.firstIntValue(result) ?? 0;
  }

  /// Get recently added products for dashboard carousel
  Future<List<Product>> getRecentlyAddedProducts({int limit = 6}) async {
    final db = await instance.database;
    final results = await db.query(
      'products',
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return results.map((map) => Product.fromMap(map)).toList();
  }

  // ==========================================
  // --- Scan History Operations ---
  // ==========================================

  /// Log a scan operation
  Future<void> logScan({
    required String barcode,
    String? productName,
    required bool isMatched,
  }) async {
    final db = await instance.database;
    final record = ScanRecord(
      barcode: barcode,
      productName: productName,
      isMatched: isMatched,
      scannedAt: DateTime.now(),
    );
    await db.insert('scan_history', record.toMap());

    // Clean up older records keeping the latest 50
    await db.execute('''
      DELETE FROM scan_history WHERE id NOT IN (
        SELECT id FROM scan_history ORDER BY scanned_at DESC LIMIT 50
      )
    ''');
  }

  /// Get recent scans for Dashboard
  Future<List<ScanRecord>> getRecentlyScannedRecords({int limit = 10}) async {
    final db = await instance.database;
    final results = await db.query(
      'scan_history',
      orderBy: 'scanned_at DESC',
      limit: limit,
    );
    return results.map((map) => ScanRecord.fromMap(map)).toList();
  }

  // ==========================================
  // --- Shop Accounts Operations ---
  // ==========================================

  /// Retrieve registered shops, with optional filtering for main shops or specific branch parent
  Future<List<Shop>> getShops({bool? onlyMainShops, int? parentId}) async {
    final db = await instance.database;
    String? where;
    List<dynamic>? whereArgs;

    if (onlyMainShops == true) {
      where = 'parent_id IS NULL';
    } else if (parentId != null) {
      where = 'parent_id = ?';
      whereArgs = [parentId];
    }

    final results = await db.query(
      'shops',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'name ASC',
    );
    return results.map((map) => Shop.fromMap(map)).toList();
  }

  /// Retrieve branches belonging to a specific main shop
  Future<List<Shop>> getBranches(int mainShopId) async {
    return await getShops(parentId: mainShopId);
  }

  /// Retrieve only main shops (accounts without a parent shop)
  Future<List<Shop>> getMainShops() async {
    return await getShops(onlyMainShops: true);
  }

  /// Retrieve a specific shop by ID
  Future<Shop?> getShopById(int id) async {
    final db = await instance.database;
    final results = await db.query(
      'shops',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (results.isNotEmpty) {
      return Shop.fromMap(results.first);
    }
    return null;
  }

  /// Insert a new shop account
  Future<int> insertShop(Shop shop) async {
    final db = await instance.database;
    return await db.insert('shops', shop.toMap());
  }

  /// Update shop account details
  Future<int> updateShop(Shop shop) async {
    final db = await instance.database;
    if (shop.id == null) throw Exception('Cannot update shop without ID');
    return await db.update(
      'shops',
      shop.toMap(),
      where: 'id = ?',
      whereArgs: [shop.id],
    );
  }

  /// Delete a shop account
  Future<int> deleteShop(int id) async {
    final db = await instance.database;
    await db.delete('products', where: 'store_shop_id = ?', whereArgs: [id]);
    return await db.delete('shops', where: 'id = ?', whereArgs: [id]);
  }

  // ==========================================
  // --- Store items (the shop's own barcodes) ---
  // ==========================================

  /// A new random store code that no product on this phone uses yet.
  Future<String> generateStoreBarcode() async {
    for (var i = 0; i < 50; i++) {
      final code = StoreBarcode.generate();
      if (!await barcodeExists(code)) return code;
    }
    throw Exception('Could not generate a free store code. Please try again.');
  }

  /// Store items of [ownerShopId] (the main shop), with [shopId]'s price and
  /// stock where that shop stocks them (null otherwise).
  Future<List<({Product product, ShopItem? item})>> getStoreItems(int ownerShopId, int shopId) async {
    final db = await instance.database;
    final products = (await db.query('products',
            where: 'store_shop_id = ?', whereArgs: [ownerShopId], orderBy: 'name COLLATE NOCASE ASC'))
        .map(Product.fromMap)
        .toList();
    final stocked = {for (final it in await getShopInventory(shopId, stockFilter: 'store_items')) it.barcode: it};
    return [for (final p in products) (product: p, item: stocked[p.barcode])];
  }

  /// Create a store item and stock it in [shopId] in one step.
  Future<void> createStoreItem({
    required Product product,
    required int shopId,
    required double sellingPrice,
    double costPrice = 0.0,
    required int stockQuantity,
    int lowStockThreshold = 5,
  }) async {
    if (product.storeShopId == null) throw ArgumentError('storeShopId is required');
    final db = await instance.database;
    final code = product.barcode.trim();
    if (await barcodeExists(code)) {
      throw Exception('Barcode $code is already used by another product on this phone.');
    }
    final now = DateTime.now().toIso8601String();
    await db.transaction((txn) async {
      await txn.insert('products', product.toMap()..remove('id'), conflictAlgorithm: ConflictAlgorithm.abort);
      await txn.insert('shop_inventory', {
        'shop_id': shopId,
        'barcode': code,
        'selling_price': sellingPrice,
        'cost_price': costPrice,
        'stock_quantity': stockQuantity,
        'low_stock_threshold': lowStockThreshold,
        'shelf_location': '',
        'updated_at': now,
      }, conflictAlgorithm: ConflictAlgorithm.replace);
    });
  }

  /// Update a store item's details (name, brand, category, selling unit).
  /// Its barcode never changes, so printed labels keep working.
  Future<void> updateStoreItem(Product product) async {
    final db = await instance.database;
    await db.update(
      'products',
      {
        'name': product.name.trim(),
        'brand': product.brand.trim(),
        'category': product.category.trim(),
        'unit_size': product.unitSize.trim(),
        'updated_at': DateTime.now().toIso8601String(),
      },
      where: 'barcode = ? AND store_shop_id IS NOT NULL',
      whereArgs: [product.barcode.trim()],
    );
  }

  /// Delete a store item and its stock in every shop on this phone. Past
  /// sales keep their lines (name, price and quantity are stored with them).
  Future<void> deleteStoreItem(String barcode) async {
    final db = await instance.database;
    final code = barcode.trim();
    await db.transaction((txn) async {
      final n = await txn.delete('products', where: 'barcode = ? AND store_shop_id IS NOT NULL', whereArgs: [code]);
      if (n == 0) return;
      await txn.delete('shop_inventory', where: 'barcode = ?', whereArgs: [code]);
      await txn.delete('scan_history', where: 'barcode = ?', whereArgs: [code]);
    });
  }

  // ==========================================
  // --- Product Review Requests (to Admin) ---
  // ==========================================

  /// Insert a merchant request for a missing product to be reviewed by the admin
  Future<int> insertProductRequest(Map<String, dynamic> request) async {
    final db = await instance.database;
    return await db.insert('product_requests', {
      'barcode': (request['barcode'] as String? ?? '').trim(),
      'name': (request['name'] as String? ?? '').trim(),
      'brand': (request['brand'] as String? ?? 'General').trim(),
      'category': (request['category'] as String? ?? 'Food & Staples').trim(),
      'unit_size': (request['unit_size'] as String? ?? 'Standard').trim(),
      'shop_id': request['shop_id'] as int?,
      'shop_name': (request['shop_name'] as String? ?? '').trim(),
      'notes': (request['notes'] as String? ?? '').trim(),
      'kind': request['kind'] as String? ?? 'new',
      'status': 'pending',
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  // ==========================================
  // --- Small key/value settings ---
  // ==========================================

  Future<String?> getSetting(String key) async {
    final db = await instance.database;
    final rows = await db.query('app_settings', where: 'key = ?', whereArgs: [key], limit: 1);
    return rows.isEmpty ? null : rows.first['value'] as String?;
  }

  Future<void> setSetting(String key, String? value) async {
    final db = await instance.database;
    await db.insert('app_settings', {'key': key, 'value': value}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  /// Retrieve all pending product review requests
  Future<List<Map<String, dynamic>>> getProductRequests({String? status}) async {
    final db = await instance.database;
    String? where;
    List<dynamic>? whereArgs;

    if (status != null) {
      where = 'status = ?';
      whereArgs = [status];
    }

    return await db.query(
      'product_requests',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC',
    );
  }

  /// Delete a product request
  Future<int> deleteProductRequest(int id) async {
    final db = await instance.database;
    return await db.delete('product_requests', where: 'id = ?', whereArgs: [id]);
  }

  // ==========================================
  // --- Shop Inventory Operations (MERCHANT) ---
  // ==========================================

  /// Retrieve inventory items for a specific shop, joining master product details.
  Future<List<ShopItem>> getShopInventory(
    int shopId, {
    String? searchQuery,
    String? category,
    String? stockFilter, // 'all', 'low_stock', 'out_of_stock', 'in_stock'
  }) async {
    final db = await instance.database;

    final whereClauses = <String>['si.shop_id = ?'];
    final whereArgs = <dynamic>[shopId];

    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final term = '%${searchQuery.trim()}%';
      whereClauses.add('(si.barcode LIKE ? OR p.name LIKE ? OR p.brand LIKE ?)');
      whereArgs.addAll([term, term, term]);
    }

    if (category != null && category.trim().isNotEmpty && category.toLowerCase() != 'all') {
      whereClauses.add('p.category = ?');
      whereArgs.add(category.trim());
    }

    if (stockFilter == 'low_stock') {
      whereClauses.add('si.stock_quantity <= si.low_stock_threshold AND si.stock_quantity > 0');
    } else if (stockFilter == 'out_of_stock') {
      whereClauses.add('si.stock_quantity <= 0');
    } else if (stockFilter == 'in_stock') {
      whereClauses.add('si.stock_quantity > 0');
    } else if (stockFilter == 'store_items') {
      whereClauses.add('p.store_shop_id IS NOT NULL');
    } else if (stockFilter == 'on_offer') {
      whereClauses.add('si.is_offer_active = 1 AND si.discount_price IS NOT NULL AND si.discount_price > 0 AND si.discount_price < si.selling_price');
    }

    final query = '''
      SELECT 
        si.id,
        si.shop_id,
        si.barcode,
        si.selling_price,
        si.cost_price,
        si.discount_price,
        si.is_offer_active,
        si.offer_label,
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size,
        p.store_shop_id
      FROM shop_inventory si
      INNER JOIN products p ON si.barcode = p.barcode
      WHERE ${whereClauses.join(' AND ')}
      ORDER BY p.name COLLATE NOCASE ASC
    ''';

    final results = await db.rawQuery(query, whereArgs);
    return results.map((map) => ShopItem.fromJoinedMap(map)).toList();
  }

  /// Get a single shop item by barcode for a specific shop
  Future<ShopItem?> getShopItemByBarcode(int shopId, String barcode) async {
    final db = await instance.database;

    const query = '''
      SELECT 
        si.id,
        si.shop_id,
        si.barcode,
        si.selling_price,
        si.cost_price,
        si.discount_price,
        si.is_offer_active,
        si.offer_label,
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size,
        p.store_shop_id
      FROM shop_inventory si
      INNER JOIN products p ON si.barcode = p.barcode
      WHERE si.shop_id = ? AND si.barcode = ?
      LIMIT 1
    ''';

    final results = await db.rawQuery(query, [shopId, barcode.trim()]);
    if (results.isNotEmpty) {
      return ShopItem.fromJoinedMap(results.first);
    }
    return null;
  }

  /// Add or update a product in the shop's inventory.
  /// (Product must already exist in master products catalog)
  Future<int> setShopInventoryItem({
    required int shopId,
    required String barcode,
    required double sellingPrice,
    double costPrice = 0.0,
    double? discountPrice,
    bool isOfferActive = false,
    String? offerLabel,
    required int stockQuantity,
    int lowStockThreshold = 5,
    String shelfLocation = '',
  }) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();

    // Verify master product exists
    final masterExists = await barcodeExists(barcode);
    if (!masterExists) {
      throw Exception('Product barcode $barcode does not exist in master catalog.');
    }

    return await db.rawInsert('''
      INSERT INTO shop_inventory (
        shop_id, barcode, selling_price, cost_price, discount_price, is_offer_active, offer_label, stock_quantity, low_stock_threshold, shelf_location, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(shop_id, barcode) DO UPDATE SET
        selling_price = excluded.selling_price,
        cost_price = excluded.cost_price,
        discount_price = excluded.discount_price,
        is_offer_active = excluded.is_offer_active,
        offer_label = excluded.offer_label,
        stock_quantity = excluded.stock_quantity,
        low_stock_threshold = excluded.low_stock_threshold,
        shelf_location = excluded.shelf_location,
        updated_at = excluded.updated_at
    ''', [
      shopId,
      barcode.trim(),
      sellingPrice,
      costPrice,
      discountPrice,
      isOfferActive ? 1 : 0,
      offerLabel?.trim(),
      stockQuantity,
      lowStockThreshold,
      shelfLocation.trim(),
      now,
    ]);
  }

  /// Quick stock adjustment (+/- delta)
  Future<void> adjustShopStock(int shopId, String barcode, int delta) async {
    final db = await instance.database;
    final now = DateTime.now().toIso8601String();

    await db.rawUpdate('''
      UPDATE shop_inventory
      SET stock_quantity = MAX(0, stock_quantity + ?),
          updated_at = ?
      WHERE shop_id = ? AND barcode = ?
    ''', [delta, now, shopId, barcode.trim()]);
  }

  /// Delete item from shop inventory
  Future<int> removeShopItem(int shopId, String barcode) async {
    final db = await instance.database;
    return await db.delete(
      'shop_inventory',
      where: 'shop_id = ? AND barcode = ?',
      whereArgs: [shopId, barcode.trim()],
    );
  }

  /// Get items that are at or below low stock threshold
  Future<List<ShopItem>> getLowStockItems(int shopId, {int limit = 10}) async {
    final db = await instance.database;
    const query = '''
      SELECT 
        si.id,
        si.shop_id,
        si.barcode,
        si.selling_price,
        si.cost_price,
        si.discount_price,
        si.is_offer_active,
        si.offer_label,
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size,
        p.store_shop_id
      FROM shop_inventory si
      INNER JOIN products p ON si.barcode = p.barcode
      WHERE si.shop_id = ? AND si.stock_quantity <= si.low_stock_threshold
      ORDER BY si.stock_quantity ASC
      LIMIT ?
    ''';

    final results = await db.rawQuery(query, [shopId, limit]);
    return results.map((map) => ShopItem.fromJoinedMap(map)).toList();
  }

  // ==========================================
  // --- Point of Sale (POS) & Sales Ops ---
  // ==========================================

  /// Complete a point of sale transaction in a single atomic transaction:
  /// 1. Inserts the sale header record
  /// 2. Inserts all line items
  /// 3. Automatically deducts the sold quantities from the shop's inventory stock!
  Future<Sale> recordSale({
    required int shopId,
    required double totalAmount,
    required double totalCost,
    required String paymentMethod,
    required List<SaleItem> items,
  }) async {
    final db = await instance.database;
    final now = DateTime.now();
    final receiptNum = 'RCP-${now.millisecondsSinceEpoch.toString().substring(5)}';

    return await db.transaction<Sale>((txn) async {
      // 1. Insert sale record
      final saleId = await txn.insert('sales', {
        'shop_id': shopId,
        'receipt_number': receiptNum,
        'total_amount': totalAmount,
        'total_cost': totalCost,
        'items_count': items.fold<int>(0, (sum, it) => sum + it.quantity),
        'payment_method': paymentMethod,
        'created_at': now.toIso8601String(),
      });

      // 2. Insert items and decrement stock
      for (final item in items) {
        await txn.insert('sale_items', {
          'sale_id': saleId,
          'barcode': item.barcode,
          'product_name': item.productName,
          'unit_size': item.unitSize,
          'quantity': item.quantity,
          'unit_price': item.unitPrice,
          'subtotal': item.subtotal,
        });

        // Deduct inventory
        await txn.rawUpdate('''
          UPDATE shop_inventory
          SET stock_quantity = MAX(0, stock_quantity - ?),
              updated_at = ?
          WHERE shop_id = ? AND barcode = ?
        ''', [item.quantity, now.toIso8601String(), shopId, item.barcode]);
      }

      return Sale(
        id: saleId,
        shopId: shopId,
        receiptNumber: receiptNum,
        totalAmount: totalAmount,
        totalCost: totalCost,
        itemsCount: items.fold<int>(0, (sum, it) => sum + it.quantity),
        paymentMethod: paymentMethod,
        createdAt: now,
      );
    });
  }

  /// Get sales history for a shop
  /// Latest sales of a shop, newest first. [limit] null = every sale.
  Future<List<Sale>> getShopSales(int shopId, {int? limit = 50}) async {
    final db = await instance.database;
    final results = await db.query(
      'sales',
      where: 'shop_id = ?',
      whereArgs: [shopId],
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return results.map((map) => Sale.fromMap(map)).toList();
  }

  /// Get line items for a sale
  Future<List<SaleItem>> getSaleItems(int saleId) async {
    final db = await instance.database;
    final results = await db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
      orderBy: 'id ASC',
    );
    return results.map((map) => SaleItem.fromMap(map)).toList();
  }

  /// Retrieve key metrics for the Shop Owner Dashboard
  Future<Map<String, dynamic>> getShopMetrics(int shopId) async {
    final db = await instance.database;

    // Start of today (00:00:00)
    final now = DateTime.now();
    final todayStart = DateTime(now.year, now.month, now.day).toIso8601String();

    // Today's sales & profit
    final salesToday = await db.rawQuery('''
      SELECT 
        COUNT(*) as count,
        COALESCE(SUM(total_amount), 0.0) as revenue,
        COALESCE(SUM(total_amount - total_cost), 0.0) as profit
      FROM sales
      WHERE shop_id = ? AND created_at >= ?
    ''', [shopId, todayStart]);

    // Inventory status
    final invStats = await db.rawQuery('''
      SELECT 
        COUNT(*) as total_items,
        COALESCE(SUM(stock_quantity), 0) as total_units,
        COALESCE(SUM(stock_quantity * selling_price), 0.0) as inventory_value,
        SUM(CASE WHEN stock_quantity <= low_stock_threshold THEN 1 ELSE 0 END) as low_stock_count
      FROM shop_inventory
      WHERE shop_id = ?
    ''', [shopId]);

    final yesterdayStart = DateTime(now.year, now.month, now.day - 1).toIso8601String();
    final salesYesterday = await db.rawQuery('''
      SELECT COALESCE(SUM(total_amount), 0.0) as revenue
      FROM sales
      WHERE shop_id = ? AND created_at >= ? AND created_at < ?
    ''', [shopId, yesterdayStart, todayStart]);

    final sRow = salesToday.first;
    final iRow = invStats.first;

    return {
      'today_orders': (sRow['count'] as num?)?.toInt() ?? 0,
      'today_revenue': (sRow['revenue'] as num?)?.toDouble() ?? 0.0,
      'today_profit': (sRow['profit'] as num?)?.toDouble() ?? 0.0,
      'yesterday_revenue': (salesYesterday.first['revenue'] as num?)?.toDouble() ?? 0.0,
      'total_products': (iRow['total_items'] as num?)?.toInt() ?? 0,
      'total_units': (iRow['total_units'] as num?)?.toInt() ?? 0,
      'inventory_value': (iRow['inventory_value'] as num?)?.toDouble() ?? 0.0,
      'low_stock_count': (iRow['low_stock_count'] as num?)?.toInt() ?? 0,
    };
  }

  /// Totals over **every** sale from [startDate] (inclusive) to [endDate]
  /// (exclusive) — unlike the sales list, which is capped. Keys: orders,
  /// revenue, cost, and revenue per tender: mpesa, cash, card, credit.
  Future<Map<String, num>> getSalesSummary(int shopId, {DateTime? startDate, DateTime? endDate}) async {
    final db = await instance.database;
    final where = ['shop_id = ?'];
    final args = <Object>[shopId];
    if (startDate != null) {
      where.add('created_at >= ?');
      args.add(startDate.toIso8601String());
    }
    if (endDate != null) {
      where.add('created_at < ?');
      args.add(endDate.toIso8601String());
    }
    final rows = await db.rawQuery('''
      SELECT
        COUNT(*) AS orders,
        COALESCE(SUM(total_amount), 0.0) AS revenue,
        COALESCE(SUM(total_cost), 0.0) AS cost,
        COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%mpesa%'
                            OR lower(payment_method) LIKE '%m-pesa%' THEN total_amount END), 0.0) AS mpesa,
        COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%cash%' THEN total_amount END), 0.0) AS cash,
        COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%card%' THEN total_amount END), 0.0) AS card,
        COALESCE(SUM(CASE WHEN lower(payment_method) LIKE '%credit%' THEN total_amount END), 0.0) AS credit
      FROM sales
      WHERE ${where.join(' AND ')}
    ''', args);
    final r = rows.first;
    return {
      'orders': (r['orders'] as num?) ?? 0,
      for (final k in ['revenue', 'cost', 'mpesa', 'cash', 'card', 'credit']) k: (r[k] as num?) ?? 0.0,
    };
  }

  /// Revenue for each of the last [days] days, oldest first (today last).
  Future<List<double>> getDailyRevenue(int shopId, {int days = 7}) async {
    final db = await instance.database;
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day - (days - 1));
    final rows = await db.rawQuery('''
      SELECT substr(created_at, 1, 10) AS day, COALESCE(SUM(total_amount), 0.0) AS revenue
      FROM sales
      WHERE shop_id = ? AND created_at >= ?
      GROUP BY day
    ''', [shopId, start.toIso8601String()]);
    final byDay = {for (final r in rows) r['day'] as String: (r['revenue'] as num).toDouble()};
    return [
      for (var i = 0; i < days; i++)
        byDay[DateTime(start.year, start.month, start.day + i).toIso8601String().substring(0, 10)] ?? 0.0,
    ];
  }

  /// Total revenue of sales made from [start] (inclusive) to [end] (exclusive).
  Future<double> getRevenueBetween(int shopId, DateTime start, DateTime end) async {
    final db = await instance.database;
    final rows = await db.rawQuery('''
      SELECT COALESCE(SUM(total_amount), 0.0) AS revenue
      FROM sales
      WHERE shop_id = ? AND created_at >= ? AND created_at < ?
    ''', [shopId, start.toIso8601String(), end.toIso8601String()]);
    return (rows.first['revenue'] as num?)?.toDouble() ?? 0.0;
  }

  /// Get sales history for a shop with optional date & payment filtering
  Future<List<Sale>> getShopSalesFiltered(
    int shopId, {
    DateTime? startDate,
    DateTime? endDate,
    String? paymentMethod,
    int limit = 100,
  }) async {
    final db = await instance.database;
    final List<String> whereClauses = ['shop_id = ?'];
    final List<dynamic> whereArgs = [shopId];

    if (startDate != null) {
      whereClauses.add('created_at >= ?');
      whereArgs.add(startDate.toIso8601String());
    }
    if (endDate != null) {
      whereClauses.add('created_at <= ?');
      whereArgs.add(endDate.toIso8601String());
    }
    if (paymentMethod != null && paymentMethod != 'All' && paymentMethod.isNotEmpty) {
      whereClauses.add('payment_method = ?');
      whereArgs.add(paymentMethod);
    }

    final results = await db.query(
      'sales',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'created_at DESC',
      limit: limit,
    );
    return results.map((map) => Sale.fromMap(map)).toList();
  }

  /// Get top performing products in sales
  Future<List<Map<String, dynamic>>> getProductVelocity(
    int shopId, {
    DateTime? startDate,
    DateTime? endDate,
    int limit = 3,
  }) async {
    final db = await instance.database;
    final List<String> whereClauses = ['s.shop_id = ?'];
    final List<dynamic> whereArgs = [shopId];

    if (startDate != null) {
      whereClauses.add('s.created_at >= ?');
      whereArgs.add(startDate.toIso8601String());
    }
    if (endDate != null) {
      whereClauses.add('s.created_at <= ?');
      whereArgs.add(endDate.toIso8601String());
    }

    final query = '''
      SELECT 
        si.barcode,
        si.product_name,
        si.unit_size,
        SUM(si.quantity) as total_qty,
        SUM(si.subtotal) as total_revenue,
        -- Cost price the shop recorded for the item (0 = not recorded).
        COALESCE(MAX(inv.cost_price), 0.0) as unit_cost
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
      LEFT JOIN shop_inventory inv ON inv.shop_id = s.shop_id AND inv.barcode = si.barcode
      WHERE ${whereClauses.join(' AND ')}
      GROUP BY si.barcode
      ORDER BY total_qty DESC
      LIMIT ?
    ''';
    whereArgs.add(limit);

    return await db.rawQuery(query, whereArgs);
  }

  /// Get dead stock / slow moving item
  Future<Map<String, dynamic>?> getDeadStockItem(int shopId, {DateTime? startDate}) async {
    final db = await instance.database;
    final startStr = (startDate ?? DateTime.now().subtract(const Duration(days: 30))).toIso8601String();

    const query = '''
      SELECT 
        inv.barcode,
        p.name as product_name,
        p.unit_size,
        inv.stock_quantity,
        inv.selling_price
      FROM shop_inventory inv
      INNER JOIN products p ON inv.barcode = p.barcode
      WHERE inv.shop_id = ? AND inv.stock_quantity > 0
        AND inv.barcode NOT IN (
          SELECT DISTINCT si.barcode 
          FROM sale_items si 
          INNER JOIN sales s ON si.sale_id = s.id 
          WHERE s.shop_id = ? AND s.created_at >= ?
        )
      ORDER BY inv.stock_quantity DESC
      LIMIT 1
    ''';

    final res = await db.rawQuery(query, [shopId, shopId, startStr]);
    if (res.isNotEmpty) return res.first;
    return null;
  }

  // ── Customer Debts & Credit Management ─────────────────────────────────────

  /// Create a new customer debt entry (when buying on credit at Cashier)
  Future<CustomerDebt> createCustomerDebt({
    required int shopId,
    int? saleId,
    String? receiptNumber,
    required String customerName,
    String? customerPhone,
    required double totalAmount,
    double initialDeposit = 0.0,
    DateTime? dueDate,
    String? notes,
  }) async {
    final db = await instance.database;
    final now = DateTime.now();
    final deposit = initialDeposit.clamp(0.0, totalAmount);
    final status = deposit >= totalAmount ? 'reconciled' : (deposit > 0 ? 'partially_paid' : 'unpaid');
    final reconciledAt = status == 'reconciled' ? now : null;

    final debtId = await db.insert('customer_debts', {
      'shop_id': shopId,
      'sale_id': saleId,
      'receipt_number': receiptNumber,
      'customer_name': customerName.trim(),
      'customer_phone': customerPhone?.trim(),
      'total_amount': totalAmount,
      'amount_paid': deposit,
      'status': status,
      'due_date': dueDate?.toIso8601String(),
      'notes': notes?.trim(),
      'created_at': now.toIso8601String(),
      'reconciled_at': reconciledAt?.toIso8601String(),
    });

    if (deposit > 0) {
      await db.insert('debt_payments', {
        'debt_id': debtId,
        'amount': deposit,
        'payment_method': 'Cash',
        'notes': 'Initial deposit at cashier checkout',
        'paid_at': now.toIso8601String(),
      });
    }

    return CustomerDebt(
      id: debtId,
      shopId: shopId,
      saleId: saleId,
      receiptNumber: receiptNumber,
      customerName: customerName.trim(),
      customerPhone: customerPhone?.trim(),
      totalAmount: totalAmount,
      amountPaid: deposit,
      status: status,
      dueDate: dueDate,
      notes: notes?.trim(),
      createdAt: now,
      reconciledAt: reconciledAt,
    );
  }

  /// Get all customer debts for a shop with optional status filter ('unpaid', 'partially_paid', 'reconciled', or 'active')
  Future<List<CustomerDebt>> getCustomerDebts(int shopId, {String? status}) async {
    final db = await instance.database;
    String where = 'shop_id = ?';
    List<dynamic> whereArgs = [shopId];

    if (status != null && status.isNotEmpty && status != 'All') {
      if (status == 'active') {
        where += " AND status IN ('unpaid', 'partially_paid')";
      } else {
        where += ' AND status = ?';
        whereArgs.add(status);
      }
    }

    final result = await db.query(
      'customer_debts',
      where: where,
      whereArgs: whereArgs,
      orderBy: 'created_at DESC',
    );

    return result.map((m) => CustomerDebt.fromMap(m)).toList();
  }

  /// Get customer debt by ID
  Future<CustomerDebt?> getCustomerDebtById(int id) async {
    final db = await instance.database;
    final res = await db.query('customer_debts', where: 'id = ?', whereArgs: [id]);
    if (res.isNotEmpty) return CustomerDebt.fromMap(res.first);
    return null;
  }

  /// Get all payments made against a debt
  Future<List<DebtPayment>> getDebtPayments(int debtId) async {
    final db = await instance.database;
    final res = await db.query(
      'debt_payments',
      where: 'debt_id = ?',
      whereArgs: [debtId],
      orderBy: 'paid_at DESC',
    );
    return res.map((m) => DebtPayment.fromMap(m)).toList();
  }

  /// Record payment against a debt and reconcile if fully paid
  Future<CustomerDebt> recordDebtPayment({
    required int debtId,
    required double amount,
    String paymentMethod = 'Cash',
    String? notes,
  }) async {
    final db = await instance.database;
    final now = DateTime.now();

    return await db.transaction<CustomerDebt>((txn) async {
      final rows = await txn.query('customer_debts', where: 'id = ?', whereArgs: [debtId]);
      if (rows.isEmpty) throw Exception('Debt record not found');

      final debt = CustomerDebt.fromMap(rows.first);
      final newAmountPaid = (debt.amountPaid + amount).clamp(0.0, debt.totalAmount);
      final isCleared = (debt.totalAmount - newAmountPaid) <= 0.001;
      final newStatus = isCleared ? 'reconciled' : 'partially_paid';
      final reconciledAt = isCleared ? (debt.reconciledAt ?? now) : null;

      // 1. Insert payment record
      await txn.insert('debt_payments', {
        'debt_id': debtId,
        'amount': amount,
        'payment_method': paymentMethod,
        'notes': notes?.trim(),
        'paid_at': now.toIso8601String(),
      });

      // 2. Update customer debt row
      await txn.update(
        'customer_debts',
        {
          'amount_paid': newAmountPaid,
          'status': newStatus,
          'reconciled_at': reconciledAt?.toIso8601String(),
        },
        where: 'id = ?',
        whereArgs: [debtId],
      );

      return debt.copyWith(
        amountPaid: newAmountPaid,
        status: newStatus,
        reconciledAt: reconciledAt,
      );
    });
  }

  /// Reconcile a debt in full
  Future<CustomerDebt> reconcileDebtInFull({
    required int debtId,
    String paymentMethod = 'Cash',
    String? notes,
  }) async {
    final debt = await getCustomerDebtById(debtId);
    if (debt == null) throw Exception('Debt record not found');
    final remaining = debt.remainingAmount;
    if (remaining <= 0) return debt;
    return await recordDebtPayment(
      debtId: debtId,
      amount: remaining,
      paymentMethod: paymentMethod,
      notes: notes ?? 'Cleared in full',
    );
  }

  /// Get total outstanding unpaid/partially paid credit debt for a shop
  Future<double> getTotalOutstandingDebt(int shopId) async {
    final db = await instance.database;
    final res = await db.rawQuery('''
      SELECT SUM(total_amount - amount_paid) as outstanding
      FROM customer_debts
      WHERE shop_id = ? AND status IN ('unpaid', 'partially_paid')
    ''', [shopId]);

    if (res.isNotEmpty && res.first['outstanding'] != null) {
      return (res.first['outstanding'] as num).toDouble();
    }
    return 0.0;
  }

  /// Get total number of active unpaid/partially paid debts
  Future<int> getUnpaidDebtsCount(int shopId) async {
    final db = await instance.database;
    final res = await db.rawQuery('''
      SELECT COUNT(*) as count
      FROM customer_debts
      WHERE shop_id = ? AND status IN ('unpaid', 'partially_paid')
    ''', [shopId]);

    if (res.isNotEmpty && res.first['count'] != null) {
      return (res.first['count'] as num).toInt();
    }
    return 0;
  }

  // ══════════════════════════════════════════════════════════════════════════
  // SHOP EXPENSES & MANAGEMENT
  // ══════════════════════════════════════════════════════════════════════════

  /// Record a new shop operating expense
  Future<ShopExpense> createExpense(ShopExpense expense) async {
    final db = await instance.database;
    final id = await db.insert('shop_expenses', expense.toMap());
    return expense.copyWith(id: id);
  }

  /// Get shop expenses with optional date range and category filtering
  Future<List<ShopExpense>> getExpenses({
    required int shopId,
    DateTime? startDate,
    DateTime? endDate,
    String? category,
  }) async {
    final db = await instance.database;
    final whereClauses = <String>['shop_id = ?'];
    final whereArgs = <dynamic>[shopId];

    if (startDate != null) {
      whereClauses.add('expense_date >= ?');
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClauses.add('expense_date <= ?');
      whereArgs.add(endDate.toIso8601String());
    }

    if (category != null && category.isNotEmpty && category != 'All') {
      whereClauses.add('category = ?');
      whereArgs.add(category);
    }

    final res = await db.query(
      'shop_expenses',
      where: whereClauses.join(' AND '),
      whereArgs: whereArgs,
      orderBy: 'expense_date DESC, id DESC',
    );

    return res.map((m) => ShopExpense.fromMap(m)).toList();
  }

  /// Update an existing shop expense
  Future<int> updateExpense(ShopExpense expense) async {
    if (expense.id == null) return 0;
    final db = await instance.database;
    return await db.update(
      'shop_expenses',
      expense.toMap(),
      where: 'id = ?',
      whereArgs: [expense.id],
    );
  }

  /// Delete a shop expense by id
  Future<int> deleteExpense(int expenseId) async {
    final db = await instance.database;
    return await db.delete(
      'shop_expenses',
      where: 'id = ?',
      whereArgs: [expenseId],
    );
  }

  /// Calculate total operating expenses for a given period
  Future<double> getTotalExpenses({
    required int shopId,
    DateTime? startDate,
    DateTime? endDate,
  }) async {
    final db = await instance.database;
    final whereClauses = <String>['shop_id = ?'];
    final whereArgs = <dynamic>[shopId];

    if (startDate != null) {
      whereClauses.add('expense_date >= ?');
      whereArgs.add(startDate.toIso8601String());
    }

    if (endDate != null) {
      whereClauses.add('expense_date <= ?');
      whereArgs.add(endDate.toIso8601String());
    }

    final res = await db.rawQuery('''
      SELECT SUM(amount) as total
      FROM shop_expenses
      WHERE ${whereClauses.join(' AND ')}
    ''', whereArgs);

    if (res.isNotEmpty && res.first['total'] != null) {
      return (res.first['total'] as num).toDouble();
    }
    return 0.0;
  }

  /// Close database connection
  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
