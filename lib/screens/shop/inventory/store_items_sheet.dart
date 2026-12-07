import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/product.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import 'shop_add_stock_sheet.dart';

/// The main shop that owns a shop's store items (branches share the main
/// shop's codes, so an item is tracked the same way in every branch).
int storeOwnerId(Shop shop) => shop.parentId ?? shop.id!;

// ════════════════════════════════════════════════════════════════════════════
// List of store items
// ════════════════════════════════════════════════════════════════════════════

/// The shop's own codes for loose and unbranded goods: create, edit and
/// delete. The code identifies the item for stock and sales tracking; the
/// cashier adds it to the cart from "Browse stock" (it is not scanned).
class StoreItemsSheet extends StatefulWidget {
  final Shop shop;
  final VoidCallback? onChanged;
  const StoreItemsSheet({super.key, required this.shop, this.onChanged});

  static Future<void> show(BuildContext context, {required Shop shop, VoidCallback? onChanged}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StoreItemsSheet(shop: shop, onChanged: onChanged),
    );
  }

  @override
  State<StoreItemsSheet> createState() => _StoreItemsSheetState();
}

class _StoreItemsSheetState extends State<StoreItemsSheet> {
  List<({Product product, ShopItem? item})> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await DatabaseHelper.instance.getStoreItems(storeOwnerId(widget.shop), widget.shop.id!);
    if (mounted) {
      setState(() {
        _rows = rows;
        _loading = false;
      });
    }
  }

  void _changed() {
    widget.onChanged?.call();
    _load();
  }

  Future<void> _create() async {
    final p = await StoreItemFormSheet.show(context, shop: widget.shop);
    if (p != null) _changed();
  }

  Future<void> _edit(Product p) async {
    final saved = await StoreItemFormSheet.show(context, shop: widget.shop, existing: p);
    if (saved != null) _changed();
  }

  Future<void> _stockHere(Product p) async {
    await ShopAddStockSheet.show(context, shop: widget.shop, barcode: p.barcode, onInventoryChanged: widget.onChanged);
    _load();
  }

  Future<void> _delete(Product p) async {
    if (await confirmDeleteStoreItem(context, p.name)) {
      await DatabaseHelper.instance.deleteStoreItem(p.barcode);
      _changed();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.shop.currency;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(color: AppColors.slateBorder, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(color: AppColors.shopBgLight, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.qr_code_2_rounded, color: AppColors.emeraldPrimary),
                ),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Store Items', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                      Text('Own codes to track loose & unbranded goods',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ElevatedButton.icon(
              onPressed: _create,
              icon: const Icon(Icons.add_rounded, size: 20),
              label: const Text('New Store Item', style: TextStyle(fontWeight: FontWeight.w700)),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.emeraldPrimary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: _loading
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
                    )
                  : _rows.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.symmetric(vertical: 28, horizontal: 8),
                          child: Text(
                            'No store items yet.\n\nGive loose products i.e farm produce its own '
                            'code to track its stock and sales.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          itemCount: _rows.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: AppColors.borderSubtle),
                          itemBuilder: (_, i) {
                            final (:product, :item) = _rows[i];
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                              onTap: () => _edit(product),
                              title: Text(product.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                '${product.unitSize} · ${product.barcode}\n'
                                '${item == null ? 'Not stocked in this shop' : '$cur ${item.sellingPrice.toStringAsFixed(0)} · ${item.stockQuantity} in stock'}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: item == null ? AppColors.tagAmberText : AppColors.textSecondary,
                                ),
                              ),
                              isThreeLine: true,
                              trailing: PopupMenuButton<String>(
                                icon: const Icon(Icons.more_vert, size: 20, color: AppColors.textMuted),
                                onSelected: (v) {
                                  switch (v) {
                                    case 'edit':
                                      _edit(product);
                                    case 'stock':
                                      _stockHere(product);
                                    case 'delete':
                                      _delete(product);
                                  }
                                },
                                itemBuilder: (_) => [
                                  _menuItem('edit', Icons.edit_outlined, 'Edit Details'),
                                  if (item == null) _menuItem('stock', Icons.add_box_outlined, 'Stock in This Shop'),
                                  _menuItem('delete', Icons.delete_outline, 'Delete Store Item', danger: true),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

PopupMenuItem<String> _menuItem(String value, IconData icon, String label, {bool danger = false}) => PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 16, color: danger ? AppColors.error : AppColors.secondary),
          const SizedBox(width: 8),
          Text(label, style: danger ? const TextStyle(color: AppColors.error) : null),
        ],
      ),
    );

/// Ask before deleting a store item. Returns true to delete.
Future<bool> confirmDeleteStoreItem(BuildContext context, String name) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Delete store item?', style: TextStyle(fontWeight: FontWeight.w800)),
      content: Text(
        '"$name" and its stock are removed from every shop on this phone. '
        'Past sales stay in your sales history.',
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}

// ════════════════════════════════════════════════════════════════════════════
// Create / edit form
// ════════════════════════════════════════════════════════════════════════════

/// Create a store item (with a generated code, price and opening stock) or
/// edit an existing one's details. Returns the saved product.
class StoreItemFormSheet extends StatefulWidget {
  final Shop shop;
  final Product? existing;

  const StoreItemFormSheet({super.key, required this.shop, this.existing});

  static Future<Product?> show(BuildContext context, {required Shop shop, Product? existing}) {
    return showModalBottomSheet<Product?>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.94),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => StoreItemFormSheet(shop: shop, existing: existing),
    );
  }

  @override
  State<StoreItemFormSheet> createState() => _StoreItemFormSheetState();
}

class _StoreItemFormSheetState extends State<StoreItemFormSheet> {
  static const units = ['1 kg', '½ kg', '¼ kg', '1 litre', '½ litre', 'Gorogoro', 'Piece', 'Bunch', 'Packet'];
  static const categories = [
    'Food & Staples',
    'Grains & Cereals',
    'Fresh Produce',
    'Cooking Oil & Fats',
    'Spices & Seasoning',
    'Snacks & Confectionery',
    'Household & Laundry',
    'Other',
  ];

  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _brand = TextEditingController();
  final _customUnit = TextEditingController();
  final _price = TextEditingController();
  final _cost = TextEditingController();
  final _stock = TextEditingController(text: '0');
  final _low = TextEditingController(text: '5');

  String? _code;
  String? _unit = '1 kg';
  String _category = 'Food & Staples';
  bool _saving = false;
  String? _error;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existing;
    if (p != null) {
      _code = p.barcode;
      _name.text = p.name;
      _brand.text = p.brand;
      if (units.contains(p.unitSize)) {
        _unit = p.unitSize;
      } else {
        _unit = null;
        _customUnit.text = p.unitSize;
      }
      _category = p.category;
    } else {
      _newCode();
    }
  }

  @override
  void dispose() {
    for (final c in [_name, _brand, _customUnit, _price, _cost, _stock, _low]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _newCode() async {
    final code = await DatabaseHelper.instance.generateStoreBarcode();
    if (mounted) setState(() => _code = code);
  }

  String get _unitText => (_unit ?? _customUnit.text).trim();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_unitText.isEmpty) {
      setState(() => _error = 'Choose or type the unit you sell in.');
      return;
    }
    final code = _code;
    if (code == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final product = Product(
      barcode: code,
      name: _name.text.trim(),
      brand: _brand.text.trim().isEmpty ? 'Unbranded' : _brand.text.trim(),
      category: _category,
      unitSize: _unitText,
      storeShopId: storeOwnerId(widget.shop),
    );
    try {
      if (_isEdit) {
        await DatabaseHelper.instance.updateStoreItem(product);
      } else {
        await DatabaseHelper.instance.createStoreItem(
          product: product,
          shopId: widget.shop.id!,
          sellingPrice: double.parse(_price.text.trim()),
          costPrice: double.tryParse(_cost.text.trim()) ?? 0,
          stockQuantity: int.tryParse(_stock.text.trim()) ?? 0,
          lowStockThreshold: int.tryParse(_low.text.trim()) ?? 5,
        );
      }
      if (mounted) Navigator.pop(context, product);
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = '$e'.replaceFirst('Exception: ', '');
        });
      }
    }
  }

  InputDecoration _dec(String label, {String? hint, String? prefix, String? helper}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixText: prefix,
        helperText: helper,
        helperMaxLines: 3,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
      );

  String? _required(String? v) => (v ?? '').trim().isEmpty ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final cur = widget.shop.currency;
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + MediaQuery.of(context).viewInsets.bottom),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: AppColors.slateBorder, borderRadius: BorderRadius.circular(2)),
                ),
              ),
              Text(_isEdit ? 'Edit Store Item' : 'New Store Item',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              const Text('For loose or unbranded goods',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 16),

              // ── Barcode ──
              _barcodeSection(),
              const SizedBox(height: 16),

              // ── Details ──
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
                decoration: _dec('Item name *', hint: 'e.g. Sugar (loose), Rosecoco beans'),
                validator: _required,
              ),
              const SizedBox(height: 14),
              const Text('Sold per *', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final u in units)
                    ChoiceChip(
                      label: Text(u),
                      selected: _unit == u,
                      onSelected: (_) => setState(() => _unit = u),
                      selectedColor: AppColors.shopBgLight,
                    ),
                  ChoiceChip(
                    label: const Text('Other…'),
                    selected: _unit == null,
                    onSelected: (_) => setState(() => _unit = null),
                    selectedColor: AppColors.shopBgLight,
                  ),
                ],
              ),
              if (_unit == null) ...[
                const SizedBox(height: 8),
                TextFormField(
                  controller: _customUnit,
                  decoration: _dec('Unit', hint: 'e.g. 2 kg tin, Mug, 250 g'),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _brand,
                      textCapitalization: TextCapitalization.words,
                      decoration: _dec('Brand / source', hint: 'Unbranded'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: categories.contains(_category) ? _category : 'Other',
                      isExpanded: true,
                      decoration: _dec('Category'),
                      items: [for (final c in categories) DropdownMenuItem(value: c, child: Text(c, overflow: TextOverflow.ellipsis))],
                      onChanged: (v) => setState(() => _category = v ?? 'Other'),
                    ),
                  ),
                ],
              ),

              // ── Price & opening stock (new items) ──
              if (!_isEdit) ...[
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _price,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: _dec('Selling price *', prefix: '$cur '),
                        validator: (v) {
                          final p = double.tryParse((v ?? '').trim());
                          return p == null || p <= 0 ? 'Enter a price' : null;
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _cost,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: _dec('Cost price', prefix: '$cur '),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _stock,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: _dec('Opening stock'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: _low,
                        keyboardType: TextInputType.number,
                        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                        decoration: _dec('Low-stock alert at'),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'Change the price and stock from the item in your inventory.',
                  style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],

              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppColors.error, fontSize: 13)),
              ],
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: _saving || _code == null ? null : _save,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.emeraldPrimary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: _saving
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : Text(_isEdit ? 'Save Changes' : 'Create & Add to Stock',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barcodeSection() {
    final box = BoxDecoration(
      color: AppColors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.borderDefault),
    );
    if (_isEdit) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: box,
        child: Row(
          children: [
            const Icon(Icons.qr_code_2_rounded, color: AppColors.emeraldPrimary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('ITEM CODE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
                  Text(_code ?? '', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, letterSpacing: 1)),
                  const Text('The code never changes, so the item\'s sales history stays together.',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: box,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('ITEM CODE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.8)),
          Row(
            children: [
              Expanded(
                child: _code == null
                    ? const LinearProgressIndicator()
                    : Text(_code!, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
              ),
              TextButton.icon(
                onPressed: _newCode,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('New code'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
