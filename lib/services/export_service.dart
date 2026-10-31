import 'dart:convert';
import 'dart:io';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/product.dart';
import 'database_helper.dart';

/// Service for exporting and backing up the locally stored product database.
class ExportService {
  static final ExportService instance = ExportService._();
  ExportService._();

  /// Generate a CSV file from all products in the database and return the saved File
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

  /// Share the exported file via native Android sharing sheet
  Future<void> shareFile(File file, {String? subject}) async {
    final xFile = XFile(file.path);
    await Share.shareXFiles(
      [xFile],
      subject: subject ?? 'StockPulse Product Database Export',
    );
  }
}
