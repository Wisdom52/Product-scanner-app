import 'dart:async';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart';
import '../models/product.dart';
import '../models/scan_record.dart';

/// Local SQLite Database service for offline-first product management.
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
      version: 1,
      onCreate: _createDB,
    );
  }

  Future<void> _createDB(Database db, int version) async {
    // Products table: enforces 5 core fields and barcode uniqueness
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

    // Scan history table for Dashboard recent scan feed
    await db.execute('''
      CREATE TABLE scan_history (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        barcode TEXT NOT NULL,
        product_name TEXT,
        is_matched INTEGER NOT NULL,
        scanned_at TEXT NOT NULL
      )
    ''');

    // Pre-seed popular Kenyan FMCG products for demonstration
    await _seedInitialProducts(db);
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

  // --- Product Operations ---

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

  /// Check if a barcode already exists in the database
  Future<bool> barcodeExists(String barcode) async {
    final db = await instance.database;
    final results = await db.rawQuery(
      'SELECT 1 FROM products WHERE barcode = ? LIMIT 1',
      [barcode.trim()],
    );
    return results.isNotEmpty;
  }

  /// Insert a new product into the database. Returns the new record ID.
  /// Enforces uniqueness of the barcode to prevent duplication.
  Future<int> insertProduct(Product product) async {
    final db = await instance.database;

    // Double-check uniqueness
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

  /// Update existing product information (all 5 fields can be edited except barcode is kept intact)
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

  /// Delete a product record
  Future<int> deleteProduct(int id) async {
    final db = await instance.database;
    return await db.delete(
      'products',
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  /// Retrieve all products with optional search query, category filter, and sorting
  Future<List<Product>> getProducts({
    String? searchQuery,
    String? category,
    String sortBy = 'name_asc', // name_asc, name_desc, date_desc, brand_asc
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

  // --- Scan History Operations ---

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

  /// Close database connection
  Future<void> close() async {
    final db = await instance.database;
    db.close();
  }
}
