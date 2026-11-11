import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/barcode_strip.dart';

/// Modal bottom sheet for shop owners to look up barcodes and add/restock items.
/// Strictly enforces the rule: Product details are referenced from SQLite;
/// shop owners DO NOT fill in product details (name, brand, category, unit size).
class ShopAddStockSheet extends StatefulWidget {
  final Shop shop;
  final String initialBarcode;
  final VoidCallback? onInventoryChanged;

  const ShopAddStockSheet({
    super.key,
    required this.shop,
    required this.initialBarcode,
    this.onInventoryChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required Shop shop,
    required String barcode,
    VoidCallback? onInventoryChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ShopAddStockSheet(
        shop: shop,
        initialBarcode: barcode,
        onInventoryChanged: onInventoryChanged,
      ),
    );
  }

  @override
  State<ShopAddStockSheet> createState() => _ShopAddStockSheetState();
}

class _ShopAddStockSheetState extends State<ShopAddStockSheet> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _barcodeController;
  final _sellingPriceController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _stockQuantityController = TextEditingController(text: '10');
  final _thresholdController = TextEditingController(text: '5');
  final _shelfLocationController = TextEditingController();

  bool _isLoading = true;
  bool _isSaving = false;
  Product? _masterProduct;
  ShopItem? _existingShopItem;

  @override
  void initState() {
    super.initState();
    _barcodeController = TextEditingController(text: widget.initialBarcode);
    _lookupBarcode(widget.initialBarcode);
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _stockQuantityController.dispose();
    _thresholdController.dispose();
    _shelfLocationController.dispose();
    super.dispose();
  }

  Future<void> _lookupBarcode(String barcode) async {
    setState(() {
      _isLoading = true;
      _masterProduct = null;
      _existingShopItem = null;
    });

    final trimmed = barcode.trim();
    if (trimmed.isEmpty) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      // 1. Reference master product from central SQLite table
      final product = await DatabaseHelper.instance.getProductByBarcode(trimmed);

      // 2. Check if already in this shop's inventory
      ShopItem? shopItem;
      if (product != null) {
        shopItem = await DatabaseHelper.instance.getShopItemByBarcode(widget.shop.id!, trimmed);
        if (shopItem != null) {
          _sellingPriceController.text = shopItem.sellingPrice.toStringAsFixed(0);
          _costPriceController.text = shopItem.costPrice > 0 ? shopItem.costPrice.toStringAsFixed(0) : '';
          _stockQuantityController.text = shopItem.stockQuantity.toString();
          _thresholdController.text = shopItem.lowStockThreshold.toString();
          _shelfLocationController.text = shopItem.shelfLocation;
        }
      }

      if (mounted) {
        setState(() {
          _masterProduct = product;
          _existingShopItem = shopItem;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _saveShopInventory() async {
    if (_masterProduct == null) return;
    if (!_formKey.currentState!.validate()) return;

    final sellingPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
    final costPrice = double.tryParse(_costPriceController.text.trim()) ?? 0.0;
    final stockQty = int.tryParse(_stockQuantityController.text.trim()) ?? 0;
    final threshold = int.tryParse(_thresholdController.text.trim()) ?? 5;
    final shelf = _shelfLocationController.text.trim();

    if (sellingPrice <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a valid selling price')),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      await DatabaseHelper.instance.setShopInventoryItem(
        shopId: widget.shop.id!,
        barcode: _masterProduct!.barcode,
        sellingPrice: sellingPrice,
        costPrice: costPrice,
        stockQuantity: stockQty,
        lowStockThreshold: threshold,
        shelfLocation: shelf,
      );

      widget.onInventoryChanged?.call();

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _existingShopItem != null
                  ? 'Updated "${_masterProduct!.name}" in your shop!'
                  : 'Added "${_masterProduct!.name}" to your shop inventory!',
            ),
            backgroundColor: AppColors.tagGreenText,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save stock: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  void _quickAddStock(int amount) {
    final current = int.tryParse(_stockQuantityController.text) ?? 0;
    setState(() {
      _stockQuantityController.text = (current + amount).toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final keyboardSpace = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + keyboardSpace),
      child: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.borderDefault,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Title Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.tagVioletBg,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.qr_code_scanner, color: AppColors.secondary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Shop Inventory Lookup',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Referenced from central SQLite database',
                            style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Barcode Input / Search Bar
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _barcodeController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        hintText: 'Enter or scan barcode...',
                        prefixIcon: const Icon(Icons.dialpad, size: 20),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onFieldSubmitted: (v) => _lookupBarcode(v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _lookupBarcode(_barcodeController.text),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Find', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_isLoading) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: CircularProgressIndicator(),
                  ),
                ),
              ] else if (_masterProduct == null) ...[
                // CASE 1: PRODUCT NOT FOUND IN CENTRAL DATABASE
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.tagCoralBg,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.3)),
                  ),
                  child: Column(
                    children: [
                      const Icon(Icons.warning_amber_rounded, color: AppColors.primary, size: 40),
                      const SizedBox(height: 10),
                      const Text(
                        'Product Not Found in Central Catalog',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Barcode "${_barcodeController.text}" is not registered in the central SQLite product database.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.textPrimary),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.lock_outline, size: 16, color: AppColors.textMuted),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Shop owners cannot create master product details. Only an Administrator can add items to the central catalog.',
                                style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () {
                                _barcodeController.clear();
                                setState(() => _masterProduct = null);
                              },
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(color: AppColors.primary),
                                foregroundColor: AppColors.primary,
                              ),
                              child: const Text('Try Another Barcode'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: ElevatedButton(
                              onPressed: () {
                                Navigator.pop(context);
                                AppModeService.instance.switchToAdmin();
                              },
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: Colors.white,
                              ),
                              child: const Text('Switch to Admin', style: TextStyle(fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // CASE 2: MATCHED IN CENTRAL DATABASE
                // Master Product Details (LOCKED / READ-ONLY)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.borderDefault),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.tagGreenBg,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.check_circle_rounded, size: 14, color: AppColors.tagGreenText),
                                SizedBox(width: 4),
                                Text(
                                  'CENTRAL CATALOG MATCH (LOCKED)',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.tagGreenText,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Text(
                            _masterProduct!.category,
                            style: const TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _masterProduct!.name,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Text(
                            'Brand: ${_masterProduct!.brand}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '•  Size: ${_masterProduct!.unitSize}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      BarcodeStrip(barcode: _masterProduct!.barcode),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Shop Owner Retail Inputs
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'YOUR SHOP PRICING & STOCK',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.secondary,
                            ),
                          ),
                          const Spacer(),
                          if (_existingShopItem != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppColors.tagAmberBg,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Currently: ${_existingShopItem!.stockQuantity} in stock',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.tagAmberText,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Selling Price & Cost Price
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Selling Price (${widget.shop.currency}) *',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _sellingPriceController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 150',
                                    prefixText: '${widget.shop.currency} ',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Cost / Buy Price (${widget.shop.currency})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _costPriceController,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 120',
                                    prefixText: '${widget.shop.currency} ',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Stock Quantity & Quick Restock
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Stock Units in Hand *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _stockQuantityController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 24',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Low Stock Alert At', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: _thresholdController,
                                  keyboardType: TextInputType.number,
                                  decoration: InputDecoration(
                                    hintText: 'e.g. 5',
                                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Quick Add buttons
                      Row(
                        children: [
                          const Text('Quick Add: ', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                          const SizedBox(width: 6),
                          ...[5, 10, 20, 50].map((amt) => Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: InkWell(
                                  onTap: () => _quickAddStock(amt),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: AppColors.tagVioletBg,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '+$amt',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.secondary,
                                      ),
                                    ),
                                  ),
                                ),
                              )),
                        ],
                      ),
                      const SizedBox(height: 14),

                      // Shelf / Location
                      const Text('Shelf / Aisle Location (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _shelfLocationController,
                        decoration: InputDecoration(
                          hintText: 'e.g. Front Aisle, Shelf 2B',
                          prefixIcon: const Icon(Icons.shelves, size: 18),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Submit Button
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _saveShopInventory,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                                )
                              : const Icon(Icons.check_rounded),
                          label: Text(
                            _existingShopItem != null
                                ? 'Update Stock & Price'
                                : 'Save to My Shop Inventory',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.secondary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
