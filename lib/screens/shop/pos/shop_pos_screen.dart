import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../models/cart_item.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../inventory/shop_add_stock_sheet.dart';
import '../receipt_dialog.dart';

/// Point of Sale (POS) Cashier register for shop owners.
/// Rapid barcode checkout, cart management, instant stock deduction, and digital receipts.
class ShopPosScreen extends StatefulWidget {
  final Shop shop;
  final VoidCallback? onInventoryChanged;

  const ShopPosScreen({
    super.key,
    required this.shop,
    this.onInventoryChanged,
  });

  @override
  State<ShopPosScreen> createState() => _ShopPosScreenState();
}

class _ShopPosScreenState extends State<ShopPosScreen> {
  final List<CartItem> _cart = [];
  final TextEditingController _searchController = TextEditingController();

  MobileScannerController? _scannerController;
  bool _isCameraActive = false;
  bool _isProcessingScan = false;
  bool _isCheckingOut = false;

  @override
  void dispose() {
    _searchController.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _toggleCamera() {
    setState(() {
      _isCameraActive = !_isCameraActive;
      if (_isCameraActive) {
        _scannerController = MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
          facing: CameraFacing.back,
        );
      } else {
        _scannerController?.dispose();
        _scannerController = null;
      }
    });
  }

  Future<void> _handleBarcodeScan(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty || _isProcessingScan) return;

    setState(() => _isProcessingScan = true);

    try {
      // 1. Look up item in shop inventory
      final shopItem = await DatabaseHelper.instance.getShopItemByBarcode(widget.shop.id!, barcode);

      if (!mounted) return;

      if (shopItem != null) {
        _addToCart(shopItem);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added "${shopItem.productName}" to cart'),
            duration: const Duration(milliseconds: 900),
            backgroundColor: AppColors.secondary,
          ),
        );
      } else {
        // Not in shop inventory; check if exists in master SQLite database
        final masterProduct = await DatabaseHelper.instance.getProductByBarcode(barcode);

        if (!mounted) return;

        if (masterProduct != null) {
          // Found in central DB, but not stocked in shop
          _showNotStockedDialog(masterProduct.barcode, masterProduct.name);
        } else {
          // Not even in central catalog
          _showNotInCatalogDialog(barcode);
        }
      }
    } finally {
      if (mounted) {
        // Short debounce before accepting next scan
        await Future.delayed(const Duration(milliseconds: 800));
        if (mounted) {
          setState(() => _isProcessingScan = false);
        }
      }
    }
  }

  void _addToCart(ShopItem item) {
    setState(() {
      final existingIndex = _cart.indexWhere((c) => c.shopItem.barcode == item.barcode);
      if (existingIndex != -1) {
        if (_cart[existingIndex].quantity < item.stockQuantity) {
          _cart[existingIndex].quantity++;
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Cannot add more. Only ${item.stockQuantity} in stock!'),
              backgroundColor: AppColors.tagAmberText,
            ),
          );
        }
      } else {
        if (item.stockQuantity <= 0) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('"${item.productName}" is currently OUT OF STOCK!'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        _cart.add(CartItem(shopItem: item, quantity: 1));
      }
    });
  }

  void _updateQuantity(int index, int delta) {
    setState(() {
      final item = _cart[index];
      final newQty = item.quantity + delta;

      if (newQty <= 0) {
        _cart.removeAt(index);
      } else if (newQty > item.shopItem.stockQuantity) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Max available stock is ${item.shopItem.stockQuantity}'),
            backgroundColor: AppColors.tagAmberText,
          ),
        );
      } else {
        item.quantity = newQty;
      }
    });
  }

  void _showNotStockedDialog(String barcode, String name) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Item in Central Catalog'),
        content: Text(
          '"$name" is in the central SQLite catalog, but not yet stocked in your shop.\n\nWould you like to set your selling price and add it to your shop now?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ShopAddStockSheet.show(
                context,
                shop: widget.shop,
                barcode: barcode,
                onInventoryChanged: widget.onInventoryChanged,
              );
            },
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.secondary, foregroundColor: Colors.white),
            child: const Text('Set Price & Stock'),
          ),
        ],
      ),
    );
  }

  void _showNotInCatalogDialog(String barcode) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppColors.primary),
            SizedBox(width: 8),
            Text('Not In Central Catalog'),
          ],
        ),
        content: Text(
          'Barcode "$barcode" is not found in the SQLite central catalog.\n\nShop owners cannot create master products. Ask your Administrator to register it.',
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _openProductPicker() async {
    final inventory = await DatabaseHelper.instance.getShopInventory(widget.shop.id!);
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        height: MediaQuery.of(context).size.height * 0.75,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderDefault,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Select Product from Shop Stock',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: inventory.isEmpty
                  ? const Center(child: Text('No products in shop inventory yet.'))
                  : ListView.separated(
                      itemCount: inventory.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (ctx, i) {
                        final it = inventory[i];
                        return ListTile(
                          title: Text(it.productName, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                          subtitle: Text('${it.brand} • ${it.unitSize}  (${it.stockQuantity} in stock)'),
                          trailing: Text(
                            '${widget.shop.currency} ${it.sellingPrice.toStringAsFixed(0)}',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.secondary, fontSize: 14),
                          ),
                          onTap: () {
                            Navigator.pop(ctx);
                            _addToCart(it);
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  void _showCheckoutSheet() {
    if (_cart.isEmpty) return;

    final totalAmount = _cart.fold<double>(0.0, (sum, c) => sum + c.subtotal);
    final totalCost = _cart.fold<double>(0.0, (sum, c) => sum + c.totalCost);

    String paymentMethod = 'Cash';
    final tenderedController = TextEditingController(text: totalAmount.toStringAsFixed(0));
    double cashTendered = totalAmount;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final change = cashTendered >= totalAmount ? cashTendered - totalAmount : 0.0;
          final keyboardSpace = MediaQuery.of(ctx).viewInsets.bottom;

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
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Checkout & Payment',
                          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                        ),
                        Text(
                          '${_cart.length} line items',
                          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Total Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.tagVioletBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'TOTAL TO PAY',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: AppColors.secondary,
                            ),
                          ),
                          Text(
                            '${widget.shop.currency} ${totalAmount.toStringAsFixed(2)}',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: AppColors.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Payment Method Selector
                    const Text('Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Cash', 'M-Pesa', 'Card'].map((pm) {
                        final isSel = paymentMethod == pm;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: InkWell(
                              onTap: () => setSheetState(() => paymentMethod = pm),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 10),
                                decoration: BoxDecoration(
                                  color: isSel ? AppColors.secondary : Colors.grey.shade100,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: isSel ? AppColors.secondary : AppColors.borderDefault,
                                  ),
                                ),
                                child: Text(
                                  pm,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isSel ? Colors.white : AppColors.textPrimary,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),

                    // Cash Tendered
                    if (paymentMethod == 'Cash') ...[
                      const Text('Cash Tendered', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: tenderedController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          prefixText: '${widget.shop.currency} ',
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        ),
                        onChanged: (val) {
                          setSheetState(() {
                            cashTendered = double.tryParse(val) ?? totalAmount;
                          });
                        },
                      ),
                      const SizedBox(height: 8),

                      // Quick Denominations
                      Row(
                        children: [
                          _buildQuickCashPill(
                            label: 'Exact',
                            onTap: () => setSheetState(() {
                              cashTendered = totalAmount;
                              tenderedController.text = totalAmount.toStringAsFixed(0);
                            }),
                          ),
                          _buildQuickCashPill(
                            label: '+50',
                            onTap: () => setSheetState(() {
                              cashTendered = totalAmount + 50;
                              tenderedController.text = cashTendered.toStringAsFixed(0);
                            }),
                          ),
                          _buildQuickCashPill(
                            label: '+100',
                            onTap: () => setSheetState(() {
                              cashTendered = totalAmount + 100;
                              tenderedController.text = cashTendered.toStringAsFixed(0);
                            }),
                          ),
                          _buildQuickCashPill(
                            label: '+500',
                            onTap: () => setSheetState(() {
                              cashTendered = totalAmount + 500;
                              tenderedController.text = cashTendered.toStringAsFixed(0);
                            }),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),

                      // Change Due
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.tagGreenBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Change Due to Customer:',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.tagGreenText),
                            ),
                            Text(
                              '${widget.shop.currency} ${change.toStringAsFixed(2)}',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: AppColors.tagGreenText),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 24),

                    // Confirm Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _isCheckingOut
                            ? null
                            : () async {
                                setSheetState(() => _isCheckingOut = true);
                                Navigator.pop(ctx);
                                await _completeSale(totalAmount, totalCost, paymentMethod, cashTendered, change);
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: const Text(
                          'Confirm Sale & Deduct Stock',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildQuickCashPill({required String label, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: Colors.grey.shade200,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
        ),
      ),
    );
  }

  Future<void> _completeSale(
    double totalAmount,
    double totalCost,
    String paymentMethod,
    double cashTendered,
    double changeDue,
  ) async {
    setState(() => _isCheckingOut = true);

    try {
      final saleItems = _cart.map((c) {
        return SaleItem(
          barcode: c.shopItem.barcode,
          productName: c.shopItem.productName,
          unitSize: c.shopItem.unitSize,
          quantity: c.quantity,
          unitPrice: c.shopItem.sellingPrice,
          subtotal: c.subtotal,
        );
      }).toList();

      // Record in SQLite transaction & automatically deduct inventory
      final completedSale = await DatabaseHelper.instance.recordSale(
        shopId: widget.shop.id!,
        totalAmount: totalAmount,
        totalCost: totalCost,
        paymentMethod: paymentMethod,
        items: saleItems,
      );

      // Notify parent to refresh inventory lists
      widget.onInventoryChanged?.call();

      // Clear cart
      setState(() {
        _cart.clear();
        _isCheckingOut = false;
      });

      if (!mounted) return;

      // Show receipt
      await ReceiptDialog.show(
        context,
        shop: widget.shop,
        sale: completedSale,
        items: saleItems,
        cashTendered: cashTendered,
        changeDue: changeDue,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isCheckingOut = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Checkout failed: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = _cart.fold<double>(0.0, (sum, c) => sum + c.subtotal);
    final totalUnits = _cart.fold<int>(0, (sum, c) => sum + c.quantity);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cashier / POS Register',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
            ),
            Text(
              '${widget.shop.name} • ${widget.shop.currency}',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _isCameraActive ? 'Hide Camera' : 'Scan Barcode',
            icon: Icon(
              _isCameraActive ? Icons.camera_alt : Icons.camera_alt_outlined,
              color: _isCameraActive ? AppColors.secondary : AppColors.textPrimary,
            ),
            onPressed: _toggleCamera,
          ),
          IconButton(
            tooltip: 'Pick from Stock',
            icon: const Icon(Icons.playlist_add_rounded, color: AppColors.textPrimary),
            onPressed: _openProductPicker,
          ),
          if (_cart.isNotEmpty)
            IconButton(
              tooltip: 'Clear Cart',
              icon: const Icon(Icons.delete_sweep_outlined, color: AppColors.error),
              onPressed: () => setState(() => _cart.clear()),
            ),
        ],
      ),
      body: Column(
        children: [
          // Camera Viewfinder if open
          if (_isCameraActive) ...[
            Container(
              height: 180,
              color: Colors.black,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  MobileScanner(
                    controller: _scannerController,
                    onDetect: (capture) {
                      final barcodes = capture.barcodes;
                      for (final b in barcodes) {
                        if (b.rawValue != null) {
                          _handleBarcodeScan(b.rawValue!);
                          break;
                        }
                      }
                    },
                  ),
                  Container(
                    width: 220,
                    height: 90,
                    decoration: BoxDecoration(
                      border: Border.all(color: AppColors.secondary, width: 2),
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  Positioned(
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _isProcessingScan ? 'Processing...' : 'Align barcode within box',
                        style: const TextStyle(color: Colors.white, fontSize: 11),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Search / Manual Barcode Input Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Enter barcode to add to cart...',
                      prefixIcon: const Icon(Icons.qr_code_scanner, size: 20),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onSubmitted: (v) {
                      if (v.trim().isNotEmpty) {
                        _handleBarcodeScan(v);
                        _searchController.clear();
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () {
                    if (_searchController.text.trim().isNotEmpty) {
                      _handleBarcodeScan(_searchController.text);
                      _searchController.clear();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: AppColors.borderDefault),

          // Cart List
          Expanded(
            child: _cart.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: const BoxDecoration(
                            color: AppColors.tagVioletBg,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.shopping_cart_outlined, size: 32, color: AppColors.secondary),
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'Cashier Cart is Empty',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Scan barcodes or select products from stock to begin checkout',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _openProductPicker,
                          icon: const Icon(Icons.playlist_add),
                          label: const Text('Browse Stock'),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppColors.secondary),
                            foregroundColor: AppColors.secondary,
                          ),
                        ),
                      ],
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    itemCount: _cart.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (ctx, i) {
                      final c = _cart[i];
                      return Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderDefault),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.shopItem.productName,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${c.shopItem.brand} • ${c.shopItem.unitSize}',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${widget.shop.currency} ${c.shopItem.sellingPrice.toStringAsFixed(0)} each',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.secondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Quantity Steppers
                            Row(
                              children: [
                                IconButton(
                                  icon: const Icon(Icons.remove_circle_outline, size: 20, color: AppColors.textSecondary),
                                  onPressed: () => _updateQuantity(i, -1),
                                ),
                                Text(
                                  '${c.quantity}',
                                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.secondary),
                                  onPressed: () => _updateQuantity(i, 1),
                                ),
                              ],
                            ),

                            // Subtotal
                            SizedBox(
                              width: 70,
                              child: Text(
                                '${widget.shop.currency} ${c.subtotal.toStringAsFixed(0)}',
                                textAlign: TextAlign.right,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),

          // Bottom Checkout Bar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: AppColors.borderDefault)),
            ),
            child: SafeArea(
              child: Row(
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Total ($totalUnits items)',
                        style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${widget.shop.currency} ${subtotal.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  ElevatedButton.icon(
                    onPressed: _cart.isEmpty ? null : _showCheckoutSheet,
                    icon: const Icon(Icons.payments_outlined, size: 18),
                    label: const Text('Checkout', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.secondary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

