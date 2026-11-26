import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../services/catalog_service.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';

/// Modal bottom sheet for registering a newly scanned or unmapped barcode.
/// Strictly implements the 5 essential fields defined in DESCRIPTION.docx:
/// 1. Barcode (required; auto-populated and locked)
/// 2. Product Name (required)
/// 3. Brand (required)
/// 4. Product Category (required)
/// 5. Unit / Package Size (required)
class ProductRegistrationSheet extends StatefulWidget {
  final String barcode;
  final VoidCallback? onProductSaved;

  const ProductRegistrationSheet({
    super.key,
    required this.barcode,
    this.onProductSaved,
  });

  static Future<Product?> show(
    BuildContext context, {
    required String barcode,
    VoidCallback? onProductSaved,
  }) {
    return showModalBottomSheet<Product>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ProductRegistrationSheet(
        barcode: barcode,
        onProductSaved: onProductSaved,
      ),
    );
  }

  @override
  State<ProductRegistrationSheet> createState() => _ProductRegistrationSheetState();
}

class _ProductRegistrationSheetState extends State<ProductRegistrationSheet> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _barcodeController;
  late TextEditingController _nameController;
  late TextEditingController _brandController;
  late TextEditingController _unitSizeController;

  String _selectedCategory = 'Food & Staples';
  bool _isCustomCategory = false;
  final TextEditingController _customCategoryController = TextEditingController();

  bool _isSaving = false;
  String? _errorMessage;

  final List<String> _standardCategories = [
    'Food & Staples',
    'Dairy & Chilled',
    'Beverages',
    'Household & Laundry',
    'Personal Care',
    'Spices & Seasoning',
    'Bakery & Snacks',
    'Baby Products',
    'Other (Enter custom)',
  ];

  @override
  void initState() {
    super.initState();
    _barcodeController = TextEditingController(text: widget.barcode);
    _nameController = TextEditingController();
    _brandController = TextEditingController();
    _unitSizeController = TextEditingController();
  }

  @override
  void dispose() {
    _barcodeController.dispose();
    _nameController.dispose();
    _brandController.dispose();
    _unitSizeController.dispose();
    _customCategoryController.dispose();
    super.dispose();
  }

  Future<void> _saveProduct() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final finalCategory = _isCustomCategory
        ? _customCategoryController.text.trim()
        : _selectedCategory;

    final newProduct = Product(
      barcode: _barcodeController.text.trim(),
      name: _nameController.text.trim(),
      brand: _brandController.text.trim(),
      category: finalCategory,
      unitSize: _unitSizeController.text.trim(),
    );

    try {
      final id = await CatalogService.instance.insertProduct(newProduct);
      final savedProduct = newProduct.copyWith(id: id);

      // Log the scan match
      await DatabaseHelper.instance.logScan(
        barcode: savedProduct.barcode,
        productName: savedProduct.name,
        isMatched: true,
      );

      widget.onProductSaved?.call();

      if (mounted) {
        Navigator.of(context).pop(savedProduct);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: AppColors.textPrimary,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            content: Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.primary, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Registered "${savedProduct.name}" successfully!',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        );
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
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 16,
        bottom: bottomInset + 20,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top drag bar handle
              Center(
                child: Container(
                  width: 48,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: AppColors.borderDefault,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),

              // Sheet Title & Description
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: AppColors.tagCoralBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.app_registration_rounded,
                      color: AppColors.primary,
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Register New Product',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                            letterSpacing: -0.3,
                          ),
                        ),
                        Text(
                          'Barcode not found. Complete 5 required fields.',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary),
                  ),
                ],
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.errorBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 20),

              // Field 1: Barcode (Auto-populated, locked/read-only)
              _buildFieldLabel('1. Barcode (Read-only, auto-detected)', isRequired: true),
              TextFormField(
                controller: _barcodeController,
                readOnly: true,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.qr_code_scanner, color: AppColors.primary),
                  fillColor: AppColors.surfaceContainerLow,
                  suffixIcon: Container(
                    margin: const EdgeInsets.all(8),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.tagGreenBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Text(
                      'LOCKED',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: AppColors.tagGreenText,
                      ),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 14),

              // Field 2: Product Name
              _buildFieldLabel('2. Product Name', isRequired: true),
              TextFormField(
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'e.g. Pembe Maize Meal Flour',
                  prefixIcon: Icon(Icons.shopping_bag_outlined, color: AppColors.textSecondary),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Product name is required';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 14),

              // Field 3: Brand
              _buildFieldLabel('3. Brand', isRequired: true),
              TextFormField(
                controller: _brandController,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'e.g. Pembe Flour Mills / Brookside',
                  prefixIcon: Icon(Icons.verified_outlined, color: AppColors.textSecondary),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Brand is required';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 14),

              // Field 4: Product Category
              _buildFieldLabel('4. Product Category', isRequired: true),
              DropdownButtonFormField<String>(
                initialValue: _selectedCategory,
                items: _standardCategories.map((cat) {
                  return DropdownMenuItem(
                    value: cat,
                    child: Text(cat, style: const TextStyle(fontSize: 14)),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) {
                    setState(() {
                      _selectedCategory = val;
                      _isCustomCategory = val == 'Other (Enter custom)';
                    });
                  }
                },
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.category_outlined, color: AppColors.textSecondary),
                ),
              ),

              if (_isCustomCategory) ...[
                const SizedBox(height: 10),
                TextFormField(
                  controller: _customCategoryController,
                  decoration: const InputDecoration(
                    hintText: 'Enter specific category name',
                    prefixIcon: Icon(Icons.edit_note, color: AppColors.textSecondary),
                  ),
                  validator: (val) {
                    if (_isCustomCategory && (val == null || val.trim().isEmpty)) {
                      return 'Please type your custom category name';
                    }
                    return null;
                  },
                ),
              ],

              const SizedBox(height: 14),

              // Field 5: Unit / Package Size
              _buildFieldLabel('5. Unit / Package Size', isRequired: true),
              TextFormField(
                controller: _unitSizeController,
                decoration: const InputDecoration(
                  hintText: 'e.g. 500 ml, 2 kg, 200 g, 1 Litre, Pack of 6',
                  prefixIcon: Icon(Icons.scale_outlined, color: AppColors.textSecondary),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Unit / Package size is required';
                  }
                  return null;
                },
              ),

              const SizedBox(height: 24),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _saveProduct,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_rounded, size: 20),
                      label: Text(_isSaving ? 'Saving...' : 'Save Product'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFieldLabel(String label, {bool isRequired = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          if (isRequired)
            const Text(
              ' *',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
              ),
            ),
        ],
      ),
    );
  }
}
