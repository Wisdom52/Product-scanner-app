import 'package:flutter/material.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/database_helper.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/barcode_strip.dart';
import '../../../widgets/category_pill.dart';
import '../../../widgets/empty_state.dart';
import '../scanner/shop_barcode_scanner_modal.dart';
import '../requests/report_product_issue_dialog.dart';
import 'store_items_sheet.dart';

/// Shop Inventory Management screen for shop owners.
/// Displays products stocked in this shop, real-time stock levels,
/// price adjustments, quick restocking, and CSV export.
class ShopInventoryScreen extends StatefulWidget {
  final Shop shop;
  final bool showAppBar;

  const ShopInventoryScreen({
    super.key,
    required this.shop,
    this.showAppBar = true,
  });

  @override
  State<ShopInventoryScreen> createState() => ShopInventoryScreenState();
}

class ShopInventoryScreenState extends State<ShopInventoryScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<ShopItem> _items = [];
  List<String> _categories = ['All'];
  String _selectedCategory = 'All';
  String _stockFilter = 'all'; // 'all', 'low_stock', 'out_of_stock', 'in_stock'
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    refreshInventory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> refreshInventory() async {
    setState(() => _isLoading = true);

    try {
      final items = await DatabaseHelper.instance.getShopInventory(
        widget.shop.id!,
        searchQuery: _searchController.text.trim(),
        category: _selectedCategory,
        stockFilter: _stockFilter,
      );

      final cats = await DatabaseHelper.instance.getCategories();

      if (mounted) {
        setState(() {
          _items = items;
          _categories = ['All', ...cats];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _quickAdjustStock(ShopItem item, int delta) async {
    await DatabaseHelper.instance.adjustShopStock(widget.shop.id!, item.barcode, delta);
    refreshInventory();
  }

  Future<void> _editItemPrice(ShopItem item) async {
    final priceController = TextEditingController(text: item.sellingPrice.toStringAsFixed(0));
    final costController = TextEditingController(text: item.costPrice > 0 ? item.costPrice.toStringAsFixed(0) : '');
    final discountPriceController = TextEditingController(
      text: item.discountPrice != null && item.discountPrice! > 0 ? item.discountPrice!.toStringAsFixed(0) : '',
    );
    final offerLabelController = TextEditingController(text: item.offerLabel ?? '');
    bool isOfferActive = item.isOfferActive;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final regularPrice = double.tryParse(priceController.text) ?? item.sellingPrice;
          final discountPrice = double.tryParse(discountPriceController.text) ?? 0.0;
          final hasValidDiscount = isOfferActive && discountPrice > 0 && discountPrice < regularPrice;
          final savings = hasValidDiscount ? (regularPrice - discountPrice) : 0.0;
          final savingsPercent = (hasValidDiscount && regularPrice > 0) ? ((savings / regularPrice) * 100) : 0.0;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.secondary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.local_offer_outlined, color: AppColors.secondary, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Price & Offers', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                      Text(
                        item.productName,
                        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Regular Selling Price
                  TextField(
                    controller: priceController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Regular Selling Price (${widget.shop.currency}) *',
                      prefixText: '${widget.shop.currency} ',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),

                  // Cost / Buy Price
                  TextField(
                    controller: costController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Cost / Buy Price (${widget.shop.currency})',
                      prefixText: '${widget.shop.currency} ',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 16),

                  // ── Offers & Discounts Card ──────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isOfferActive ? const Color(0xFFFFF7ED) : AppColors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isOfferActive ? const Color(0xFFFDBA74) : AppColors.borderDefault,
                        width: isOfferActive ? 1.5 : 1.0,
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
                                  Icons.discount_outlined,
                                  size: 18,
                                  color: isOfferActive ? const Color(0xFFC2410C) : AppColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Special Offer / Discount',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: isOfferActive ? const Color(0xFFC2410C) : AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                            Switch.adaptive(
                              value: isOfferActive,
                              activeTrackColor: const Color(0xFFEA580C),
                              onChanged: (val) {
                                setDialogState(() {
                                  isOfferActive = val;
                                  if (val && discountPriceController.text.isEmpty) {
                                    final defDiscount = regularPrice * 0.9;
                                    discountPriceController.text = defDiscount.toStringAsFixed(0);
                                  }
                                });
                              },
                            ),
                          ],
                        ),

                        if (isOfferActive) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'Discounted Offer Price *',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            controller: discountPriceController,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            decoration: InputDecoration(
                              hintText: 'e.g. ${(regularPrice * 0.85).toStringAsFixed(0)}',
                              prefixText: '${widget.shop.currency} ',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                              fillColor: Colors.white,
                              filled: true,
                            ),
                            onChanged: (_) => setDialogState(() {}),
                          ),
                          const SizedBox(height: 10),

                          // Quick % Discount Pills
                          const Text(
                            'Quick Discount %:',
                            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            children: [5, 10, 15, 20, 25, 30].map((pct) {
                              final calculated = (regularPrice * (1.0 - (pct / 100.0))).roundToDouble();
                              return InkWell(
                                onTap: () {
                                  setDialogState(() {
                                    discountPriceController.text = calculated.toStringAsFixed(0);
                                  });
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
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFC2410C)),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                          const SizedBox(height: 12),

                          // Live Savings Preview
                          if (hasValidDiscount) ...[
                            Container(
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
                                      'Customer saves ${widget.shop.currency} ${savings.toStringAsFixed(0)} (${savingsPercent.toStringAsFixed(0)}% OFF)',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.tagGreenText),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],

                          // Offer Label
                          const Text(
                            'Offer Tag / Label (Optional)',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 4),
                          TextField(
                            controller: offerLabelController,
                            decoration: InputDecoration(
                              hintText: 'e.g. Flash Sale, Special Offer',
                              hintStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              fillColor: Colors.white,
                              filled: true,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(
                onPressed: () {
                  if (isOfferActive) {
                    final dPrice = double.tryParse(discountPriceController.text) ?? 0.0;
                    if (dPrice <= 0 || dPrice >= regularPrice) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Offer price must be greater than 0 and less than regular price.'),
                          backgroundColor: AppColors.error,
                        ),
                      );
                      return;
                    }
                  }
                  Navigator.pop(ctx, true);
                },
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.secondary, foregroundColor: Colors.white),
                child: const Text('Save Price & Offer'),
              ),
            ],
          );
        },
      ),
    );

    if (result == true) {
      final newPrice = double.tryParse(priceController.text) ?? item.sellingPrice;
      final newCost = double.tryParse(costController.text) ?? item.costPrice;
      final discountVal = isOfferActive ? double.tryParse(discountPriceController.text) : null;
      final label = isOfferActive && offerLabelController.text.trim().isNotEmpty
          ? offerLabelController.text.trim()
          : null;

      await DatabaseHelper.instance.setShopInventoryItem(
        shopId: widget.shop.id!,
        barcode: item.barcode,
        sellingPrice: newPrice,
        costPrice: newCost,
        discountPrice: discountVal,
        isOfferActive: isOfferActive && (discountVal != null && discountVal > 0 && discountVal < newPrice),
        offerLabel: label,
        stockQuantity: item.stockQuantity,
        lowStockThreshold: item.lowStockThreshold,
        shelfLocation: item.shelfLocation,
      );

      refreshInventory();
    }
  }

  Future<void> _editRestockQuantity(ShopItem item) async {
    final qtyController = TextEditingController();
    bool isSetTotal = false;

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final entered = int.tryParse(qtyController.text.trim()) ?? 0;
            final projectedStock = isSetTotal ? entered : (item.stockQuantity + entered);

            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.secondary.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.add_box_outlined, color: AppColors.secondary, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Restock Quantity',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          item.productName,
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.borderDefault),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Current Stock:', style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                          Text(
                            '${item.stockQuantity} units',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Mode switcher
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('+ Add Restock')),
                            selected: !isSetTotal,
                            selectedColor: AppColors.secondary,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: !isSetTotal ? Colors.white : AppColors.textSecondary,
                            ),
                            onSelected: (val) {
                              if (val) setDialogState(() => isSetTotal = false);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            label: const Center(child: Text('Set Total Stock')),
                            selected: isSetTotal,
                            selectedColor: AppColors.secondary,
                            labelStyle: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isSetTotal ? Colors.white : AppColors.textSecondary,
                            ),
                            onSelected: (val) {
                              if (val) setDialogState(() => isSetTotal = true);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: qtyController,
                      keyboardType: TextInputType.number,
                      autofocus: true,
                      decoration: InputDecoration(
                        labelText: isSetTotal ? 'New Total Stock (units)' : 'Restock Units to Add (+)',
                        hintText: isSetTotal ? '${item.stockQuantity}' : 'Enter quantity to add',
                        prefixIcon: Icon(
                          isSetTotal ? Icons.inventory_2_outlined : Icons.add_circle_outline,
                          color: AppColors.secondary,
                        ),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        focusedBorder: const OutlineInputBorder(
                          borderRadius: BorderRadius.all(Radius.circular(10)),
                          borderSide: BorderSide(color: AppColors.secondary, width: 2),
                        ),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 12),

                    // Resulting stock summary
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppColors.tagGreenBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Projected Stock:',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.tagGreenText),
                          ),
                          Text(
                            '${projectedStock < 0 ? 0 : projectedStock} units',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.tagGreenText),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: const Text('Cancel'),
                ),
                ElevatedButton(
                  onPressed: () {
                    final enteredVal = int.tryParse(qtyController.text.trim());
                    if (enteredVal == null || (!isSetTotal && enteredVal <= 0) || (isSetTotal && enteredVal < 0)) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Please enter a valid quantity.')),
                      );
                      return;
                    }
                    Navigator.pop(ctx, true);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text(isSetTotal ? 'Update Stock' : 'Add to Stock'),
                ),
              ],
            );
          },
        );
      },
    );

    if (result == true) {
      final enteredVal = int.tryParse(qtyController.text.trim()) ?? 0;
      if (isSetTotal) {
        await DatabaseHelper.instance.setShopInventoryItem(
          shopId: widget.shop.id!,
          barcode: item.barcode,
          sellingPrice: item.sellingPrice,
          costPrice: item.costPrice,
          discountPrice: item.discountPrice,
          isOfferActive: item.isOfferActive,
          offerLabel: item.offerLabel,
          stockQuantity: enteredVal < 0 ? 0 : enteredVal,
          lowStockThreshold: item.lowStockThreshold,
          shelfLocation: item.shelfLocation,
        );
      } else {
        await DatabaseHelper.instance.adjustShopStock(widget.shop.id!, item.barcode, enteredVal);
      }
      refreshInventory();
    }
  }

  Future<void> _confirmRemoveItem(ShopItem item) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove from Shop?'),
        content: Text('Remove "${item.productName}" from your shop inventory? Master catalog details will not be deleted.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Remove'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseHelper.instance.removeShopItem(widget.shop.id!, item.barcode);
      refreshInventory();
    }
  }

  Future<void> _openStoreItems() => StoreItemsSheet.show(context, shop: widget.shop, onChanged: refreshInventory);

  Future<void> _storeItemAction(ShopItem item, String action) async {
    final product = await DatabaseHelper.instance.getProductByBarcode(item.barcode);
    if (product == null || !mounted) return;
    switch (action) {
      case 'edit_store':
        if (await StoreItemFormSheet.show(context, shop: widget.shop, existing: product) != null) refreshInventory();
      case 'delete_store':
        if (await confirmDeleteStoreItem(context, product.name)) {
          await DatabaseHelper.instance.deleteStoreItem(product.barcode);
          refreshInventory();
        }
    }
  }

  Future<void> exportInventory() async {
    try {
      final file = await ExportService.instance.exportShopInventoryToCsv(widget.shop.id!, widget.shop.name);
      await ExportService.instance.shareFile(file, subject: '${widget.shop.name} Inventory Report');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export inventory: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: widget.showAppBar
          ? AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Shop Inventory',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                  Text(
                    '${_items.length} items stocked in ${widget.shop.name}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Store items (loose & unbranded goods)',
                  icon: const Icon(Icons.qr_code_2_rounded, color: AppColors.emeraldPrimary),
                  onPressed: _openStoreItems,
                ),
                IconButton(
                  tooltip: 'Export CSV',
                  icon: const Icon(Icons.file_download_outlined, color: AppColors.secondary),
                  onPressed: exportInventory,
                ),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
                  onPressed: refreshInventory,
                ),
              ],
            )
          : null,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () {
          ShopBarcodeScannerModal.show(
            context,
            shop: widget.shop,
            onInventoryChanged: refreshInventory,
          );
        },
        backgroundColor: AppColors.emeraldPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.qr_code_scanner_rounded),
        label: const Text('Scan to Restock', style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search product name, SKU or barcode...',
                prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.secondary),
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_searchController.text.isNotEmpty)
                      IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _searchController.clear();
                          refreshInventory();
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.qr_code_scanner_rounded, size: 20, color: AppColors.emeraldPrimary),
                      tooltip: 'Scan Barcode',
                      onPressed: () {
                        ShopBarcodeScannerModal.show(
                          context,
                          shop: widget.shop,
                          onInventoryChanged: refreshInventory,
                        );
                      },
                    ),
                  ],
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.borderDefault),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.borderDefault),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(10),
                  borderSide: const BorderSide(color: AppColors.secondary, width: 1.5),
                ),
                filled: true,
                fillColor: AppColors.surfaceContainerLow,
              ),
              onChanged: (_) => refreshInventory(),
            ),
          ),

          // Stock Status Filter Chips (All, In Stock, On Offer, Low Stock, Out of Stock)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                _buildStatusFilterPill('All Stock', 'all'),
                _buildStatusFilterPill('On Offer', 'on_offer'),
                _buildStatusFilterPill('In Stock', 'in_stock'),
                _buildStatusFilterPill('Low Stock Alert', 'low_stock', isWarning: true),
                _buildStatusFilterPill('Out of Stock', 'out_of_stock', isAlert: true),
                _buildStatusFilterPill('Store Items', 'store_items'),
              ],
            ),
          ),

          // Category Pills
          if (_categories.length > 1) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: _categories.map((c) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: CategoryPill(
                      label: c,
                      isSelected: _selectedCategory == c,
                      selectedColor: AppColors.shopPrimary,
                      onTap: () {
                        setState(() => _selectedCategory = c);
                        refreshInventory();
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
          ],

          const Divider(height: 1, color: AppColors.borderDefault),

          // Inventory List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _items.isEmpty
                    ? Center(
                        child: EmptyStateWidget(
                          icon: Icons.inventory_2_outlined,
                          title: 'No inventory items found',
                          description: _stockFilter == 'store_items' && _searchController.text.isEmpty
                              ? 'Give loose or unbranded goods (sugar, beans, flour, farm produce) their own code to '
                                  'track stock and sales. At the till, add them from "Browse stock".'
                              : _searchController.text.isNotEmpty
                                  ? 'No items match your search or filter.'
                                  : 'Tap "Scan to Restock" to add items from the catalog, or create a store item '
                                      'for loose goods.',
                          actionLabel: _stockFilter == 'store_items' ? 'New Store Item' : null,
                          actionIcon: Icons.add_rounded,
                          onAction: _stockFilter == 'store_items' ? _openStoreItems : null,
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 80),
                        itemCount: _items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (ctx, i) {
                          final it = _items[i];
                          return _buildInventoryCard(it);
                        },
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusFilterPill(String label, String value, {bool isWarning = false, bool isAlert = false}) {
    final isSelected = _stockFilter == value;
    Color activeColor = AppColors.secondary;
    if (isWarning) activeColor = AppColors.tagAmberText;
    if (isAlert) activeColor = AppColors.error;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          color: isSelected ? Colors.white : AppColors.textSecondary,
        ),
        backgroundColor: Colors.grey.shade100,
        selectedColor: activeColor,
        checkmarkColor: Colors.white,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isSelected ? activeColor : AppColors.borderDefault),
        ),
        onSelected: (_) {
          setState(() => _stockFilter = value);
          refreshInventory();
        },
      ),
    );
  }

  Widget _buildInventoryCard(ShopItem item) {
    Color badgeBg = AppColors.tagGreenBg;
    Color badgeText = AppColors.tagGreenText;
    String statusLabel = '${item.stockQuantity} in stock';

    if (item.isOutOfStock) {
      badgeBg = AppColors.errorBg;
      badgeText = AppColors.error;
      statusLabel = 'OUT OF STOCK';
    } else if (item.isLowStock) {
      badgeBg = AppColors.tagAmberBg;
      badgeText = AppColors.tagAmberText;
      statusLabel = 'LOW: ${item.stockQuantity} left';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: AppColors.borderDefault,
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Row: Category & Status Badge
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.tagVioletBg,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  item.category,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.secondary),
                ),
              ),
              if (item.isStoreItem) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.shopBgLight,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.qr_code_2_rounded, size: 10, color: AppColors.emeraldPrimary),
                      SizedBox(width: 3),
                      Text('STORE CODE',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: AppColors.emeraldPrimary)),
                    ],
                  ),
                ),
              ],
              if (item.hasActiveDiscount) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: const Color(0xFFFDBA74)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.local_offer_rounded, size: 10, color: Color(0xFFC2410C)),
                      const SizedBox(width: 3),
                      Text(
                        item.offerLabel?.isNotEmpty == true
                            ? '${item.offerLabel!} -${item.discountPercent.toStringAsFixed(0)}%'
                            : 'OFFER -${item.discountPercent.toStringAsFixed(0)}%',
                        style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFFC2410C)),
                      ),
                    ],
                  ),
                ),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  statusLabel,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: badgeText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Product Name
          Text(
            item.productName,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 2),
          Text(
            item.unitSize,
            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),

          // Barcode Strip
          BarcodeStrip(barcode: item.barcode),
          const SizedBox(height: 10),

          const Divider(height: 1, color: AppColors.borderDefault),
          const SizedBox(height: 10),

          // Pricing & Quick Restock Controls
          Row(
            children: [
              // Price
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.hasActiveDiscount ? 'Offer Price' : 'Selling Price',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: item.hasActiveDiscount ? const Color(0xFFC2410C) : AppColors.textMuted,
                    ),
                  ),
                  InkWell(
                    onTap: () => _editItemPrice(item),
                    child: Row(
                      children: [
                        if (item.hasActiveDiscount) ...[
                          Text(
                            '${widget.shop.currency} ${item.sellingPrice.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMuted,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${widget.shop.currency} ${item.discountPrice!.toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: Color(0xFFC2410C)),
                          ),
                        ] else ...[
                          Text(
                            '${widget.shop.currency} ${item.sellingPrice.toStringAsFixed(0)}',
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.secondary),
                          ),
                        ],
                        const SizedBox(width: 4),
                        const Icon(Icons.edit_outlined, size: 14, color: AppColors.secondary),
                      ],
                    ),
                  ),
                ],
              ),
              const Spacer(),

              // Quick Restock Buttons
              const Text('Restock:', style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
              const SizedBox(width: 6),
              _buildRestockBtn(item, '+1', 1),
              const SizedBox(width: 4),
              _buildRestockBtn(item, '+5', 5),
              const SizedBox(width: 4),
              _buildRestockBtn(item, '+10', 10),

              const SizedBox(width: 6),
              // More Actions Popup
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, size: 18, color: AppColors.textMuted),
                padding: EdgeInsets.zero,
                onSelected: (val) {
                  if (val == 'edit_price') {
                    _editItemPrice(item);
                  } else if (val == 'restock_qty') {
                    _editRestockQuantity(item);
                  } else if (val == 'remove') {
                    _confirmRemoveItem(item);
                  } else if (val == 'report') {
                    ReportProductIssueDialog.show(context, item: item, shop: widget.shop);
                  } else {
                    _storeItemAction(item, val);
                  }
                },
                itemBuilder: (ctx) => [
                  const PopupMenuItem(
                    value: 'edit_price',
                    child: Row(
                      children: [
                        Icon(Icons.local_offer_outlined, size: 16, color: AppColors.secondary),
                        SizedBox(width: 8),
                        Text('Edit Price & Offers'),
                      ],
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'restock_qty',
                    child: Row(
                      children: [
                        Icon(Icons.add_box_outlined, size: 16, color: AppColors.secondary),
                        SizedBox(width: 8),
                        Text('Edit Restock Quantity'),
                      ],
                    ),
                  ),
                  if (item.isStoreItem)
                    const PopupMenuItem(
                      value: 'edit_store',
                      child: Row(
                        children: [
                          Icon(Icons.edit_outlined, size: 16, color: AppColors.secondary),
                          SizedBox(width: 8),
                          Text('Edit Item Details'),
                        ],
                      ),
                    )
                  else
                    const PopupMenuItem(
                      value: 'report',
                      child: Row(
                        children: [
                          Icon(Icons.flag_outlined, size: 16, color: AppColors.secondary),
                          SizedBox(width: 8),
                          Text('Report Wrong Details'),
                        ],
                      ),
                    ),
                  const PopupMenuItem(
                    value: 'remove',
                    child: Row(
                      children: [
                        Icon(Icons.delete_outline, size: 16, color: AppColors.error),
                        SizedBox(width: 8),
                        Text('Remove from Shop', style: TextStyle(color: AppColors.error)),
                      ],
                    ),
                  ),
                  if (item.isStoreItem)
                    const PopupMenuItem(
                      value: 'delete_store',
                      child: Row(
                        children: [
                          Icon(Icons.delete_forever_outlined, size: 16, color: AppColors.error),
                          SizedBox(width: 8),
                          Text('Delete Store Item', style: TextStyle(color: AppColors.error)),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRestockBtn(ShopItem item, String label, int delta) {
    return InkWell(
      onTap: () => _quickAdjustStock(item, delta),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.tagVioletBg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.secondary),
        ),
      ),
    );
  }
}
