import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../models/scan_record.dart';
import '../models/shop.dart';
import '../models/shop_item.dart';
import '../models/sale.dart';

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

    // 3. Shops table: Retailer accounts
    await db.execute('''
      CREATE TABLE shops (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        owner_name TEXT NOT NULL,
        phone TEXT,
        location TEXT,
        currency TEXT DEFAULT 'KES',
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

    // Pre-seed popular Kenyan FMCG products for demonstration
    await _seedInitialProducts(db);
    // Pre-seed a demo shop with initial inventory
    await _seedInitialShopData(db);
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

      await _seedInitialShopData(db);
    }
  }

  Future<void> _seedInitialProducts(Database db) async {
    final now = DateTime.now().toIso8601String();
    final seedItems = [
      {
        'barcode': '6161100010214',
        'name': 'Pembe Maize Meal Flour',
        'brand': 'Pembe Flour Mills',
        'category': 'Food & Staples',
        'unit_size': '2 kg',
        'created_at': now,
        'updated_at': now,
      },
      {
        'barcode': '6161101200423',
        'name': 'Brookside Dairy Best Whole Milk',
        'brand': 'Brookside Dairy',
        'category': 'Dairy & Chilled',
        'unit_size': '500 ml',
        'created_at': now,
        'updated_at': now,
      },
      {
        'barcode': '6161102938471',
        'name': 'Royco Mchuzi Mix Beef Flavor',
        'brand': 'Royco',
        'category': 'Spices & Seasoning',
        'unit_size': '200 g',
        'created_at': now,
        'updated_at': now,
      },
      {
        'barcode': '6161103847291',
        'name': 'Omo Fast Action Detergent Powder',
        'brand': 'Omo',
        'category': 'Household & Laundry',
        'unit_size': '1 kg',
        'created_at': now,
        'updated_at': now,
      },
      {
        'barcode': '6161104928172',
        'name': 'Geisha Beauty Soap Rose & Honey',
        'brand': 'Geisha',
        'category': 'Personal Care',
        'unit_size': '225 g',
        'created_at': now,
        'updated_at': now,
      },
      {
        'barcode': '6161105829104',
        'name': 'Kericho Gold Pure Kenya Black Tea',
        'brand': 'Kericho Gold',
        'category': 'Beverages',
        'unit_size': '100 Tea Bags (200 g)',
        'created_at': now,
        'updated_at': now,
      },
    ];

    for (final item in seedItems) {
      await db.insert('products', item, conflictAlgorithm: ConflictAlgorithm.ignore);
    }
  }

  Future<void> _seedInitialShopData(Database db) async {
    final now = DateTime.now().toIso8601String();

    // Check if shop exists
    final existingShops = await db.query('shops', limit: 1);
    if (existingShops.isEmpty) {
      final shopId = await db.insert('shops', {
        'name': 'Nairobi Central Mart',
        'owner_name': 'John Kamau',
        'phone': '+254 712 345 678',
        'location': 'Kimathi Street, Nairobi CBD',
        'currency': 'KES',
        'created_at': now,
      });

      // Seed initial inventory for this shop referencing the master barcodes
      final inventorySeed = [
        {
          'shop_id': shopId,
          'barcode': '6161100010214', // Pembe Maize Meal
          'selling_price': 220.0,
          'cost_price': 185.0,
          'stock_quantity': 35,
          'low_stock_threshold': 10,
          'shelf_location': 'Aisle 1 - Staples',
          'updated_at': now,
        },
        {
          'shop_id': shopId,
          'barcode': '6161101200423', // Brookside Milk
          'selling_price': 70.0,
          'cost_price': 54.0,
          'stock_quantity': 4, // Low stock demo!
          'low_stock_threshold': 8,
          'shelf_location': 'Dairy Chiller B',
          'updated_at': now,
        },
        {
          'shop_id': shopId,
          'barcode': '6161102938471', // Royco Mchuzi Mix
          'selling_price': 45.0,
          'cost_price': 32.0,
          'stock_quantity': 50,
          'low_stock_threshold': 12,
          'shelf_location': 'Spices Shelf 3',
          'updated_at': now,
        },
        {
          'shop_id': shopId,
          'barcode': '6161103847291', // Omo Fast Action
          'selling_price': 340.0,
          'cost_price': 280.0,
          'stock_quantity': 18,
          'low_stock_threshold': 5,
          'shelf_location': 'Cleaning Bay A',
          'updated_at': now,
        },
        {
          'shop_id': shopId,
          'barcode': '6161104928172', // Geisha Beauty Soap
          'selling_price': 115.0,
          'cost_price': 88.0,
          'stock_quantity': 3, // Low stock demo!
          'low_stock_threshold': 6,
          'shelf_location': 'Cosmetics Shelf 2',
          'updated_at': now,
        },
        {
          'shop_id': shopId,
          'barcode': '6161105829104', // Kericho Gold Tea
          'selling_price': 270.0,
          'cost_price': 215.0,
          'stock_quantity': 22,
          'low_stock_threshold': 5,
          'shelf_location': 'Beverages Aisle',
          'updated_at': now,
        },
      ];

      for (final inv in inventorySeed) {
        await db.insert('shop_inventory', inv, conflictAlgorithm: ConflictAlgorithm.ignore);
      }

      // Seed a sample past sale for demonstration
      final saleId = await db.insert('sales', {
        'shop_id': shopId,
        'receipt_number': 'RCP-00101',
        'total_amount': 335.0,
        'total_cost': 273.0,
        'items_count': 2,
        'payment_method': 'M-Pesa',
        'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
      });

      await db.insert('sale_items', {
        'sale_id': saleId,
        'barcode': '6161100010214',
        'product_name': 'Pembe Maize Meal Flour',
        'unit_size': '2 kg',
        'quantity': 1,
        'unit_price': 220.0,
        'subtotal': 220.0,
      });

      await db.insert('sale_items', {
        'sale_id': saleId,
        'barcode': '6161104928172',
        'product_name': 'Geisha Beauty Soap Rose & Honey',
        'unit_size': '225 g',
        'quantity': 1,
        'unit_price': 115.0,
        'subtotal': 115.0,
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

  /// Retrieve all registered shops
  Future<List<Shop>> getShops() async {
    final db = await instance.database;
    final results = await db.query('shops', orderBy: 'name ASC');
    return results.map((map) => Shop.fromMap(map)).toList();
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
    return await db.delete('shops', where: 'id = ?', whereArgs: [id]);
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
    }

    final query = '''
      SELECT 
        si.id,
        si.shop_id,
        si.barcode,
        si.selling_price,
        si.cost_price,
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size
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
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size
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
        shop_id, barcode, selling_price, cost_price, stock_quantity, low_stock_threshold, shelf_location, updated_at
      ) VALUES (?, ?, ?, ?, ?, ?, ?, ?)
      ON CONFLICT(shop_id, barcode) DO UPDATE SET
        selling_price = excluded.selling_price,
        cost_price = excluded.cost_price,
        stock_quantity = excluded.stock_quantity,
        low_stock_threshold = excluded.low_stock_threshold,
        shelf_location = excluded.shelf_location,
        updated_at = excluded.updated_at
    ''', [
      shopId,
      barcode.trim(),
      sellingPrice,
      costPrice,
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
        si.stock_quantity,
        si.low_stock_threshold,
        si.shelf_location,
        si.updated_at,
        p.name,
        p.brand,
        p.category,
        p.unit_size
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
  Future<List<Sale>> getShopSales(int shopId, {int limit = 50}) async {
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

    final sRow = salesToday.first;
    final iRow = invStats.first;

    return {
      'today_orders': (sRow['count'] as num?)?.toInt() ?? 0,
      'today_revenue': (sRow['revenue'] as num?)?.toDouble() ?? 0.0,
      'today_profit': (sRow['profit'] as num?)?.toDouble() ?? 0.0,
      'total_products': (iRow['total_items'] as num?)?.toInt() ?? 0,
      'total_units': (iRow['total_units'] as num?)?.toInt() ?? 0,
      'inventory_value': (iRow['inventory_value'] as num?)?.toDouble() ?? 0.0,
      'low_stock_count': (iRow['low_stock_count'] as num?)?.toInt() ?? 0,
    };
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
        SUM(si.subtotal) as total_revenue
      FROM sale_items si
      INNER JOIN sales s ON si.sale_id = s.id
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

  /// Close database connection
  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
