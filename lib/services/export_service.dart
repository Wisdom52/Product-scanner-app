import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'database_helper.dart';

/// Service for exporting and backing up the locally stored product database and shop records.
class ExportService {
  static final ExportService instance = ExportService._();
  ExportService._();

  /// Generate a CSV file from all master products in the database
  Future<File> exportToCsv() async {
    final products = await DatabaseHelper.instance.getProducts();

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

    final csvContent = const ListToCsvConverter().convert(rows);

    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${directory.path}/Product_Database_$timestamp.csv');

    await file.writeAsString(csvContent);
    return file;
  }

  /// Generate a JSON backup file of all products
  Future<File> exportToJson() async {
    final products = await DatabaseHelper.instance.getProducts();
    final dataList = products.map((p) => p.toMap()).toList();

    final jsonContent = const JsonEncoder.withIndent('  ').convert({
      'app': 'StockPulse Product Scanner',
      'exported_at': DateTime.now().toIso8601String(),
      'total_products': products.length,
      'products': dataList,
    });

    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${directory.path}/Product_Database_Backup_$timestamp.json');

    await file.writeAsString(jsonContent);
    return file;
  }

  /// Export a Shop's inventory report to CSV
  Future<File> exportShopInventoryToCsv(int shopId, String shopName) async {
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

    final csvContent = const ListToCsvConverter().convert(rows);
    final directory = await getApplicationDocumentsDirectory();
    final safeShopName = shopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${directory.path}/Inventory_${safeShopName}_$timestamp.csv');

    await file.writeAsString(csvContent);
    return file;
  }

  /// Export a Shop's sales transaction log to CSV
  Future<File> exportShopSalesToCsv(int shopId, String shopName) async {
    final sales = await DatabaseHelper.instance.getShopSales(shopId, limit: 200);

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

    final csvContent = const ListToCsvConverter().convert(rows);
    final directory = await getApplicationDocumentsDirectory();
    final safeShopName = shopName.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${directory.path}/Sales_${safeShopName}_$timestamp.csv');

    await file.writeAsString(csvContent);
    return file;
  }

  /// Export a directory summary of all registered shops to CSV
  Future<File> exportAllShopsOverviewToCsv() async {
    final shops = await DatabaseHelper.instance.getShops();

    final List<List<dynamic>> rows = [];
    rows.add([
      'Shop ID',
      'Shop Name',
      'Owner / Manager',
      'Phone Number',
      'Location',
      'Currency',
      'Total Items Stocked',
      'Total Units',
      'Inventory Value',
      'Registration Date',
    ]);

    final dateFormatter = DateFormat('yyyy-MM-dd HH:mm');

    for (final s in shops) {
      final metrics = await DatabaseHelper.instance.getShopMetrics(s.id!);
      rows.add([
        s.id,
        s.name,
        s.ownerName,
        s.phone,
        s.location,
        s.currency,
        metrics['total_products'] ?? 0,
        metrics['total_units'] ?? 0,
        metrics['inventory_value'] ?? 0.0,
        dateFormatter.format(s.createdAt),
      ]);
    }

    final csvContent = const ListToCsvConverter().convert(rows);
    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateFormat('yyyyMMdd_HHmmss').format(DateTime.now());
    final file = File('${directory.path}/Shops_Directory_$timestamp.csv');

    await file.writeAsString(csvContent);
    return file;
  }

  /// Share the exported file via native Android sharing sheet
  Future<void> shareFile(File file, {String? subject}) async {
    final xFile = XFile(file.path);
    await Share.shareXFiles(
      [xFile],
      subject: subject ?? 'StockPulse Database Export',
    );
  }
}
