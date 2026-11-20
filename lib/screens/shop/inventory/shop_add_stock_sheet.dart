import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/barcode_not_found_dialog.dart';
import '../../../widgets/barcode_strip.dart';

/// Modal bottom sheet for shop owners to set retail prices and stock quantity
/// for an item that has been scanned via the barcode scanner.
/// Product details (name, brand, category, unit size) are strictly referenced from SQLite.
class ShopAddStockSheet extends StatefulWidget {
  final Shop shop;
  final String barcode;
  final VoidCallback? onInventoryChanged;

  const ShopAddStockSheet({
    super.key,
    required this.shop,
    required this.barcode,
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
        barcode: barcode,
        onInventoryChanged: onInventoryChanged,
      ),
    );
  }

  @override
  State<ShopAddStockSheet> createState() => _ShopAddStockSheetState();
}

class _ShopAddStockSheetState extends State<ShopAddStockSheet> {
  final _formKey = GlobalKey<FormState>();
  final _sellingPriceController = TextEditingController();
  final _costPriceController = TextEditingController();
  final _discountPriceController = TextEditingController();
  final _offerLabelController = TextEditingController();
  final _stockQuantityController = TextEditingController(text: '10');
  final _thresholdController = TextEditingController(text: '5');
  final _shelfLocationController = TextEditingController();

  bool _isOfferActive = false;
  bool _isLoading = true;
  bool _isSaving = false;
  Product? _masterProduct;
  ShopItem? _existingShopItem;

  @override
  void initState() {
    super.initState();
    _loadProduct(widget.barcode);
  }

  @override
  void dispose() {
    _sellingPriceController.dispose();
    _costPriceController.dispose();
    _discountPriceController.dispose();
    _offerLabelController.dispose();
    _stockQuantityController.dispose();
    _thresholdController.dispose();
    _shelfLocationController.dispose();
    super.dispose();
  }

  Future<void> _loadProduct(String barcode) async {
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
          _costPriceController.text =
              shopItem.costPrice > 0 ? shopItem.costPrice.toStringAsFixed(0) : '';
          _discountPriceController.text = shopItem.discountPrice != null && shopItem.discountPrice! > 0
              ? shopItem.discountPrice!.toStringAsFixed(0)
              : '';
          _offerLabelController.text = shopItem.offerLabel ?? '';
          _isOfferActive = shopItem.isOfferActive;
          _stockQuantityController.text = shopItem.stockQuantity.toString();
          _thresholdController.text = shopItem.lowStockThreshold.toString();
          _shelfLocationController.text = shopItem.shelfLocation;
        } else {
          _sellingPriceController.text = '';
          _costPriceController.text = '';
          _discountPriceController.text = '';
          _offerLabelController.text = '';
          _isOfferActive = false;
          _stockQuantityController.text = '10';
          _thresholdController.text = '5';
          _shelfLocationController.text = '';
        }
      }

      if (mounted) {
        setState(() {
          _masterProduct = product;
          _existingShopItem = shopItem;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveShopInventory() async {
    if (!_formKey.currentState!.validate() || _masterProduct == null) return;

    final sellingPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
    final costPrice = double.tryParse(_costPriceController.text.trim()) ?? 0.0;
    final discountVal = _isOfferActive ? double.tryParse(_discountPriceController.text.trim()) : null;
    final offerLabel = _isOfferActive && _offerLabelController.text.trim().isNotEmpty
        ? _offerLabelController.text.trim()
        : null;
    final isOfferActive = _isOfferActive && (discountVal != null && discountVal > 0 && discountVal < sellingPrice);
    final stockQty = int.tryParse(_stockQuantityController.text.trim()) ?? 0;
    final threshold = int.tryParse(_thresholdController.text.trim()) ?? 5;
    final shelf = _shelfLocationController.text.trim();

    setState(() => _isSaving = true);

    try {
      await DatabaseHelper.instance.setShopInventoryItem(
        shopId: widget.shop.id!,
        barcode: _masterProduct!.barcode,
        sellingPrice: sellingPrice,
        costPrice: costPrice,
        discountPrice: discountVal,
        isOfferActive: isOfferActive,
        offerLabel: offerLabel,
        stockQuantity: stockQty,
        lowStockThreshold: threshold,
        shelfLocation: shelf,
      );

      widget.onInventoryChanged?.call();

      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _existingShopItem != null
                ? 'Updated "${_masterProduct!.name}" stock & price!'
                : 'Added "${_masterProduct!.name}" to shop inventory!',
          ),
          backgroundColor: AppColors.emeraldPrimary,
        ),
      );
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
              // Drag handle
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
                          color: const Color(0xFFEFF4FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.inventory_2_rounded, color: AppColors.emeraldPrimary, size: 20),
                      ),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _existingShopItem != null ? 'Restock Item' : 'Stock Product',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          const Text(
                            'Referenced from SQLite database',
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

              if (_isLoading) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 30),
                    child: CircularProgressIndicator(color: AppColors.emeraldPrimary),
                  ),
                ),
              ] else if (_masterProduct == null) ...[
                // PRODUCT NOT FOUND
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.borderDefault),
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFFEF4444), size: 26),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Barcode Not Found',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Barcode "${widget.barcode}" was not found in your catalog.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final product = await BarcodeNotFoundDialog.show(
                              context,
                              barcode: widget.barcode,
                              shop: widget.shop,
                              onProductAdded: (p) {
                                widget.onInventoryChanged?.call();
                              },
                            );
                            if (product != null && mounted) {
                              _loadProduct(widget.barcode);
                            }
                          },
                          icon: const Icon(Icons.cloud_outlined, size: 18),
                          label: const Text('Check Online Database', style: TextStyle(fontWeight: FontWeight.w700)),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.emeraldPrimary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ] else ...[
                // PRODUCT MATCHED IN SQLITE
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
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
                              color: const Color(0xFFEFF4FF),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Row(
                              children: [
                                Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF007952)),
                                SizedBox(width: 4),
                                Text(
                                  'DATABASE MATCH',
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF007952),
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
                              color: AppColors.emeraldPrimary,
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

                // Retail Inputs Form
                Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'SHOP PRICING & STOCK',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.5,
                              color: AppColors.emeraldPrimary,
                            ),
                          ),
                          const Spacer(),
                          if (_existingShopItem != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Currently: ${_existingShopItem!.stockQuantity} in stock',
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFB45309),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Selling Price & Cost Price
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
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
                                  onChanged: (_) {
                                    if (_isOfferActive) setState(() {});
                                  },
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

                      // Special Offer / Discount Section
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: _isOfferActive ? const Color(0xFFFFF7ED) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _isOfferActive ? const Color(0xFFFDBA74) : AppColors.borderDefault,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.local_offer_rounded,
                                      size: 18,
                                      color: _isOfferActive ? const Color(0xFFEA580C) : AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      'Set Offer / Discount Price',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: _isOfferActive ? const Color(0xFFC2410C) : AppColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                Switch.adaptive(
                                  value: _isOfferActive,
                                  activeTrackColor: const Color(0xFFEA580C),
                                  onChanged: (val) {
                                    setState(() {
                                      _isOfferActive = val;
                                      if (!val) {
                                        _discountPriceController.clear();
                                        _offerLabelController.clear();
                                      }
                                    });
                                  },
                                ),
                              ],
                            ),
                            if (_isOfferActive) ...[
                              const Divider(height: 16),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Discounted / Offer Price (${widget.shop.currency}) *',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          controller: _discountPriceController,
                                          keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                          decoration: InputDecoration(
                                            hintText: 'e.g. 130',
                                            prefixText: '${widget.shop.currency} ',
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                            fillColor: Colors.white,
                                            filled: true,
                                          ),
                                          onChanged: (_) => setState(() {}),
                                          validator: (v) {
                                            if (!_isOfferActive) return null;
                                            if (v == null || v.trim().isEmpty) return 'Enter offer price';
                                            final d = double.tryParse(v.trim());
                                            final sp = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
                                            if (d == null || d <= 0) return 'Must be > 0';
                                            if (sp > 0 && d >= sp) return 'Must be < regular price';
                                            return null;
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Offer Tag / Label (Optional)',
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                                        ),
                                        const SizedBox(height: 6),
                                        TextFormField(
                                          controller: _offerLabelController,
                                          decoration: InputDecoration(
                                            hintText: 'e.g. Flash Sale',
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                            fillColor: Colors.white,
                                            filled: true,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),

                              // Quick % Discount Pills
                              const Text(
                                'Quick Discount %:',
                                style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                              const SizedBox(height: 6),
                              Builder(
                                builder: (context) {
                                  final regPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
                                  return Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: [5, 10, 15, 20, 25, 30].map((pct) {
                                      return InkWell(
                                        onTap: () {
                                          if (regPrice > 0) {
                                            final calculated = (regPrice * (1.0 - (pct / 100.0))).roundToDouble();
                                            setState(() {
                                              _discountPriceController.text = calculated.toStringAsFixed(0);
                                            });
                                          } else {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              const SnackBar(
                                                content: Text('Please enter Selling Price first'),
                                                duration: Duration(milliseconds: 1500),
                                              ),
                                            );
                                          }
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: Colors.white,
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: const Color(0xFFFDBA74)),
                                          ),
                                          child: Text(
                                            '$pct% OFF',
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFFC2410C),
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  );
                                },
                              ),
                              const SizedBox(height: 10),

                              // Savings preview
                              Builder(
                                builder: (context) {
                                  final regPrice = double.tryParse(_sellingPriceController.text.trim()) ?? 0.0;
                                  final discPrice = double.tryParse(_discountPriceController.text.trim()) ?? 0.0;
                                  if (regPrice > 0 && discPrice > 0 && discPrice < regPrice) {
                                    final savings = regPrice - discPrice;
                                    final pct = (savings / regPrice) * 100;
                                    return Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: AppColors.tagGreenBg,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.check_circle_outline, size: 14, color: AppColors.tagGreenText),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Customer saves ${widget.shop.currency} ${savings.toStringAsFixed(0)} (${pct.toStringAsFixed(0)}% OFF)',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: AppColors.tagGreenText,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }
                                  return const SizedBox.shrink();
                                },
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),

                      // Stock Quantity & Low Stock Alert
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
                                      color: const Color(0xFFEFF4FF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '+$amt',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.emeraldPrimary,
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
                                : 'Save to Shop Inventory',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.emeraldPrimary,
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
