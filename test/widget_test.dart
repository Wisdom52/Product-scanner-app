import 'package:flutter_test/flutter_test.dart';
import 'package:product_scanner_app/models/cart_item.dart';
import 'package:product_scanner_app/models/product.dart';
import 'package:product_scanner_app/models/sale.dart';
import 'package:product_scanner_app/models/shop.dart';
import 'package:product_scanner_app/models/shop_item.dart';
import 'package:product_scanner_app/services/database_helper.dart';
import 'package:product_scanner_app/services/import_service.dart';

void main() {
  group('Master Product Model Tests', () {
    test('Product model serialization test', () {
      final product = Product(
        barcode: '1234567890123',
        name: 'Test Milk',
        brand: 'Test Brand',
        category: 'Dairy',
        unitSize: '500 ml',
      );

      final map = product.toMap();
      expect(map['barcode'], '1234567890123');
      expect(map['name'], 'Test Milk');

      final reconstructed = Product.fromMap(map);
      expect(reconstructed.name, 'Test Milk');
      expect(reconstructed.brand, 'Test Brand');
      expect(reconstructed.category, 'Dairy');
    });
  });

  group('Shop Model Tests', () {
    test('Shop model serialization test', () {
      final shop = Shop(
        name: 'Test Mart',
        ownerName: 'Jane Doe',
        phone: '+254700000000',
        location: 'Nairobi',
        currency: 'KES',
      );

      final map = shop.toMap();
      expect(map['name'], 'Test Mart');
      expect(map['owner_name'], 'Jane Doe');
      expect(map['currency'], 'KES');

      final reconstructed = Shop.fromMap(map);
      expect(reconstructed.ownerName, 'Jane Doe');
      expect(reconstructed.currency, 'KES');
    });

    test('Shop copyWith test', () {
      final shop = Shop(
        id: 1,
        name: 'Old Mart',
        ownerName: 'Jane Doe',
      );

      final updated = shop.copyWith(name: 'New Mart');
      expect(updated.id, 1);
      expect(updated.name, 'New Mart');
      expect(updated.ownerName, 'Jane Doe');
    });
  });

  group('ShopItem Model Tests', () {
    test('ShopItem serialization and joined fields test', () {
      final item = ShopItem(
        shopId: 1,
        barcode: '6161100000001',
        sellingPrice: 150.0,
        costPrice: 120.0,
        stockQuantity: 4,
        lowStockThreshold: 5,
        shelfLocation: 'A1',
        productName: 'Fresh Whole Milk',
        brand: 'Brookside',
        category: 'Dairy',
        unitSize: '500 ml',
      );

      expect(item.isLowStock, isTrue);
      expect(item.isOutOfStock, isFalse);

      final outOfStock = item.copyWith(stockQuantity: 0);
      expect(outOfStock.isOutOfStock, isTrue);
      expect(outOfStock.isLowStock, isFalse);

      final map = item.toMap();
      expect(map['selling_price'], 150.0);
      expect(map['stock_quantity'], 4);
    });
  });

  group('POS Cart and Sale Model Tests', () {
    test('CartItem subtotal and total cost calculation', () {
      final shopItem = ShopItem(
        shopId: 1,
        barcode: '111',
        sellingPrice: 80.0,
        costPrice: 60.0,
        stockQuantity: 20,
        productName: 'Bread',
        brand: 'Festive',
        category: 'Bakery',
        unitSize: '400g',
      );

      final cartItem = CartItem(shopItem: shopItem, quantity: 3);
      expect(cartItem.subtotal, 240.0);
      expect(cartItem.totalCost, 180.0);
    });

    test('Sale profit and serialization test', () {
      final sale = Sale(
        id: 1,
        shopId: 1,
        receiptNumber: 'RCP-20261110-001',
        totalAmount: 1000.0,
        totalCost: 750.0,
        itemsCount: 5,
        paymentMethod: 'M-Pesa',
      );

      expect(sale.profit, 250.0);

      final map = sale.toMap();
      expect(map['receipt_number'], 'RCP-20261110-001');
      expect(map['payment_method'], 'M-Pesa');

      final reconstructed = Sale.fromMap(map);
      expect(reconstructed.profit, 250.0);
      expect(reconstructed.itemsCount, 5);
    });

    test('SaleItem serialization test', () {
      final saleItem = SaleItem(
        saleId: 1,
        barcode: '111',
        productName: 'Bread',
        unitSize: '400g',
        quantity: 2,
        unitPrice: 80.0,
        subtotal: 160.0,
      );

      final map = saleItem.toMap();
      expect(map['subtotal'], 160.0);

      final reconstructed = SaleItem.fromMap(map);
      expect(reconstructed.productName, 'Bread');
      expect(reconstructed.subtotal, 160.0);
    });
  });

  group('Import Service Tests', () {
    test('Parse standard CSV content successfully', () {
      const csv = '''Barcode,Product Name,Brand,Product Category,Unit / Package Size
1001,Salted Butter,Brookside,Dairy,250g
1002,Drinking Chocolate,Cadbury,Beverages,500g''';

      final result = ImportService.instance.parseCsv(csv);
      expect(result.products.length, 2);
      expect(result.products[0].barcode, '1001');
      expect(result.products[0].name, 'Salted Butter');
      expect(result.products[0].brand, 'Brookside');
      expect(result.products[0].category, 'Dairy');
      expect(result.products[0].unitSize, '250g');

      expect(result.products[1].barcode, '1002');
      expect(result.products[1].name, 'Drinking Chocolate');
    });

    test('Parse sample CSV template without errors', () {
      final result = ImportService.instance.parseCsv(ImportService.sampleCsvTemplate);
      expect(result.products.length, 10);
      expect(result.warnings.isEmpty, isTrue);
    });

    test('Parse JSON array format successfully', () {
      const jsonStr = '''[
        {"barcode": "2001", "name": "Apple Juice", "brand": "Del Monte", "category": "Beverages", "unit_size": "1L"},
        {"barcode": "2002", "name": "Orange Juice", "brand": "Del Monte", "category": "Beverages", "unit_size": "1L"}
      ]''';

      final result = ImportService.instance.parseJson(jsonStr);
      expect(result.products.length, 2);
      expect(result.products[0].barcode, '2001');
      expect(result.products[0].name, 'Apple Juice');
      expect(result.products[1].barcode, '2002');
    });

    test('Parse JSON export wrapper format successfully', () {
      const jsonStr = '''{
        "total_products": 1,
        "products": [
          {"barcode": "3001", "name": "Instant Noodles", "brand": "Indomie", "category": "Grains", "unit_size": "120g"}
        ]
      }''';

      final result = ImportService.instance.parseJson(jsonStr);
      expect(result.products.length, 1);
      expect(result.products[0].barcode, '3001');
      expect(result.products[0].name, 'Instant Noodles');
    });

    test('ImportResult getters test', () {
      const resSuccess = ImportResult(
        totalRows: 5,
        insertedCount: 4,
        updatedCount: 1,
        skippedCount: 0,
        errorMessages: [],
      );
      expect(resSuccess.isSuccess, isTrue);

      const resFail = ImportResult(
        totalRows: 2,
        insertedCount: 0,
        updatedCount: 0,
        skippedCount: 0,
        errorMessages: ['Corrupt file'],
      );
      expect(resFail.isSuccess, isFalse);
    });
  });
}
