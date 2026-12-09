import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:flutter/foundation.dart' show kIsWeb, Uint8List;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/product.dart';
import 'database_helper.dart';

/// Service for exporting and backing up the locally stored product database and shop records.
class ExportService {
  static final ExportService instance = ExportService._();
  ExportService._();

  /// CSV text for [rows], safe to open in Excel / Google Sheets: text cells
  /// starting with `= + - @`, a tab or a carriage return get a leading `'`
  /// so spreadsheet apps show them as text instead of running them as
  /// formulas (product names and shop details are typed by shops).
  /// Numbers are left as they are.
  static String toCsv(List<List<dynamic>> rows) => const ListToCsvConverter()
      .convert([for (final r in rows) [for (final c in r) c is String ? csvSafe(c) : c]]);

  static final _formulaStart = RegExp(r'^[=+\-@\t\r]');

  /// One cell made safe for spreadsheet apps (see [toCsv]).
  static String csvSafe(String value) => _formulaStart.hasMatch(value) ? "'$value" : value;

  /// Undo [csvSafe] when reading a file this app exported.
  static String csvUnsafe(String value) =>
      value.length > 1 && value.startsWith("'") && _formulaStart.hasMatch(value.substring(1))
          ? value.substring(1)
          : value;

  /// Generate a CSV file of master products. Pass [products] to export a
  /// specific list (e.g. the online catalog); defaults to the local database.
  Future<XFile> exportToCsv({List<Product>? products}) async {
    products ??= await DatabaseHelper.instance.getProducts();

    final List<List<dynamic>> rows = [];

    // Header row (strictly reflecting the 5 fields + registration metadata)
    rows.add([
      'Barcode',
      'Product Name',
      'Brand',
      'Product Category',
      'Unit / Package Size',
      'Registration Date',
    ]);

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');

    for (final p in products) {
      rows.add([
        p.barcode,
        p.name,
        p.brand,
        p.category,
        p.unitSize,
        dateFormatter.format(p.createdAt),
      ]);
    }

    final csvContent = toCsv(rows);

    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Product_Database_$timestamp.csv', csvContent, mimeType: 'text/csv');
  }

  /// Generate a JSON backup file of products. Pass [products] to export a
  /// specific list (e.g. the online catalog); defaults to the local database.
  Future<XFile> exportToJson({List<Product>? products}) async {
    products ??= await DatabaseHelper.instance.getProducts();
    final dataList = products.map((p) => p.toMap()).toList();

    final jsonContent = const JsonEncoder.withIndent('  ').convert({
      'app': 'StockPulse Product Scanner',
      'exported_at': DateTime.now().toIso8601String(),
      'total_products': products.length,
      'products': dataList,
    });

    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Product_Database_Backup_$timestamp.json', jsonContent, mimeType: 'application/json');
  }

  /// Export a Shop's inventory report to CSV
  Future<XFile> exportShopInventoryToCsv(int shopId, String shopName) async {
    final inventory = await DatabaseHelper.instance.getShopInventory(shopId);

    final List<List<dynamic>> rows = [];
    rows.add([
      'Barcode',
      'Product Name',
      'Brand',
      'Category',
      'Unit Size',
      'Selling Price',
      'Cost Price',
      'Stock Quantity',
      'Stock Status',
      'Shelf Location',
      'Last Updated',
    ]);

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm');

    for (final it in inventory) {
      String status = 'In Stock';
      if (it.isOutOfStock) {
        status = 'Out of Stock';
      } else if (it.isLowStock) {
        status = 'Low Stock Alert';
      }

      rows.add([
        it.barcode,
        it.productName,
        it.brand,
        it.category,
        it.unitSize,
        it.sellingPrice,
        it.costPrice,
        it.stockQuantity,
        status,
        it.shelfLocation,
        dateFormatter.format(it.updatedAt),
      ]);
    }

    final csvContent = toCsv(rows);
    final safeShopName = shopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Inventory_${safeShopName}_$timestamp.csv', csvContent, mimeType: 'text/csv');
  }

  /// Export a Shop's sales transaction log to CSV
  Future<XFile> exportShopSalesToCsv(int shopId, String shopName) async {
    final sales = await DatabaseHelper.instance.getShopSales(shopId, limit: null); // every sale

    final List<List<dynamic>> rows = [];
    rows.add([
      'Receipt #',
      'Date & Time',
      'Total Amount',
      'Total Cost',
      'Gross Profit',
      'Items Count',
      'Payment Method',
    ]);

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm:ss');

    for (final s in sales) {
      rows.add([
        s.receiptNumber,
        dateFormatter.format(s.createdAt),
        s.totalAmount,
        s.totalCost,
        s.profit,
        s.itemsCount,
        s.paymentMethod,
      ]);
    }

    final csvContent = toCsv(rows);
    final safeShopName = shopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Sales_${safeShopName}_$timestamp.csv', csvContent, mimeType: 'text/csv');
  }

  /// Export the admin's shops directory (administrative details only —
  /// no stock, sales or financial data) to CSV.
  Future<XFile> exportShopsDirectoryToCsv(
    List<Map<String, dynamic>> shops, {
    Map<String, int> requestCounts = const {},
  }) async {
    final rows = <List<dynamic>>[
      [
        'Shop Name',
        'Owner / Manager',
        'Phone Number',
        'Location',
        'Currency',
        'Branches',
        'Product Requests Sent',
        'Registration Date',
        'Last Active',
      ],
    ];

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm');
    String fmt(dynamic iso) {
      final d = DateTime.tryParse(iso as String? ?? '')?.toLocal();
      return d == null ? '' : dateFormatter.format(d);
    }

    for (final s in shops) {
      rows.add([
        s['name'] ?? '',
        s['owner_name'] ?? '',
        s['phone'] ?? '',
        s['location'] ?? '',
        s['currency'] ?? '',
        s['branch_count'] ?? 0,
        requestCounts[s['id']] ?? 0,
        fmt(s['registered_at']),
        fmt(s['last_seen_at']),
      ]);
    }

    final csvContent = toCsv(rows);
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Shops_Directory_$timestamp.csv', csvContent, mimeType: 'text/csv');
  }

  /// Market insights product table (already anonymised by the server: every
  /// row combines at least 10 consenting shops).
  Future<XFile> exportInsightsToCsv(Map<String, dynamic> report) async {
    String pct(dynamic v) => v == null ? '' : ((v as num) * 100).toStringAsFixed(1);
    final rows = <List<dynamic>>[
      ['StockPulse market insights', 'Weeks ${report['from']} to ${report['to']}', 'County: ${report['county'] ?? 'All Kenya'}'],
      ['Each row combines at least ${report['min_shops']} shops that agreed to share anonymous totals.'],
      [],
      [
        'Barcode', 'Product', 'Brand', 'Category', 'Size', 'Shops stocking', 'Shops selling',
        'Distribution %', 'Units sold', 'Sales value', 'Median price', 'P10 price', 'P90 price',
        'Units on offer %', 'Days out of stock %', 'Days low stock %',
      ],
    ];
    for (final raw in (report['products'] as List? ?? const [])) {
      final p = (raw as Map).cast<String, dynamic>();
      rows.add([
        p['barcode'], p['name'] ?? '', p['brand'] ?? '', p['category'] ?? '', p['unit_size'] ?? '',
        p['shops'] ?? 0, p['selling_shops'] ?? 0, pct(p['distribution']), p['units'] ?? 0, p['revenue'] ?? 0,
        p['median_price'] ?? '', p['p10_price'] ?? '', p['p90_price'] ?? '',
        pct(p['promo_share']), pct(p['out_of_stock']), pct(p['low_stock']),
      ]);
    }
    final csvContent = toCsv(rows);
    final county = ('${report['county'] ?? 'Kenya'}').replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    return _saveText('Market_Insights_${county}_$timestamp.csv', csvContent, mimeType: 'text/csv');
  }

  /// Persist [content] as a file. On mobile it is written to the app
  /// documents directory; on web it is kept in memory until downloaded.
  Future<XFile> _saveText(String fileName, String content, {required String mimeType}) async {
    if (kIsWeb) {
      return XFile.fromData(
        Uint8List.fromList(utf8.encode(content)),
        name: fileName,
        mimeType: mimeType,
      );
    }
    final directory = await getApplicationDocumentsDirectory();
    final file = File('${directory.path}/$fileName');
    await file.writeAsString(content);
    return XFile(file.path, name: fileName, mimeType: mimeType);
  }

  /// Share the exported file via the native sharing sheet (mobile),
  /// or download it through the browser (web).
  Future<void> shareFile(XFile file, {String? subject}) async {
    if (kIsWeb) {
      await file.saveTo(file.name);
      return;
    }
    await SharePlus.instance.share(ShareParams(
      files: [file],
      subject: subject ?? 'StockPulse Database Export',
    ));
  }
}
