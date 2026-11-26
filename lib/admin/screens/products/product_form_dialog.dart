import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../services/catalog_service.dart';
import '../../../theme/app_colors.dart';
import '../scan/scan_screen.dart';

/// Dialog for registering or editing a product's 5 essential fields.
/// When adding, the barcode can be filled by scanning instead of typing.
class ProductFormDialog extends StatefulWidget {
  final Product? product; // If null, creates new; if provided, edits existing
  final String? initialBarcode;

  const ProductFormDialog({super.key, this.product, this.initialBarcode});

  static Future<Product?> show(BuildContext context, {Product? product, String? initialBarcode}) {
    return showDialog<Product>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProductFormDialog(product: product, initialBarcode: initialBarcode),
    );
  }

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _barcodeController;
  late TextEditingController _nameController;
  late TextEditingController _brandController;
  late TextEditingController _categoryController;
  late TextEditingController _unitSizeController;

  bool _isSaving = false;
  String? _errorMessage;

  bool get _isEditing => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _barcodeController = TextEditingController(text: p?.barcode ?? widget.initialBarcode ?? '');
    _nameController = TextEditingController(text: p?.name ?? '');
    _brandController = TextEditingController(text: p?.brand ?? '');
    _categoryController = TextEditingController(text: p?.category ?? 'Food & Staples');
    _unitSizeController = TextEditingController(text: p?.unitSize ?? '');
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _nameController.dispose();
    _brandController.dispose();
    _categoryController.dispose();
    _unitSizeController.dispose();
    super.dispose();
  }

  /// Open the camera and fill the barcode field with the scanned code.
  Future<void> _scanBarcode() async {
    final code = await ScanScreen.captureBarcode(context);
    if (code == null || !mounted) return;
    setState(() {
      _barcodeController.text = code;
      _errorMessage = null;
    });
    try {
      final existing = await CatalogService.instance.getProductByBarcode(code);
      if (existing != null && mounted) {
        setState(() => _errorMessage = 'Barcode $code is already in the catalog as "${existing.name}".');
      }
    } catch (_) {
      // Duplicate check is advisory; saving re-checks.
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final barcode = _barcodeController.text.trim();
      final name = _nameController.text.trim();
      final brand = _brandController.text.trim();
      final category = _categoryController.text.trim();
      final unitSize = _unitSizeController.text.trim();

      if (_isEditing) {
        final updatedProduct = widget.product!.copyWith(
          barcode: barcode,
          name: name,
          brand: brand,
          category: category,
          unitSize: unitSize,
          updatedAt: DateTime.now(),
        );
        await CatalogService.instance.updateProduct(updatedProduct);
        if (mounted) Navigator.of(context).pop(updatedProduct);
      } else {
        final newProduct = Product(
          barcode: barcode,
          name: name,
          brand: brand,
          category: category,
          unitSize: unitSize,
        );
        final id = await CatalogService.instance.insertProduct(newProduct);
        final createdProduct = newProduct.copyWith(id: id);
        if (mounted) Navigator.of(context).pop(createdProduct);
      }
    } catch (e) {
      setState(() {
        _isSaving = false;
        _errorMessage = e.toString().replaceAll('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.tagCoralBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              _isEditing ? Icons.edit_note_rounded : Icons.add_box_rounded,
              color: AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            _isEditing ? 'Edit Product' : 'Add New Product',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_errorMessage != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    _errorMessage!,
                    style: const TextStyle(color: AppColors.error, fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ),
              ],

              // 1. Barcode
              const Text(
                '1. Barcode *',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _barcodeController,
                readOnly: _isEditing, // Lock barcode if editing existing product
                keyboardType: TextInputType.number,
                style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
                decoration: InputDecoration(
                  hintText: 'e.g. 6161100010214',
                  prefixIcon: const Icon(Icons.qr_code, color: AppColors.textSecondary, size: 18),
                  suffixText: _isEditing ? 'Locked' : null,
                  suffixIcon: _isEditing
                      ? null
                      : IconButton(
                          tooltip: 'Scan barcode',
                          icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.primary, size: 20),
                          onPressed: _isSaving ? null : _scanBarcode,
                        ),
                  helperText: _isEditing ? null : 'Tap the scanner icon to fill it with the camera',
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Barcode is required';
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // 2. Product Name
              const Text(
                '2. Product Name *',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'e.g. Pembe Maize Meal Flour',
                  prefixIcon: Icon(Icons.shopping_bag_outlined, color: AppColors.textSecondary, size: 18),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Product name is required';
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // 3. Brand
              const Text(
                '3. Brand *',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _brandController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'e.g. Pembe Flour Mills',
                  prefixIcon: Icon(Icons.verified_outlined, color: AppColors.textSecondary, size: 18),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Brand is required';
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // 4. Product Category
              const Text(
                '4. Product Category *',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _categoryController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'e.g. Food & Staples, Dairy, Beverages',
                  prefixIcon: Icon(Icons.category_outlined, color: AppColors.textSecondary, size: 18),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Category is required';
                  return null;
                },
              ),

              const SizedBox(height: 12),

              // 5. Unit / Package Size
              const Text(
                '5. Unit / Package Size *',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              TextFormField(
                controller: _unitSizeController,
                decoration: const InputDecoration(
                  hintText: 'e.g. 2 kg, 500 ml, 200 g, Pack of 6',
                  prefixIcon: Icon(Icons.scale_outlined, color: AppColors.textSecondary, size: 18),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) return 'Unit size is required';
                  return null;
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _submit,
          child: Text(_isSaving ? 'Saving...' : 'Save Product'),
        ),
      ],
    );
  }
}
