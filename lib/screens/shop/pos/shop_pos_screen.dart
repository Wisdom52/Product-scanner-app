import 'dart:async';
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
import '../../../widgets/barcode_not_found_dialog.dart';
import '../debts/shop_customer_debts_sheet.dart';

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

class _ShopPosScreenState extends State<ShopPosScreen>
    with SingleTickerProviderStateMixin {
  final List<CartItem> _cart = [];
  final TextEditingController _searchController = TextEditingController();
  List<ShopItem> _searchResults = [];
  bool _isSearching = false;

  MobileScannerController? _scannerController;
  late AnimationController _laserAnim;
  bool _isCameraActive = false;
  bool _isProcessingScan = false;
  bool _isCheckingOut = false;
  bool _isTorchOn = false;
  String? _lastScannedBanner;
  Timer? _bannerTimer;

  @override
  void initState() {
    super.initState();
    _laserAnim = AnimationController(
      duration: const Duration(milliseconds: 1400),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _bannerTimer?.cancel();
    _laserAnim.dispose();
    _searchController.dispose();
    _scannerController?.dispose();
    super.dispose();
  }

  void _toggleCamera() {
    setState(() {
      _isCameraActive = !_isCameraActive;
      if (_isCameraActive) {
        _isTorchOn = false;
        _scannerController = MobileScannerController(
          detectionSpeed: DetectionSpeed.normal,
          facing: CameraFacing.back,
          torchEnabled: false,
        );
        _laserAnim.repeat(reverse: true);
      } else {
        _laserAnim.stop();
        _scannerController?.dispose();
        _scannerController = null;
        _isTorchOn = false;
      }
    });
  }

  void _toggleTorch() {
    if (_scannerController != null) {
      _scannerController!.toggleTorch();
      setState(() => _isTorchOn = !_isTorchOn);
    }
  }

  void _flipCamera() {
    if (_scannerController != null) {
      _scannerController!.switchCamera();
    }
  }

  Future<void> _onSearchChanged(String query) async {
    final q = query.trim();
    if (q.isEmpty) {
      if (mounted) setState(() { _searchResults = []; _isSearching = false; });
      return;
    }
    setState(() => _isSearching = true);
    try {
      final results = await DatabaseHelper.instance.getShopInventory(
        widget.shop.id!,
        searchQuery: q,
      );
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearching = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isSearching = false);
    }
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
        setState(() {
          _lastScannedBanner = '+1 ${shopItem.productName} • ${widget.shop.currency} ${shopItem.effectivePrice.toStringAsFixed(0)}${shopItem.hasActiveDiscount ? ' (OFFER)' : ''}';
        });
        _bannerTimer?.cancel();
        _bannerTimer = Timer(const Duration(seconds: 3), () {
          if (mounted) setState(() => _lastScannedBanner = null);
        });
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

  void _removeItem(int index) {
    if (index >= 0 && index < _cart.length) {
      final removed = _cart[index];
      setState(() {
        _cart.removeAt(index);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Removed "${removed.shopItem.productName}" from cart'),
          duration: const Duration(seconds: 2),
          action: SnackBarAction(
            label: 'Undo',
            textColor: Colors.white,
            onPressed: () {
              setState(() {
                _cart.insert(index, removed);
              });
            },
          ),
          backgroundColor: AppColors.slateCharcoal,
        ),
      );
    }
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

  void _showNotInCatalogDialog(String barcode) async {
    final added = await BarcodeNotFoundDialog.show(
      context,
      barcode: barcode,
      shop: widget.shop,
      onProductAdded: (product) {
        widget.onInventoryChanged?.call();
      },
    );
    if (added != null && mounted) {
      _showNotStockedDialog(added.barcode, added.name);
    }
  }

  Future<void> _openProductPicker() async {
    final inventory = await DatabaseHelper.instance.getShopInventory(widget.shop.id!);
    if (!mounted) return;

    final searchCtrl = TextEditingController();
    String searchQuery = '';

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final filtered = searchQuery.isEmpty
              ? inventory
              : inventory.where((it) {
                  final q = searchQuery.toLowerCase();
                  return it.productName.toLowerCase().contains(q) ||
                      it.brand.toLowerCase().contains(q) ||
                      it.barcode.toLowerCase().contains(q);
                }).toList();

          final totalUnits = _cart.fold<int>(0, (s, c) => s + c.quantity);
          final totalAmount = _cart.fold<double>(0.0, (s, c) => s + c.subtotal);
          final keyboardSpace = MediaQuery.of(ctx).viewInsets.bottom;

          return Container(
            height: MediaQuery.of(context).size.height * 0.85,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              children: [
                // Top drag handle & Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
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
                      Row(
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Shop Stock Catalog',
                                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                              ),
                              Text(
                                '${filtered.length} of ${inventory.length} items',
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                          const Spacer(),
                          TextButton.icon(
                            onPressed: () => Navigator.pop(ctx),
                            icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                            label: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
                            style: TextButton.styleFrom(foregroundColor: AppColors.secondary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // Search Bar for Stock
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: TextField(
                    controller: searchCtrl,
                    decoration: InputDecoration(
                      hintText: 'Search by product name, brand, or barcode...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.secondary),
                      suffixIcon: searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                searchCtrl.clear();
                                setSheetState(() => searchQuery = '');
                              },
                            )
                          : null,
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
                    onChanged: (val) {
                      setSheetState(() => searchQuery = val.trim());
                    },
                  ),
                ),

                const Divider(height: 12, color: AppColors.borderDefault),

                // Product List
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.search_off_rounded, size: 48, color: AppColors.textMuted),
                                const SizedBox(height: 8),
                                Text(
                                  searchQuery.isEmpty
                                      ? 'No products in shop inventory yet.'
                                      : 'No products matching "$searchQuery"',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 14, color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (ctx, i) {
                            final it = filtered[i];
                            final cartIndex = _cart.indexWhere((c) => c.shopItem.barcode == it.barcode);
                            final inCartQty = cartIndex != -1 ? _cart[cartIndex].quantity : 0;
                            final isAdded = inCartQty > 0;

                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isAdded ? AppColors.secondary.withValues(alpha: 0.05) : AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isAdded ? AppColors.secondary.withValues(alpha: 0.4) : AppColors.borderDefault,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: InkWell(
                                      onTap: () {
                                        _addToCart(it);
                                        setSheetState(() {});
                                      },
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            it.productName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                              color: AppColors.textPrimary,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${it.brand} • ${it.unitSize}  •  ${it.stockQuantity} in stock',
                                            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                          ),
                                          const SizedBox(height: 4),
                                          Row(
                                            children: [
                                              Text(
                                                '${widget.shop.currency} ${it.effectivePrice.toStringAsFixed(0)}',
                                                style: const TextStyle(
                                                  fontWeight: FontWeight.w800,
                                                  color: AppColors.secondary,
                                                  fontSize: 13,
                                                ),
                                              ),
                                              if (it.hasActiveDiscount) ...[
                                                const SizedBox(width: 6),
                                                Text(
                                                  '${widget.shop.currency} ${it.sellingPrice.toStringAsFixed(0)}',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    color: AppColors.textMuted,
                                                    decoration: TextDecoration.lineThrough,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                  decoration: BoxDecoration(
                                                    color: const Color(0xFFFFF7ED),
                                                    borderRadius: BorderRadius.circular(4),
                                                    border: Border.all(color: const Color(0xFFFDBA74)),
                                                  ),
                                                  child: Text(
                                                    it.offerLabel?.isNotEmpty == true
                                                        ? it.offerLabel!
                                                        : '-${it.discountPercent.toStringAsFixed(0)}%',
                                                    style: const TextStyle(
                                                      fontSize: 9,
                                                      fontWeight: FontWeight.w800,
                                                      color: Color(0xFFC2410C),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  if (!isAdded)
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        _addToCart(it);
                                        setSheetState(() {});
                                      },
                                      icon: const Icon(Icons.add_rounded, size: 16),
                                      label: const Text('Add', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.secondary,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                        minimumSize: const Size(0, 32),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        elevation: 0,
                                      ),
                                    )
                                  else
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(Icons.remove_circle_outline, size: 20, color: AppColors.textSecondary),
                                          padding: const EdgeInsets.all(2),
                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                          onPressed: () {
                                            final idx = _cart.indexWhere((c) => c.shopItem.barcode == it.barcode);
                                            if (idx != -1) {
                                              _updateQuantity(idx, -1);
                                              setSheetState(() {});
                                            }
                                          },
                                        ),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: AppColors.secondary.withValues(alpha: 0.12),
                                            borderRadius: BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '$inCartQty',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                              fontSize: 13,
                                              color: AppColors.secondary,
                                            ),
                                          ),
                                        ),
                                        IconButton(
                                          icon: const Icon(Icons.add_circle, size: 20, color: AppColors.secondary),
                                          padding: const EdgeInsets.all(2),
                                          constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                          onPressed: () {
                                            final idx = _cart.indexWhere((c) => c.shopItem.barcode == it.barcode);
                                            if (idx != -1) {
                                              _updateQuantity(idx, 1);
                                              setSheetState(() {});
                                            }
                                          },
                                        ),
                                      ],
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
                ),

                // Persistent Bottom Done Dock
                Container(
                  padding: EdgeInsets.fromLTRB(16, 10, 16, 12 + keyboardSpace),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(top: BorderSide(color: AppColors.borderDefault)),
                  ),
                  child: SafeArea(
                    top: false,
                    child: SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          totalUnits == 0
                              ? 'Done (Cart is empty)'
                              : 'Done • $totalUnits item${totalUnits == 1 ? '' : 's'} in cart (${widget.shop.currency} ${totalAmount.toStringAsFixed(0)})',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    searchCtrl.dispose();
  }

  void _showCheckoutSheet() {
    if (_cart.isEmpty) return;

    final totalAmount = _cart.fold<double>(0.0, (sum, c) => sum + c.subtotal);
    final totalSavings = _cart.fold<double>(0.0, (sum, c) => sum + (c.shopItem.discountAmount * c.quantity));
    final totalCost = _cart.fold<double>(0.0, (sum, c) => sum + c.totalCost);

    String paymentMethod = 'Cash';
    final tenderedController = TextEditingController(text: totalAmount.toStringAsFixed(0));
    double cashTendered = totalAmount;

    // Credit buying fields
    final customerNameController = TextEditingController();
    final customerPhoneController = TextEditingController();
    final creditNotesController = TextEditingController();
    final depositController = TextEditingController(text: '0');
    DateTime? dueDate = DateTime.now().add(const Duration(days: 14));
    String duePreset = '14 Days';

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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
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
                          if (totalSavings > 0) ...[
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFDCFCE7),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '🎉 Saves ${widget.shop.currency} ${totalSavings.toStringAsFixed(0)} with active promotions',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF15803D),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Payment Method Selector
                    const Text('Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    Row(
                      children: ['Cash', 'M-Pesa', 'Card', 'Credit'].map((pm) {
                        final isSel = paymentMethod == pm;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 3),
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
                                    fontSize: 12,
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

                    // Credit Purchase Customer Info
                    if (paymentMethod == 'Credit') ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: const [
                                Icon(Icons.assignment_ind_outlined, size: 16, color: AppColors.secondary),
                                SizedBox(width: 6),
                                Text(
                                  'Customer Credit Details',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Customer Name
                            const Text('Customer Name *', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: customerNameController,
                              decoration: InputDecoration(
                                hintText: 'e.g. John Kamau',
                                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Customer Phone
                            const Text('Phone Number', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: customerPhoneController,
                              keyboardType: TextInputType.phone,
                              decoration: InputDecoration(
                                hintText: 'e.g. 0712 345 678',
                                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Payment Due Date
                            const Text('Payment Due Date', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 6),
                            Row(
                              children: [
                                _buildQuickDuePill(
                                  label: '7 Days',
                                  isSel: duePreset == '7 Days',
                                  onTap: () => setSheetState(() {
                                    duePreset = '7 Days';
                                    dueDate = DateTime.now().add(const Duration(days: 7));
                                  }),
                                ),
                                _buildQuickDuePill(
                                  label: '14 Days',
                                  isSel: duePreset == '14 Days',
                                  onTap: () => setSheetState(() {
                                    duePreset = '14 Days';
                                    dueDate = DateTime.now().add(const Duration(days: 14));
                                  }),
                                ),
                                _buildQuickDuePill(
                                  label: '30 Days',
                                  isSel: duePreset == '30 Days',
                                  onTap: () => setSheetState(() {
                                    duePreset = '30 Days';
                                    dueDate = DateTime.now().add(const Duration(days: 30));
                                  }),
                                ),
                                _buildQuickDuePill(
                                  label: 'Custom',
                                  isSel: duePreset == 'Custom',
                                  onTap: () async {
                                    final picked = await showDatePicker(
                                      context: ctx,
                                      initialDate: dueDate ?? DateTime.now().add(const Duration(days: 14)),
                                      firstDate: DateTime.now(),
                                      lastDate: DateTime.now().add(const Duration(days: 365)),
                                    );
                                    if (picked != null) {
                                      setSheetState(() {
                                        duePreset = 'Custom';
                                        dueDate = picked;
                                      });
                                    }
                                  },
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),

                            // Initial Deposit / Down Payment
                            const Text('Deposit / Paid Now (Optional)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: depositController,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: InputDecoration(
                                prefixText: '${widget.shop.currency} ',
                                hintText: '0',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                              onChanged: (_) => setSheetState(() {}),
                            ),
                            const SizedBox(height: 10),

                            // Notes
                            const Text('Notes (Optional)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            const SizedBox(height: 4),
                            TextFormField(
                              controller: creditNotesController,
                              decoration: InputDecoration(
                                hintText: 'e.g. Regular shop customer',
                                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                              ),
                            ),
                            const SizedBox(height: 10),

                            // Remaining Balance Banner
                            Builder(builder: (c) {
                              final dep = double.tryParse(depositController.text) ?? 0.0;
                              final remaining = (totalAmount - dep).clamp(0.0, totalAmount);
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppColors.tagOrangeBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    const Text(
                                      'Recorded Credit Debt:',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.tagOrangeText),
                                    ),
                                    Text(
                                      '${widget.shop.currency} ${remaining.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.tagOrangeText),
                                    ),
                                  ],
                                ),
                              );
                            }),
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
                                if (paymentMethod == 'Credit') {
                                  if (customerNameController.text.trim().isEmpty) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text('Please enter customer name to record buying on credit'),
                                        backgroundColor: AppColors.error,
                                      ),
                                    );
                                    return;
                                  }
                                }

                                setSheetState(() => _isCheckingOut = true);
                                Navigator.pop(ctx);
                                await _completeSale(
                                  totalAmount,
                                  totalCost,
                                  paymentMethod,
                                  cashTendered,
                                  change,
                                  customerName: customerNameController.text.trim(),
                                  customerPhone: customerPhoneController.text.trim().isEmpty ? null : customerPhoneController.text.trim(),
                                  dueDate: dueDate,
                                  initialDeposit: double.tryParse(depositController.text) ?? 0.0,
                                  creditNotes: creditNotesController.text.trim().isEmpty ? null : creditNotesController.text.trim(),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          paymentMethod == 'Credit' ? 'Record Credit Sale & Deduct Stock' : 'Confirm Sale & Deduct Stock',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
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

  Widget _buildQuickDuePill({required String label, required bool isSel, required VoidCallback onTap}) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isSel ? AppColors.secondary : Colors.grey.shade200,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: isSel ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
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
    double changeDue, {
    String? customerName,
    String? customerPhone,
    DateTime? dueDate,
    double initialDeposit = 0.0,
    String? creditNotes,
  }) async {
    setState(() => _isCheckingOut = true);

    try {
      final saleItems = _cart.map((c) {
        return SaleItem(
          barcode: c.shopItem.barcode,
          productName: c.shopItem.productName,
          unitSize: c.shopItem.unitSize,
          quantity: c.quantity,
          unitPrice: c.shopItem.effectivePrice,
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

      // If Credit Sale, record customer debt entry
      if (paymentMethod == 'Credit' && customerName != null && customerName.isNotEmpty) {
        await DatabaseHelper.instance.createCustomerDebt(
          shopId: widget.shop.id!,
          saleId: completedSale.id,
          receiptNumber: completedSale.receiptNumber,
          customerName: customerName,
          customerPhone: customerPhone,
          totalAmount: totalAmount,
          initialDeposit: initialDeposit,
          dueDate: dueDate,
          notes: creditNotes,
        );
      }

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
    final totalSavings = _cart.fold<double>(0.0, (sum, c) => sum + (c.shopItem.discountAmount * c.quantity));
    final totalUnits = _cart.fold<int>(0, (sum, c) => sum + c.quantity);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cashier',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
            ),
            Text(
              widget.shop.name,
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Customer Debts & Credit',
            icon: const Icon(Icons.people_alt_outlined, color: AppColors.textPrimary),
            onPressed: () {
              ShopCustomerDebtsSheet.show(
                context,
                shop: widget.shop,
                onDebtChanged: () {
                  widget.onInventoryChanged?.call();
                },
              );
            },
          ),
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
      body: Stack(
        children: [
          // Base Column: Search Bar (when camera inactive), Cart List, Checkout Bar
          Column(
            children: [
              if (!_isCameraActive)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: TextField(
                    controller: _searchController,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: 'Search product by name to add to cart...',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.secondary),
                      suffixIcon: _searchController.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                _searchController.clear();
                                _onSearchChanged('');
                              },
                            )
                          : null,
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.borderDefault),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.borderDefault),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: AppColors.secondary, width: 1.5),
                      ),
                      filled: true,
                      fillColor: Colors.white,
                    ),
                    onChanged: _onSearchChanged,
                  ),
                )
              else
                // Height reserved for scanner popup so it doesn't cover any cart items
                const SizedBox(height: 200),

              const Divider(height: 1, color: AppColors.borderDefault),

              // Either Search Results List or Cart List
              Expanded(
                child: _searchController.text.trim().isNotEmpty
                    ? _buildSearchResults()
                    : _buildCartList(),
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
                          if (totalSavings > 0)
                            Text(
                              'Save ${widget.shop.currency} ${totalSavings.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFFC2410C),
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

          // Persistent Scanner Pop-Up Overlay (Top Section)
          if (_isCameraActive)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 200,
              child: _buildPersistentScannerPopup(),
            ),
        ],
      ),
    );
  }

  Widget _scannerCorner(Alignment alignment) {
    const double size = 16.0;
    const double thickness = 3.0;
    const Color color = AppColors.mintAccent;

    Border border;
    if (alignment == Alignment.topLeft) {
      border = const Border(
        top: BorderSide(color: color, width: thickness),
        left: BorderSide(color: color, width: thickness),
      );
    } else if (alignment == Alignment.topRight) {
      border = const Border(
        top: BorderSide(color: color, width: thickness),
        right: BorderSide(color: color, width: thickness),
      );
    } else if (alignment == Alignment.bottomLeft) {
      border = const Border(
        bottom: BorderSide(color: color, width: thickness),
        left: BorderSide(color: color, width: thickness),
      );
    } else {
      border = const Border(
        bottom: BorderSide(color: color, width: thickness),
        right: BorderSide(color: color, width: thickness),
      );
    }

    return Align(
      alignment: alignment,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(border: border),
      ),
    );
  }

  Widget _buildPersistentScannerPopup() {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.slateCharcoal,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Live Camera Stream
          if (_scannerController != null)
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

          // Vignette overlay
          Container(
            color: Colors.black.withValues(alpha: 0.25),
          ),

          // Viewfinder Reticle with corner accents & laser line
          Center(
            child: SizedBox(
              width: 220,
              height: 90,
              child: Stack(
                children: [
                  _scannerCorner(Alignment.topLeft),
                  _scannerCorner(Alignment.topRight),
                  _scannerCorner(Alignment.bottomLeft),
                  _scannerCorner(Alignment.bottomRight),

                  // Animated glowing laser scan line
                  AnimatedBuilder(
                    animation: _laserAnim,
                    builder: (ctx, child) {
                      return Positioned(
                        top: _laserAnim.value * 86,
                        left: 2,
                        right: 2,
                        child: Container(
                          height: 2,
                          decoration: BoxDecoration(
                            color: AppColors.mintAccent,
                            boxShadow: [
                              BoxShadow(
                                color: AppColors.mintAccent.withValues(alpha: 0.85),
                                blurRadius: 6,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),

          // Top Viewfinder Controls
          Positioned(
            top: 8,
            left: 12,
            right: 12,
            child: Row(
              children: [
                const Spacer(),
                // Flashlight toggle
                IconButton(
                  tooltip: _isTorchOn ? 'Turn Flash Off' : 'Turn Flash On',
                  icon: Icon(
                    _isTorchOn ? Icons.flashlight_on_rounded : Icons.flashlight_off_rounded,
                    color: _isTorchOn ? AppColors.amber : Colors.white,
                    size: 20,
                  ),
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: _toggleTorch,
                ),
                // Camera flip
                IconButton(
                  tooltip: 'Flip Camera',
                  icon: const Icon(Icons.flip_camera_ios_rounded, color: Colors.white, size: 20),
                  padding: const EdgeInsets.all(6),
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  onPressed: _flipCamera,
                ),
                const SizedBox(width: 4),
                // Done button (dismiss persistent scanner)
                ElevatedButton(
                  onPressed: _toggleCamera,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.secondary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    minimumSize: const Size(0, 30),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text('Done', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                ),
              ],
            ),
          ),

          // Bottom Detection Feedback Banner (Visual cue)
          Positioned(
            bottom: 8,
            left: 12,
            right: 12,
            child: _lastScannedBanner != null
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.emeraldPrimary.withValues(alpha: 0.92),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.check_circle_rounded, color: AppColors.onPrimaryContainer, size: 16),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            _lastScannedBanner!,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'BEEP',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _isProcessingScan ? 'Processing barcode...' : 'Align barcode within frame',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchResults() {
    if (_isSearching) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(color: AppColors.secondary),
        ),
      );
    }

    if (_searchResults.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.search_off_rounded, size: 48, color: AppColors.textMuted),
              const SizedBox(height: 12),
              Text(
                'No products matching "${_searchController.text.trim()}"',
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              const Text(
                'Try searching by product name, brand or category',
                style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _searchResults.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final it = _searchResults[i];
        return InkWell(
          onTap: () {
            _addToCart(it);
            _searchController.clear();
            _onSearchChanged('');
            FocusScope.of(context).unfocus();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Added "${it.productName}" to cart!'),
                duration: const Duration(seconds: 1),
                backgroundColor: AppColors.secondary,
              ),
            );
          },
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderDefault),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.inventory_2_rounded, color: AppColors.secondary, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        it.productName,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${it.brand} • ${it.unitSize}  (${it.stockQuantity} in stock)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                          color: it.stockQuantity <= 0 ? AppColors.error : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${widget.shop.currency} ${it.effectivePrice.toStringAsFixed(0)}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: AppColors.secondary,
                      ),
                    ),
                    if (it.hasActiveDiscount) ...[
                      Text(
                        '${widget.shop.currency} ${it.sellingPrice.toStringAsFixed(0)}',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.textMuted,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.secondary,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_rounded, size: 12, color: Colors.white),
                          SizedBox(width: 2),
                          Text(
                            'Add',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildCartList() {
    if (_cart.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: const BoxDecoration(
                color: Color(0xFFEFF4FF),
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
              'Scan barcodes or search products by name to begin checkout',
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
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: _cart.length,
      separatorBuilder: (_, __) => const SizedBox(height: 8),
      itemBuilder: (ctx, i) {
        final c = _cart[i];
        return Dismissible(
          key: ValueKey('cart_item_${c.shopItem.barcode}_$i'),
          direction: DismissDirection.endToStart,
          background: Container(
            alignment: Alignment.centerRight,
            padding: const EdgeInsets.only(right: 16),
            decoration: BoxDecoration(
              color: AppColors.error,
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
                SizedBox(width: 4),
                Text(
                  'Delete',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ],
            ),
          ),
          onDismissed: (_) => _removeItem(i),
          child: Container(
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
                      if (c.shopItem.hasActiveDiscount)
                        Row(
                          children: [
                            Text(
                              '${widget.shop.currency} ${c.shopItem.effectivePrice.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFFC2410C),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${widget.shop.currency} ${c.shopItem.sellingPrice.toStringAsFixed(0)}',
                              style: const TextStyle(
                                fontSize: 10,
                                color: AppColors.textMuted,
                                decoration: TextDecoration.lineThrough,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFF7ED),
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                c.shopItem.offerLabel?.isNotEmpty == true
                                    ? c.shopItem.offerLabel!
                                    : '-${c.shopItem.discountPercent.toStringAsFixed(0)}%',
                                style: const TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFFC2410C),
                                ),
                              ),
                            ),
                          ],
                        )
                      else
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
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline, size: 20, color: AppColors.textSecondary),
                      padding: const EdgeInsets.all(2),
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => _updateQuantity(i, -1),
                    ),
                    SizedBox(
                      width: 22,
                      child: Text(
                        '${c.quantity}',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline, size: 20, color: AppColors.secondary),
                      padding: const EdgeInsets.all(2),
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: () => _updateQuantity(i, 1),
                    ),
                  ],
                ),

                const SizedBox(width: 6),

                // Subtotal
                SizedBox(
                  width: 62,
                  child: Text(
                    '${widget.shop.currency} ${c.subtotal.toStringAsFixed(0)}',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),

                const SizedBox(width: 8),

                // Individual Item Delete Button
                InkWell(
                  onTap: () => _removeItem(i),
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: AppColors.tagRedBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

