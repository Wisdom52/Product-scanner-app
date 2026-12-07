import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart';
import 'package:product_scanner_app/models/product.dart';
import 'package:product_scanner_app/models/shop.dart';
import 'package:product_scanner_app/services/database_helper.dart';
import 'package:product_scanner_app/services/store_barcode.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late DatabaseHelper db;
  late int mainId;
  late int branchId;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await databaseFactory.deleteDatabase(join(await getDatabasesPath(), 'stockpulse_products.db'));
    db = DatabaseHelper.instance;
    mainId = await db.insertShop(Shop(name: 'Mama Mboga Kiosk', ownerName: 'Wanjiku'));
    branchId = await db.insertShop(Shop(name: 'Kiosk Branch', ownerName: 'Wanjiku', parentId: mainId));
  });

  test('a store item is created, found by its barcode, edited and deleted', () async {
    final code = await db.generateStoreBarcode();
    expect(StoreBarcode.isInStoreCode(code), isTrue);

    await db.createStoreItem(
      product: Product(
        barcode: code,
        name: 'Sugar (loose)',
        brand: 'Unbranded',
        category: 'Food & Staples',
        unitSize: '½ kg',
        storeShopId: mainId,
      ),
      shopId: mainId,
      sellingPrice: 80,
      costPrice: 65,
      stockQuantity: 100,
    );

    // Scanning the code at the till finds it like any stocked product.
    final item = await db.getShopItemByBarcode(mainId, code);
    expect(item, isNotNull);
    expect(item!.productName, 'Sugar (loose)');
    expect(item.isStoreItem, isTrue);
    expect(item.stockQuantity, 100);
    expect(item.sellingPrice, 80);

    // Stock moves like any other item.
    await db.adjustShopStock(mainId, code, -3);
    expect((await db.getShopItemByBarcode(mainId, code))!.stockQuantity, 97);

    // The "Store Items" filter shows it; a branch sees the code but hasn't stocked it.
    expect((await db.getShopInventory(mainId, stockFilter: 'store_items')).map((i) => i.barcode), [code]);
    final branchView = await db.getStoreItems(mainId, branchId);
    expect(branchView.single.product.barcode, code);
    expect(branchView.single.item, isNull);

    // The same barcode can't be used twice.
    expect(
      () => db.createStoreItem(
        product: Product(barcode: code, name: 'Beans', brand: 'x', category: 'x', unitSize: '1 kg', storeShopId: mainId),
        shopId: mainId,
        sellingPrice: 150,
        stockQuantity: 1,
      ),
      throwsException,
    );

    // Edit details; the barcode stays the same.
    await db.updateStoreItem(Product(
      barcode: code,
      name: 'Sugar (loose, brown)',
      brand: 'Unbranded',
      category: 'Food & Staples',
      unitSize: '1 kg',
      storeShopId: mainId,
    ));
    final edited = await db.getShopItemByBarcode(mainId, code);
    expect(edited!.productName, 'Sugar (loose, brown)');
    expect(edited.unitSize, '1 kg');

    // Delete removes the product and its stock; the barcode stops working.
    await db.deleteStoreItem(code);
    expect(await db.getShopItemByBarcode(mainId, code), isNull);
    expect(await db.getProductByBarcode(code), isNull);
  });

  test('deleting a catalog barcode through deleteStoreItem does nothing', () async {
    await db.insertProduct(Product(
      barcode: '5901234123457',
      name: 'Catalog Soap',
      brand: 'Brand',
      category: 'Personal Care',
      unitSize: '100 g',
    ));
    await db.deleteStoreItem('5901234123457');
    expect(await db.getProductByBarcode('5901234123457'), isNotNull);
  });
}
