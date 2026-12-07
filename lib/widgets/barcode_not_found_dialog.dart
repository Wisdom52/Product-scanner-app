import 'package:flutter/material.dart';
import '../models/product.dart';
import '../models/shop.dart';
import '../services/database_helper.dart';
import '../services/online_lookup_service.dart';
import '../services/remote_catalog_service.dart';
import '../theme/app_colors.dart';

enum _DialogState {
  initial,
  checkingOnline,
  foundOnline,
  notFoundOnline,
  fillForm,
  submitted,
}

/// Dialog shown when a scanned barcode is not found in the local catalog.
/// Prompts to check the main online database, and if not found online,
/// prompts the merchant to fill in the product details and submit to the Admin.
class BarcodeNotFoundDialog extends StatefulWidget {
  final String barcode;
  final Shop? shop;
  final Function(Product product)? onProductAdded;

  const BarcodeNotFoundDialog({
    super.key,
    required this.barcode,
    this.shop,
    this.onProductAdded,
  });

  static Future<Product?> show(
    BuildContext context, {
    required String barcode,
    Shop? shop,
    Function(Product product)? onProductAdded,
  }) {
    return showDialog<Product?>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => BarcodeNotFoundDialog(
        barcode: barcode,
        shop: shop,
        onProductAdded: onProductAdded,
      ),
    );
  }

  @override
  State<BarcodeNotFoundDialog> createState() => _BarcodeNotFoundDialogState();
}

class _BarcodeNotFoundDialogState extends State<BarcodeNotFoundDialog> {
  _DialogState _state = _DialogState.initial;

  Product? _onlineProduct;
  bool _isSubmitting = false;

  // Form controllers
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _brandController = TextEditingController();
  final _unitSizeController = TextEditingController();
  final _notesController = TextEditingController();
  String _selectedCategory = 'Food & Staples';

  final List<String> _categories = [
    'Food & Staples',
    'Dairy & Chilled',
    'Beverages',
    'Household & Laundry',
    'Personal Care',
    'Spices & Seasoning',
    'Snacks & Confectionery',
    'Other',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _brandController.dispose();
    _unitSizeController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _checkOnline() async {
    setState(() => _state = _DialogState.checkingOnline);

    try {
      // Pull from the admin's main online catalog (Supabase).
      final product = await RemoteCatalogService.instance.lookupBarcode(widget.barcode, shop: widget.shop);

      if (!mounted) return;

      if (product != null) {
        setState(() {
          _onlineProduct = product;
          _state = _DialogState.foundOnline;
        });
      } else {
        await _prefillFormFromPublicDatabase();
        if (!mounted) return;
        setState(() {
          _state = _DialogState.notFoundOnline;
        });
      }
    } on ShopSuspendedException catch (e) {
      if (!mounted) return;
      setState(() => _state = _DialogState.initial);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$e'), backgroundColor: AppColors.error),
      );
    } on OnlineUnavailableException catch (e) {
      if (!mounted) return;
      setState(() => _state = _DialogState.initial);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$e. Connect to the internet to search the main database.'),
          backgroundColor: AppColors.error,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _state = _DialogState.initial);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Online search failed: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  /// Not in the admin catalog: try to pre-fill the request form from the
  /// public Open Food Facts database so the merchant types less. The admin
  /// still reviews everything before it enters the main catalog.
  Future<void> _prefillFormFromPublicDatabase() async {
    try {
      final hint = await OnlineLookupService.instance.lookupBarcode(widget.barcode);
      if (hint == null) return;
      if (_nameController.text.isEmpty) _nameController.text = hint.name;
      if (_brandController.text.isEmpty) _brandController.text = hint.brand;
      if (_unitSizeController.text.isEmpty) _unitSizeController.text = hint.unitSize;
      if (_categories.contains(hint.category)) _selectedCategory = hint.category;
    } catch (_) {
      // Pre-fill is best effort only.
    }
  }

  Future<void> _addOnlineProductToCatalog() async {
    if (_onlineProduct == null) return;
    setState(() => _isSubmitting = true);

    try {
      await DatabaseHelper.instance.insertProduct(_onlineProduct!);
      widget.onProductAdded?.call(_onlineProduct!);

      if (mounted) {
        Navigator.pop(context, _onlineProduct);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Added "${_onlineProduct!.name}" to catalog!'),
            backgroundColor: AppColors.tagGreenText,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to add product: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _submitToAdmin() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final result = await RemoteCatalogService.instance.submitProductRequest(
        barcode: widget.barcode,
        name: _nameController.text.trim(),
        brand: _brandController.text.trim(),
        category: _selectedCategory,
        unitSize: _unitSizeController.text.trim(),
        notes: _notesController.text.trim(),
        shop: widget.shop,
      );

      if (mounted) {
        setState(() => _state = _DialogState.submitted);
        if (result == RequestSubmitResult.queuedOffline) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('You are offline. The request is saved and will be sent to the Admin automatically when you reconnect.'),
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to submit request: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(22),
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 200),
            child: _buildCurrentStateView(),
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStateView() {
    switch (_state) {
      case _DialogState.initial:
        return _buildInitialView();
      case _DialogState.checkingOnline:
        return _buildCheckingOnlineView();
      case _DialogState.foundOnline:
        return _buildFoundOnlineView();
      case _DialogState.notFoundOnline:
        return _buildNotFoundOnlineView();
      case _DialogState.fillForm:
        return _buildFillFormView();
      case _DialogState.submitted:
        return _buildSubmittedView();
    }
  }

  // ── 1. Initial State: Barcode Not Found (No database mention) ──────────────
  Widget _buildInitialView() {
    return Column(
      key: const ValueKey('initial'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: const Color(0xFFFEF2F2),
            borderRadius: BorderRadius.circular(14),
          ),
          child: const Icon(Icons.qr_code_scanner_rounded, color: Color(0xFFEF4444), size: 28),
        ),
        const SizedBox(height: 14),
        const Text(
          'Barcode Not Found',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Barcode "${widget.barcode}" was not found in your catalog.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 8),
        const Text(
          'Would you like to search the main online database for this product?',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: _checkOnline,
                icon: const Icon(Icons.cloud_outlined, size: 18),
                label: const Text('Check Online Database', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
      ],
    );
  }

  // ── 2. Loading State: Checking Online ─────────────────────────────────────
  Widget _buildCheckingOnlineView() {
    return Column(
      key: const ValueKey('checkingOnline'),
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 12),
        const SizedBox(
          width: 44,
          height: 44,
          child: CircularProgressIndicator(color: AppColors.emeraldPrimary, strokeWidth: 3),
        ),
        const SizedBox(height: 18),
        const Text(
          'Checking Online Database...',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
        ),
        const SizedBox(height: 8),
        Text(
          'Searching main catalog for "${widget.barcode}"',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  // ── 3A. Product Found Online ──────────────────────────────────────────────
  Widget _buildFoundOnlineView() {
    final p = _onlineProduct!;
    return Column(
      key: const ValueKey('foundOnline'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: const Color(0xFFF0FDFA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFF99F6E4)),
              ),
              child: const Icon(Icons.check_circle_outline_rounded, color: Color(0xFF0F766E), size: 24),
            ),
            const SizedBox(width: 12),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Product Found Online!',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                  Text(
                    'Retrieved from main online database',
                    style: TextStyle(fontSize: 12, color: Color(0xFF0F766E), fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p.name,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text('Brand: ${p.brand}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  const SizedBox(width: 12),
                  Text('Size: ${p.unitSize}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 4),
              Text('Category: ${p.category}', style: const TextStyle(fontSize: 12, color: Color(0xFF0F766E), fontWeight: FontWeight.w600)),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: _isSubmitting ? null : _addOnlineProductToCatalog,
                icon: const Icon(Icons.add_task_rounded, size: 18),
                label: _isSubmitting
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Add to Catalog & Use', style: TextStyle(fontWeight: FontWeight.w700)),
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
      ],
    );
  }

  // ── 3B. Missed Online: Proper Message & Prompt To Fill Form ───────────────
  Widget _buildNotFoundOnlineView() {
    return Column(
      key: const ValueKey('notFoundOnline'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: const Color(0xFFFFFBEB),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: const Icon(Icons.cloud_off_rounded, color: Color(0xFFD97706), size: 28),
        ),
        const SizedBox(height: 14),
        const Text(
          'Product Not Found Online',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Barcode "${widget.barcode}" was not found in the main online database either.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: const Row(
            children: [
              Icon(Icons.info_outline_rounded, color: AppColors.emeraldPrimary, size: 18),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Fill in the product details and send them to the Administrator to review and add to the system.',
                  style: TextStyle(fontSize: 11, color: Color(0xFF334155), height: 1.3),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(
              child: TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: () => setState(() => _state = _DialogState.fillForm),
                icon: const Icon(Icons.edit_note_rounded, size: 20),
                label: const Text('Fill Product Form', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
      ],
    );
  }

  // ── 4. Fill in Product Form & Send to Admin ────────────────────────────────
  Widget _buildFillFormView() {
    return Form(
      key: _formKey,
      child: Column(
        key: const ValueKey('fillForm'),
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.tagVioletBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.post_add_rounded, color: AppColors.secondary, size: 22),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Submit Product to Admin',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                    ),
                    Text(
                      'Admin will review and register this product',
                      style: TextStyle(fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Barcode (Read-only badge)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Row(
              children: [
                const Icon(Icons.qr_code_2_rounded, size: 18, color: Color(0xFF64748B)),
                const SizedBox(width: 8),
                Text(
                  'Barcode: ${widget.barcode}',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF1E293B)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Product Name
          const Text('Product Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          TextFormField(
            controller: _nameController,
            decoration: const InputDecoration(
              hintText: 'e.g. Pembe Maize Flour',
              prefixIcon: Icon(Icons.shopping_bag_outlined, size: 18),
              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter product name' : null,
          ),
          const SizedBox(height: 10),

          // Brand & Unit Size
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Brand *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _brandController,
                      decoration: const InputDecoration(
                        hintText: 'e.g. Pembe',
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Brand required' : null,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Unit Size *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    TextFormField(
                      controller: _unitSizeController,
                      decoration: const InputDecoration(
                        hintText: 'e.g. 2 kg or 500 ml',
                        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Size required' : null,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Category
          const Text('Category', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          DropdownButtonFormField<String>(
            initialValue: _selectedCategory,
            items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
            onChanged: (val) => setState(() => _selectedCategory = val ?? 'Food & Staples'),
            decoration: const InputDecoration(
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          const SizedBox(height: 10),

          // Optional Notes
          const Text('Note for Admin (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          TextFormField(
            controller: _notesController,
            decoration: const InputDecoration(
              hintText: 'e.g. Popular item requested by customers',
              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            ),
          ),
          const SizedBox(height: 20),

          // Actions
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => setState(() => _state = _DialogState.notFoundOnline),
                  child: const Text('Back', style: TextStyle(color: AppColors.textSecondary)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _isSubmitting ? null : _submitToAdmin,
                  icon: const Icon(Icons.send_rounded, size: 16),
                  label: _isSubmitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Text('Send to Admin', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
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
        ],
      ),
    );
  }

  // ── 5. Confirmation State: Request Sent to Admin ──────────────────────────
  Widget _buildSubmittedView() {
    return Column(
      key: const ValueKey('submitted'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: BoxDecoration(
            color: const Color(0xFFF0FDFA),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFF99F6E4)),
          ),
          child: const Icon(Icons.mark_email_read_rounded, color: Color(0xFF0F766E), size: 28),
        ),
        const SizedBox(height: 14),
        const Text(
          'Sent to Admin for Review',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Product details for "${_nameController.text.trim()}" have been sent to the Administrator.\n\nOnce reviewed and added, it will be available to all stores.',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.emeraldPrimary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
    );
  }
}
