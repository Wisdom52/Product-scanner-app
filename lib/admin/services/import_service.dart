import 'dart:convert';
import 'package:cross_file/cross_file.dart';
import 'package:csv/csv.dart';
import 'package:file_picker/file_picker.dart';
import '../../models/product.dart';
import '../../services/database_helper.dart' show ImportResult;
import '../../services/export_service.dart';
import 'catalog_service.dart';

/// Result summary of an external file pick and parse operation
class ParsedImportData {
  final String fileName;
  final String fileType; // 'CSV' or 'JSON'
  final List<Product> products;
  final List<String> warnings;

  ParsedImportData({
    required this.fileName,
    required this.fileType,
    required this.products,
    required this.warnings,
  });
}

/// Service handling parsing and ingestion of external product records into SQLite.
class ImportService {
  static final ImportService instance = ImportService._();
  ImportService._();

  /// Standard CSV template for administrators to reference or test
  static const String sampleCsvTemplate = '''Barcode,Product Name,Brand,Product Category,Unit / Package Size
6161100000018,Brookside Dairy Fresh Whole Milk,Brookside,Dairy,500 ml
6161100000025,Dawa ya Meno Triple Action Toothpaste,Colgate,Personal Care,140 g
6161100000032,Sunlight Extra Lemon Detergent Powder,Sunlight,Household & Cleaning,1 kg
6161100000049,Ketepa Pride Pure Black Tea Bags,Ketepa,Beverages,50 Bags
6161100000056,Festive Sweet Sliced White Bread,Festive,Bakery & Grains,400 g
6161100000063,Pembe Premium Fortified Maize Flour,Pembe,Flour & Cooking,2 kg
6161100000070,Kapa Rina Pure Vegetable Cooking Oil,Kapa Oil,Oils & Fats,1 Litre
6161100000087,Top Fry Refined Cooking Oil,Menengai,Oils & Fats,500 ml
6161100000094,Royco Mchuzi Mix Spicy Beef Seasoning,Royco,Condiments & Spices,200 g
6161100000100,Geisha Long Lasting Honey & Fragrance Soap,Geisha,Personal Care,225 g''';

  /// Standard JSON template for administrators to reference or test
  static const String sampleJsonTemplate = '''[
  {
    "barcode": "6161100000018",
    "name": "Brookside Dairy Fresh Whole Milk",
    "brand": "Brookside",
    "category": "Dairy",
    "unit_size": "500 ml"
  },
  {
    "barcode": "6161100000025",
    "name": "Colgate Triple Action Toothpaste",
    "brand": "Colgate",
    "category": "Personal Care",
    "unit_size": "140 g"
  },
  {
    "barcode": "6161100000032",
    "name": "Sunlight Lemon Detergent Powder",
    "brand": "Sunlight",
    "category": "Household & Cleaning",
    "unit_size": "1 kg"
  }
]''';

  /// Pick an external file (.csv, .json, .txt) using native system document picker
  Future<ParsedImportData?> pickAndParseFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv', 'json', 'txt'],
      withData: true,
    );

    if (result == null || result.files.isEmpty) {
      return null;
    }

    final file = result.files.first;
    String content = '';

    if (file.bytes != null) {
      content = utf8.decode(file.bytes!);
    } else if (file.path != null) {
      content = await XFile(file.path!).readAsString();
    }

    if (content.trim().isEmpty) {
      throw Exception('The selected file is empty.');
    }

    final ext = (file.extension ?? '').toLowerCase();
    final fileName = file.name;

    if (ext == 'json' || content.trim().startsWith('[') || content.trim().startsWith('{')) {
      final parsed = parseJson(content);
      return ParsedImportData(
        fileName: fileName,
        fileType: 'JSON',
        products: parsed.products,
        warnings: parsed.warnings,
      );
    } else {
      // Default to CSV / Delimited text
      final parsed = parseCsv(content);
      return ParsedImportData(
        fileName: fileName,
        fileType: 'CSV',
        products: parsed.products,
        warnings: parsed.warnings,
      );
    }
  }

  /// Parse CSV string with flexible column matching
  ({List<Product> products, List<String> warnings}) parseCsv(String csvString) {
    final warnings = <String>[];
    final products = <Product>[];

    // Detect delimiter: semicolon, tab, or comma
    String delimiter = ',';
    final firstLine = csvString.split(RegExp(r'\r?\n')).firstWhere((l) => l.trim().isNotEmpty, orElse: () => '');
    if (firstLine.contains('\t')) {
      delimiter = '\t';
    } else if (firstLine.contains(';') && !firstLine.contains(',')) {
      delimiter = ';';
    }

    final rows = CsvToListConverter(
      fieldDelimiter: delimiter,
      eol: '\n',
      shouldParseNumbers: false,
    ).convert(csvString.replaceAll('\r\n', '\n').replaceAll('\r', '\n'))
        // Files exported by StockPulse protect cells from spreadsheet
        // formulas with a leading ' — remove it again.
        .map((r) => [for (final c in r) c is String ? ExportService.csvUnsafe(c) : c])
        .toList();

    if (rows.isEmpty) {
      return (products: products, warnings: ['CSV file contains no readable rows.']);
    }

    // Identify header row
    final headerRow = rows.first.map((e) => e.toString().trim().toLowerCase()).toList();

    int barcodeIdx = -1;
    int nameIdx = -1;
    int brandIdx = -1;
    int categoryIdx = -1;
    int unitSizeIdx = -1;

    for (int i = 0; i < headerRow.length; i++) {
      final h = headerRow[i];
      if (barcodeIdx == -1 && (h == 'barcode' || h == 'code' || h == 'upc' || h == 'ean' || h == 'sku' || h.contains('barcode'))) {
        barcodeIdx = i;
      } else if (nameIdx == -1 && (h == 'product name' || h == 'product_name' || h == 'name' || h == 'title' || h == 'item name' || h == 'description')) {
        nameIdx = i;
      } else if (brandIdx == -1 && (h == 'brand' || h == 'manufacturer' || h == 'make')) {
        brandIdx = i;
      } else if (categoryIdx == -1 && (h == 'category' || h == 'product category' || h == 'department' || h == 'type')) {
        categoryIdx = i;
      } else if (unitSizeIdx == -1 && (h.contains('unit') || h.contains('size') || h.contains('package') || h == 'weight' || h == 'volume')) {
        unitSizeIdx = i;
      }
    }

    bool hasHeader = barcodeIdx != -1 || nameIdx != -1;
    int startRow = hasHeader ? 1 : 0;

    // Fallback if no header detected: assume positional order:
    // 0: Barcode, 1: Name, 2: Brand, 3: Category, 4: Unit Size
    if (!hasHeader) {
      barcodeIdx = 0;
      nameIdx = headerRow.length > 1 ? 1 : -1;
      brandIdx = headerRow.length > 2 ? 2 : -1;
      categoryIdx = headerRow.length > 3 ? 3 : -1;
      unitSizeIdx = headerRow.length > 4 ? 4 : -1;
      warnings.add('No header detected; assuming columns: Barcode, Name, Brand, Category, Unit Size.');
    }

    if (barcodeIdx == -1) {
      throw Exception('Could not identify a "Barcode" column in CSV.');
    }
    if (nameIdx == -1) {
      throw Exception('Could not identify a "Product Name" column in CSV.');
    }

    for (int r = startRow; r < rows.length; r++) {
      final row = rows[r];
      if (row.isEmpty || row.every((c) => c.toString().trim().isEmpty)) {
        continue; // skip blank row
      }

      final rawBarcode = (barcodeIdx < row.length ? row[barcodeIdx].toString() : '').trim();
      final rawName = (nameIdx < row.length ? row[nameIdx].toString() : '').trim();
      final rawBrand = (brandIdx != -1 && brandIdx < row.length ? row[brandIdx].toString() : '').trim();
      final rawCategory = (categoryIdx != -1 && categoryIdx < row.length ? row[categoryIdx].toString() : '').trim();
      final rawUnitSize = (unitSizeIdx != -1 && unitSizeIdx < row.length ? row[unitSizeIdx].toString() : '').trim();

      if (rawBarcode.isEmpty) {
        warnings.add('Row ${r + 1} skipped: missing barcode.');
        continue;
      }
      if (rawName.isEmpty) {
        warnings.add('Row ${r + 1} skipped (Barcode: $rawBarcode): missing product name.');
        continue;
      }

      products.add(
        Product(
          barcode: rawBarcode,
          name: rawName,
          brand: rawBrand.isNotEmpty ? rawBrand : 'General',
          category: rawCategory.isNotEmpty ? rawCategory : 'Other',
          unitSize: rawUnitSize.isNotEmpty ? rawUnitSize : 'Standard',
        ),
      );
    }

    return (products: products, warnings: warnings);
  }

  /// Parse JSON string (handles array of products or object with products list)
  ({List<Product> products, List<String> warnings}) parseJson(String jsonString) {
    final warnings = <String>[];
    final products = <Product>[];

    final dynamic decoded = json.decode(jsonString);
    List<dynamic> list = [];

    if (decoded is List) {
      list = decoded;
    } else if (decoded is Map<String, dynamic>) {
      if (decoded['products'] is List) {
        list = decoded['products'] as List<dynamic>;
      } else if (decoded['data'] is List) {
        list = decoded['data'] as List<dynamic>;
      } else if (decoded['items'] is List) {
        list = decoded['items'] as List<dynamic>;
      } else {
        throw Exception('JSON object must contain a "products", "data", or "items" list.');
      }
    } else {
      throw Exception('Invalid JSON structure: expected a JSON Array or Object.');
    }

    for (int i = 0; i < list.length; i++) {
      final item = list[i];
      if (item is! Map) {
        warnings.add('Item #$i is not a valid JSON object.');
        continue;
      }

      final barcode = (item['barcode'] ?? item['code'] ?? item['upc'] ?? item['ean'] ?? '').toString().trim();
      final name = (item['name'] ?? item['product_name'] ?? item['title'] ?? item['item_name'] ?? '').toString().trim();
      final brand = (item['brand'] ?? item['manufacturer'] ?? 'General').toString().trim();
      final category = (item['category'] ?? item['product_category'] ?? 'Other').toString().trim();
      final unitSize = (item['unit_size'] ?? item['unitSize'] ?? item['size'] ?? item['package_size'] ?? 'Standard').toString().trim();

      if (barcode.isEmpty) {
        warnings.add('Item #$i skipped: missing barcode.');
        continue;
      }
      if (name.isEmpty) {
        warnings.add('Item #$i (Barcode: $barcode) skipped: missing product name.');
        continue;
      }

      products.add(
        Product(
          barcode: barcode,
          name: name,
          brand: brand.isNotEmpty ? brand : 'General',
          category: category.isNotEmpty ? category : 'Other',
          unitSize: unitSize.isNotEmpty ? unitSize : 'Standard',
        ),
      );
    }

    return (products: products, warnings: warnings);
  }

  /// Execute SQLite batch import with optional overwrite of existing barcodes
  Future<ImportResult> executeImport({
    required List<Product> products,
    required bool overwriteExisting,
  }) async {
    return await CatalogService.instance.importProductsBatch(
      products,
      overwriteExisting: overwriteExisting,
    );
  }
}

