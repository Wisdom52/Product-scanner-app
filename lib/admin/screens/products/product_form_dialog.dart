import 'dart:async';
import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../services/online_lookup_service.dart';
import '../../../theme/app_colors.dart';
import '../../services/catalog_service.dart';
import '../../utils/barcode_check.dart';
import '../../widgets/suggest_field.dart';
import '../scan/scan_screen.dart';

/// Dialog for adding or editing a product's 5 catalog fields.
///
/// - Warns about barcodes with a wrong check digit or a non-standard format.
/// - Checks right away whether the barcode is already used (incl. trash and
///   extra barcodes).
/// - "Auto-fill" pulls name, brand, size and category from Open Food Facts.
/// - Category and brand suggest the managed names to keep spelling consistent.
class ProductFormDialog extends StatefulWidget {
  final Product? product; // null = create
  final String? initialBarcode;

  /// Keep the barcode fixed (e.g. it came from a scan).
  final bool lockBarcode;

  const ProductFormDialog({super.key, this.product, this.initialBarcode, this.lockBarcode = false});

  static Future<Product?> show(
    BuildContext context, {
    Product? product,
    String? initialBarcode,
    bool lockBarcode = false,
  }) {
    return showDialog<Product>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => ProductFormDialog(
        product: product,
        initialBarcode: initialBarcode,
        lockBarcode: lockBarcode,
      ),
    );
  }

  @override
  State<ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<ProductFormDialog> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _barcodeController;
  late final TextEditingController _nameController;
  late final TextEditingController _brandController;
  late final TextEditingController _categoryController;
  late final TextEditingController _unitSizeController;

  bool _isSaving = false;
  bool _isAutoFilling = false;
  String? _errorMessage;
  String? _conflict;
  String? _autoFillNote;
  Timer? _conflictDebounce;

  List<String> _categories = const [];
  List<String> _brands = const [];

  bool get _isEditing => widget.product != null;
  bool get _barcodeLocked => _isEditing || widget.lockBarcode;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _barcodeController = TextEditingController(text: p?.barcode ?? widget.initialBarcode ?? '');
    _nameController = TextEditingController(text: p?.name ?? '');
    _brandController = TextEditingController(text: p?.brand ?? '');
    _categoryController = TextEditingController(text: p?.category ?? '');
    _unitSizeController = TextEditingController(text: p?.unitSize ?? '');
    _barcodeController.addListener(_onBarcodeChanged);
    _loadSuggestions();
    if (!_isEditing && _barcodeController.text.isNotEmpty) _checkConflict();
  }

  @override
  void dispose() {
    _conflictDebounce?.cancel();
    _barcodeController.dispose();
    _nameController.dispose();
    _brandController.dispose();
    _categoryController.dispose();
    _unitSizeController.dispose();
    super.dispose();
  }

  Future<void> _loadSuggestions() async {
    try {
      final results = await Future.wait([
        CatalogService.instance.getTaxonomyNames('category'),
        CatalogService.instance.getTaxonomyNames('brand'),
      ]);
      if (mounted) {
        setState(() {
          _categories = results[0];
          _brands = results[1];
        });
      }
    } catch (_) {
      // Suggestions are optional.
    }
  }

  void _onBarcodeChanged() {
    setState(() {}); // refresh the check-digit hint
    if (_isEditing) return;
    _conflictDebounce?.cancel();
    _conflictDebounce = Timer(const Duration(milliseconds: 500), _checkConflict);
  }

  Future<void> _checkConflict() async {
    final code = _barcodeController.text.trim();
    if (code.isEmpty) {
      setState(() => _conflict = null);
      return;
    }
    try {
      final conflict = await CatalogService.instance.barcodeConflict(code);
      if (mounted && _barcodeController.text.trim() == code) setState(() => _conflict = conflict);
    } catch (_) {
      // Advisory only; saving re-checks.
    }
  }

  /// Open the camera and fill the barcode field with the scanned code.
  Future<void> _scanBarcode() async {
    final code = await ScanScreen.captureBarcode(context);
    if (code == null || !mounted) return;
    _barcodeController.text = code;
  }

  Future<void> _autoFill() async {
    final code = _barcodeController.text.trim();
    if (code.isEmpty) return;
    setState(() {
      _isAutoFilling = true;
      _autoFillNote = null;
    });
    final hint = await OnlineLookupService.instance.lookupBarcode(code);
    if (!mounted) return;
    setState(() {
      _isAutoFilling = false;
      if (hint == null) {
        _autoFillNote = 'No public record found for this barcode.';
        return;
      }
      var filled = 0;
      void fill(TextEditingController c, String v) {
        if (v.trim().isEmpty || v == 'General' || v == 'Standard') return;
        if (c.text.trim().isEmpty || _isEditing) {
          c.text = v.trim();
          filled++;
        }
      }

      fill(_nameController, hint.name);
      fill(_brandController, hint.brand);
      fill(_unitSizeController, hint.unitSize);
      fill(_categoryController, _matchCategory(hint.category));
      _autoFillNote = filled == 0
          ? 'Public record found, but your fields are already filled in.'
          : 'Filled $filled field${filled == 1 ? '' : 's'} from Open Food Facts. Please check them.';
    });
  }

  /// Use the managed spelling when the public category matches one.
  String _matchCategory(String raw) {
    for (final c in _categories) {
      if (c.toLowerCase() == raw.toLowerCase()) return c;
    }
    return raw;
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
        final updated = widget.product!.copyWith(
          barcode: barcode,
          name: name,
          brand: brand,
          category: category,
          unitSize: unitSize,
          updatedAt: DateTime.now(),
        );
        await CatalogService.instance.updateProduct(updated);
        if (mounted) Navigator.of(context).pop(updated);
      } else {
        final created = Product(barcode: barcode, name: name, brand: brand, category: category, unitSize: unitSize);
        final id = await CatalogService.instance.insertProduct(created);
        if (mounted) Navigator.of(context).pop(created.copyWith(id: id));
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
    final barcodeNote = BarcodeCheck.message(_barcodeController.text);
    final badCheckDigit = BarcodeCheck.check(_barcodeController.text) == BarcodeStatus.badCheckDigit;

    return AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titlePadding: const EdgeInsets.fromLTRB(24, 22, 16, 0),
      title: Row(
        children: [
          Container(
            width: 36, height: 36,
            decoration: BoxDecoration(color: AppColors.shopBgLight, borderRadius: BorderRadius.circular(10)),
            child: Icon(_isEditing ? Icons.edit_note_rounded : Icons.add_box_rounded,
                color: AppColors.emeraldPrimary, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(_isEditing ? 'Edit Product' : 'Add Product',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          TextButton.icon(
            onPressed: _isSaving || _isAutoFilling || _barcodeController.text.trim().isEmpty ? null : _autoFill,
            icon: _isAutoFilling
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome_rounded, size: 16),
            label: const Text('Auto-fill'),
          ),
        ],
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_errorMessage != null) _banner(_errorMessage!, AppColors.error, AppColors.errorBg),
                if (_autoFillNote != null)
                  _banner(_autoFillNote!, AppColors.emeraldPrimary, AppColors.shopBg, icon: Icons.auto_awesome_rounded),

                _label('Barcode'),
                TextFormField(
                  controller: _barcodeController,
                  readOnly: _barcodeLocked,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    hintText: 'e.g. 6161100010214',
                    prefixIcon: const Icon(Icons.qr_code, color: AppColors.textSecondary, size: 18),
                    suffixText: _barcodeLocked ? 'Locked' : null,
                    suffixIcon: _barcodeLocked
                        ? null
                        : IconButton(
                            tooltip: 'Scan barcode',
                            icon: const Icon(Icons.qr_code_scanner_rounded, color: AppColors.emeraldPrimary, size: 20),
                            onPressed: _isSaving ? null : _scanBarcode,
                          ),
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty) ? 'Barcode is required' : null,
                ),
                if (_conflict != null && !_isEditing)
                  _hint(_conflict!, AppColors.error, Icons.block_rounded)
                else if (barcodeNote != null && _barcodeController.text.trim().isNotEmpty)
                  _hint(barcodeNote, badCheckDigit ? AppColors.tagAmberText : AppColors.textMuted,
                      badCheckDigit ? Icons.warning_amber_rounded : Icons.info_outline_rounded),

                const SizedBox(height: 14),
                _label('Product name'),
                TextFormField(
                  controller: _nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Pembe Maize Meal Flour',
                    prefixIcon: Icon(Icons.shopping_bag_outlined, color: AppColors.textSecondary, size: 18),
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty) ? 'Product name is required' : null,
                ),

                const SizedBox(height: 14),
                _label('Brand'),
                SuggestField(
                  controller: _brandController,
                  options: _brands,
                  hintText: 'e.g. Pembe Flour Mills',
                  icon: Icons.verified_outlined,
                  validator: (val) => (val == null || val.trim().isEmpty) ? 'Brand is required' : null,
                ),

                const SizedBox(height: 14),
                _label('Category'),
                SuggestField(
                  controller: _categoryController,
                  options: _categories,
                  hintText: 'e.g. Food & Staples',
                  icon: Icons.category_outlined,
                  validator: (val) => (val == null || val.trim().isEmpty) ? 'Category is required' : null,
                ),

                const SizedBox(height: 14),
                _label('Unit / package size'),
                TextFormField(
                  controller: _unitSizeController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. 2 kg, 500 ml, Pack of 6',
                    prefixIcon: Icon(Icons.scale_outlined, color: AppColors.textSecondary, size: 18),
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty) ? 'Unit size is required' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: _isSaving || (_conflict != null && !_isEditing) ? null : _submit,
          child: Text(_isSaving ? 'Saving…' : 'Save Product'),
        ),
      ],
    );
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
      );

  Widget _hint(String text, Color color, IconData icon) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Expanded(child: Text(text, style: TextStyle(fontSize: 11.5, color: color, height: 1.35))),
          ],
        ),
      );

  Widget _banner(String text, Color fg, Color bg, {IconData icon = Icons.error_outline_rounded}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(10),
        margin: const EdgeInsets.only(bottom: 12),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600))),
          ],
        ),
      );
}
