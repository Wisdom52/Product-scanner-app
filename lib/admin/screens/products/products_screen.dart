import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/category_pill.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../utils/barcode_check.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/suggest_field.dart';
import '../scan/product_detail_sheet.dart';
import '../scan/scan_screen.dart';
import 'product_form_dialog.dart';
import 'product_import_dialog.dart';

/// The master catalog: search, filter, edit, bulk edit and the trash.
class ProductsScreen extends StatefulWidget {
  final VoidCallback? onDatabaseChanged;

  const ProductsScreen({super.key, this.onDatabaseChanged});

  @override
  State<ProductsScreen> createState() => ProductsScreenState();
}

class ProductsScreenState extends State<ProductsScreen> {
  final TextEditingController _searchController = TextEditingController();

  List<Product> _products = [];
  List<String> _categories = [];
  String _selectedCategory = 'All';
  String _sortBy = 'name_asc';
  bool _isLoading = true;
  bool _trash = false;
  final Set<int> _selected = {};

  static const _sortLabels = {
    'name_asc': 'Name (A – Z)',
    'name_desc': 'Name (Z – A)',
    'brand_asc': 'Brand (A – Z)',
    'date_desc': 'Most recent first',
  };

  AdminAuthService get _auth => AdminAuthService.instance;

  @override
  void initState() {
    super.initState();
    refreshProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> refreshProducts() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        CatalogService.instance.getCategories(),
        CatalogService.instance.getProducts(
          searchQuery: _searchController.text,
          category: _selectedCategory,
          sortBy: _sortBy,
          trashed: _trash,
        ),
      ]);
      if (mounted) {
        final products = results[1] as List<Product>;
        final ids = {for (final p in products) p.id};
        setState(() {
          _categories = ['All', ...results[0] as List<String>];
          _products = products;
          _selected.removeWhere((id) => !ids.contains(id));
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _changed() {
    refreshProducts();
    widget.onDatabaseChanged?.call();
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.textPrimary,
    ));
  }

  void _setTrash(bool trash) {
    setState(() {
      _trash = trash;
      _selected.clear();
    });
    refreshProducts();
  }

  void _onCategorySelected(String category) {
    setState(() => _selectedCategory = category);
    refreshProducts();
  }

  Future<void> _openEditProduct(Product product) async {
    if (await ProductFormDialog.show(context, product: product) != null) _changed();
  }

  Future<void> _openAddProduct() async {
    if (await ProductFormDialog.show(context) != null) _changed();
  }

  Future<void> _openScanner() async {
    await ScanScreen.open(context, onDatabaseChanged: _changed);
    refreshProducts();
  }

  void _openImport() => ProductImportDialog.show(context, onImportCompleted: _changed);

  void _openDetail(Product product) {
    ProductDetailSheet.show(
      context,
      product: product,
      onEdited: () => _openEditProduct(product),
      onDeleted: _changed,
    );
  }

  // ── Single and bulk actions ───────────────────────────────────────────────

  Future<bool> _confirm(String title, String body, String action, {bool danger = true}) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: danger
                ? ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white)
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _trashProducts(List<Product> items) async {
    final label = items.length == 1 ? '"${items.first.name}"' : '${items.length} products';
    if (!await _confirm(
        'Move to trash?',
        'Shops will stop finding $label. You can restore ${items.length == 1 ? 'it' : 'them'} from the trash at any time.',
        'Move to Trash')) {
      return;
    }
    try {
      final n = await CatalogService.instance.trashProducts([for (final p in items) p.id!]);
      _selected.clear();
      _changed();
      _snack('Moved $n product${n == 1 ? '' : 's'} to the trash');
    } catch (e) {
      _snack('Could not move to trash: $e', error: true);
    }
  }

  Future<void> _restoreProducts(List<Product> items) async {
    try {
      final n = await CatalogService.instance.restoreProducts([for (final p in items) p.id!]);
      _selected.clear();
      _changed();
      _snack('Restored $n product${n == 1 ? '' : 's'}');
    } catch (e) {
      _snack('Could not restore: $e', error: true);
    }
  }

  Future<void> _purgeProducts(List<Product> items) async {
    final label = items.length == 1 ? '"${items.first.name}"' : '${items.length} products';
    if (!await _confirm(
        'Delete permanently?',
        '$label will be removed for good. Their history stays in the audit log. This cannot be undone.',
        'Delete Permanently')) {
      return;
    }
    try {
      final n = await CatalogService.instance.purgeProducts([for (final p in items) p.id!]);
      _selected.clear();
      _changed();
      _snack('Deleted $n product${n == 1 ? '' : 's'} permanently');
    } catch (e) {
      _snack('Could not delete: $e', error: true);
    }
  }

  Future<void> _bulkSet(String kind) async {
    final ids = _selected.toList();
    final names = await CatalogService.instance.getTaxonomyNames(kind).catchError((_) => <String>[]);
    if (!mounted) return;
    final controller = TextEditingController();
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Set $kind for ${ids.length} product${ids.length == 1 ? '' : 's'}'),
        content: SizedBox(
          width: 380,
          child: SuggestField(
            controller: controller,
            options: names,
            hintText: kind == 'brand' ? 'Brand name' : 'Category name',
            icon: kind == 'brand' ? Icons.verified_outlined : Icons.category_outlined,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Apply')),
        ],
      ),
    );
    controller.dispose();
    if (value == null || value.isEmpty) return;
    try {
      final n = await CatalogService.instance.bulkUpdate(
        ids,
        category: kind == 'category' ? value : null,
        brand: kind == 'brand' ? value : null,
      );
      _selected.clear();
      _changed();
      _snack('Updated $n product${n == 1 ? '' : 's'}');
    } catch (e) {
      _snack('Bulk update failed: $e', error: true);
    }
  }

  List<Product> get _selectedProducts => [
        for (final p in _products)
          if (_selected.contains(p.id)) p
      ];

  @override
  Widget build(BuildContext context) {
    return AdminBreakpoints.isCompact(context) ? _buildCompact() : _buildDesktop();
  }

  // ── Desktop ───────────────────────────────────────────────────────────────

  Widget _buildDesktop() {
    final count = _products.length;
    final canEdit = _auth.canEditCatalog;
    return AdminPage(
      title: _trash ? 'Catalog Trash' : 'Product Catalog',
      subtitle: _trash
          ? '$count product${count == 1 ? '' : 's'} in the trash · shops cannot find these'
          : 'Master catalog shared with every shop · $count product${count == 1 ? '' : 's'} shown',
      scrollable: false,
      actions: [
        if (canEdit && !_trash) ...[
          AdminButton(label: 'Import', icon: Icons.upload_file_rounded, onPressed: _openImport),
          AdminButton(label: 'Scan Barcode', icon: Icons.qr_code_scanner_rounded, onPressed: _openScanner),
          AdminButton(label: 'Add Product', icon: Icons.add_rounded, primary: true, onPressed: _openAddProduct),
        ],
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _selected.isEmpty ? _toolbar() : _bulkBar(),
          const SizedBox(height: 16),
          Expanded(child: _table()),
        ],
      ),
    );
  }

  Widget _toolbar() {
    final selectedCategory = _categories.where((c) => c.toLowerCase() == _selectedCategory.toLowerCase()).firstOrNull;
    return Row(
      children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Active'), icon: Icon(Icons.inventory_2_outlined, size: 16)),
            ButtonSegment(value: true, label: Text('Trash'), icon: Icon(Icons.delete_outline_rounded, size: 16)),
          ],
          selected: {_trash},
          showSelectedIcon: false,
          onSelectionChanged: (s) => _setTrash(s.first),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: TextField(
                controller: _searchController,
                onChanged: (_) {
                  setState(() {});
                  refreshProducts();
                },
                decoration: InputDecoration(
                  isDense: true,
                  fillColor: Colors.white,
                  hintText: 'Search barcode, name or brand',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppColors.textMuted),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() {});
                            refreshProducts();
                          },
                        )
                      : null,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 12),
        _dropdown<String>(
          icon: Icons.filter_list_rounded,
          value: selectedCategory,
          hint: 'All categories',
          items: {for (final c in _categories) c: c == 'All' ? 'All categories' : c},
          onChanged: _onCategorySelected,
        ),
        const SizedBox(width: 12),
        _dropdown<String>(
          icon: Icons.swap_vert_rounded,
          value: _sortBy,
          hint: 'Sort',
          items: _sortLabels,
          onChanged: (v) {
            setState(() => _sortBy = v);
            refreshProducts();
          },
        ),
        const SizedBox(width: 8),
        if (_isLoading)
          const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.emeraldPrimary),
          ),
        IconButton(
          tooltip: 'Refresh',
          onPressed: refreshProducts,
          icon: const Icon(Icons.refresh_rounded, color: AppColors.textSecondary),
        ),
      ],
    );
  }

  Widget _bulkBar() {
    final n = _selected.length;
    final items = _selectedProducts;
    return Container(
      height: 46,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: AppColors.shopBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCCFBF1)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Clear selection',
            visualDensity: VisualDensity.compact,
            onPressed: () => setState(_selected.clear),
            icon: const Icon(Icons.close_rounded, size: 18),
          ),
          Text('$n selected', style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.emeraldPrimary)),
          const Spacer(),
          if (!_trash) ...[
            TextButton.icon(
              onPressed: () => _bulkSet('category'),
              icon: const Icon(Icons.category_outlined, size: 16),
              label: const Text('Set category'),
            ),
            TextButton.icon(
              onPressed: () => _bulkSet('brand'),
              icon: const Icon(Icons.verified_outlined, size: 16),
              label: const Text('Set brand'),
            ),
            TextButton.icon(
              onPressed: () => _trashProducts(items),
              style: TextButton.styleFrom(foregroundColor: AppColors.error),
              icon: const Icon(Icons.delete_outline_rounded, size: 16),
              label: const Text('Move to trash'),
            ),
          ] else ...[
            TextButton.icon(
              onPressed: () => _restoreProducts(items),
              icon: const Icon(Icons.restore_from_trash_rounded, size: 16),
              label: const Text('Restore'),
            ),
            if (_auth.isSuperAdmin)
              TextButton.icon(
                onPressed: () => _purgeProducts(items),
                style: TextButton.styleFrom(foregroundColor: AppColors.error),
                icon: const Icon(Icons.delete_forever_rounded, size: 16),
                label: const Text('Delete permanently'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _dropdown<T>({
    required IconData icon,
    required T? value,
    required String hint,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Container(
      height: 46,
      padding: const EdgeInsets.only(left: 12, right: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppColors.textMuted),
          const SizedBox(width: 8),
          DropdownButtonHideUnderline(
            child: DropdownButton<T>(
              value: value,
              hint: Text(hint, style: const TextStyle(fontSize: 13)),
              borderRadius: BorderRadius.circular(12),
              dropdownColor: Colors.white,
              icon: const Icon(Icons.keyboard_arrow_down_rounded, color: AppColors.textMuted),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
              items: [
                for (final e in items.entries) DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) onChanged(v);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _table() {
    final dateFormat = DateFormat('d MMM yyyy');
    final canEdit = _auth.canEditCatalog;
    final allSelected = _products.isNotEmpty && _selected.length == _products.length;
    return AdminTable(
      expand: true,
      columns: [
        if (canEdit) const AdminColumn('', width: 32),
        const AdminColumn('Product', flex: 5),
        const AdminColumn('Category', flex: 3),
        const AdminColumn('Unit Size', flex: 2),
        const AdminColumn('Barcode', flex: 3),
        AdminColumn(_trash ? 'Trashed' : 'Added', flex: 2),
        if (canEdit) const AdminColumn('', width: 88, alignEnd: true),
      ],
      headerCells: canEdit
          ? {
              0: Checkbox(
                value: allSelected ? true : (_selected.isEmpty ? false : null),
                tristate: true,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onChanged: (_) => setState(() {
                  if (allSelected) {
                    _selected.clear();
                  } else {
                    _selected.addAll([for (final p in _products) p.id!]);
                  }
                }),
              ),
            }
          : const {},
      rowCount: _products.length,
      onRowTap: (i) => _openDetail(_products[i]),
      empty: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary))
          : SingleChildScrollView(
              child: EmptyStateWidget(
                icon: _trash ? Icons.delete_outline_rounded : Icons.inventory_2_outlined,
                title: _trash ? 'The trash is empty' : 'No products found',
                description: _searchController.text.isNotEmpty
                    ? 'Nothing matched "${_searchController.text}". Try a different search.'
                    : _trash
                        ? 'Products you move to the trash appear here and can be restored.'
                        : 'No products in this category yet.',
                accentColor: AppColors.emeraldPrimary,
                actionLabel: canEdit && !_trash ? 'Add Product' : null,
                onAction: canEdit && !_trash ? _openAddProduct : null,
              ),
            ),
      cells: (i) {
        final p = _products[i];
        final status = BarcodeCheck.check(p.barcode);
        return [
          if (canEdit)
            Checkbox(
              value: _selected.contains(p.id),
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: (v) => setState(() => v == true ? _selected.add(p.id!) : _selected.remove(p.id)),
            ),
          AdminCellText(p.name, secondary: p.brand),
          AdminBadge.category(p.category),
          Text(p.unitSize, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(child: AdminCellText(p.barcode, mono: true)),
              if (status != BarcodeStatus.valid) ...[
                const SizedBox(width: 6),
                Tooltip(
                  message: BarcodeCheck.message(p.barcode) ?? '',
                  child: Icon(
                    status == BarcodeStatus.badCheckDigit ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                    size: 15,
                    color: status == BarcodeStatus.badCheckDigit ? AppColors.tagAmberText : AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
          Text(dateFormat.format((_trash ? p.deletedAt ?? p.updatedAt : p.createdAt).toLocal()),
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          if (canEdit)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: _trash
                  ? [
                      IconButton(
                        tooltip: 'Restore',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _restoreProducts([p]),
                        icon: const Icon(Icons.restore_from_trash_rounded, size: 18, color: AppColors.emeraldPrimary),
                      ),
                      if (_auth.isSuperAdmin)
                        IconButton(
                          tooltip: 'Delete permanently',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _purgeProducts([p]),
                          icon: const Icon(Icons.delete_forever_rounded, size: 18, color: AppColors.error),
                        ),
                    ]
                  : [
                      IconButton(
                        tooltip: 'Edit',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _openEditProduct(p),
                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                      ),
                      IconButton(
                        tooltip: 'Move to trash',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _trashProducts([p]),
                        icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppColors.error),
                      ),
                    ],
            ),
        ];
      },
    );
  }

  // ── Phone ─────────────────────────────────────────────────────────────────

  void _showSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text('Sort by', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              ),
            ),
            for (final e in _sortLabels.entries)
              ListTile(
                title: Text(e.value),
                trailing: _sortBy == e.key ? const Icon(Icons.check_rounded, color: AppColors.emeraldPrimary) : null,
                onTap: () {
                  setState(() => _sortBy = e.key);
                  Navigator.pop(ctx);
                  refreshProducts();
                },
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompact() {
    final canEdit = _auth.canEditCatalog;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(_trash ? 'Catalog Trash' : 'Product Catalog',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: _trash ? 'Show active products' : 'Show trash',
            icon: Icon(_trash ? Icons.inventory_2_outlined : Icons.delete_outline_rounded, size: 21),
            onPressed: () => _setTrash(!_trash),
          ),
          if (canEdit && !_trash)
            IconButton(
              tooltip: 'Import products',
              icon: const Icon(Icons.upload_file_rounded, size: 21),
              onPressed: _openImport,
            ),
          IconButton(tooltip: 'Sort', icon: const Icon(Icons.tune_rounded, size: 20), onPressed: _showSortSheet),
        ],
      ),
      floatingActionButton: canEdit && !_trash
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FloatingActionButton.extended(
                  heroTag: 'catalog_scan',
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.emeraldPrimary,
                  icon: const Icon(Icons.qr_code_scanner_rounded),
                  label: const Text('Scan', style: TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: _openScanner,
                ),
                const SizedBox(width: 10),
                FloatingActionButton.extended(
                  heroTag: 'catalog_add',
                  backgroundColor: AppColors.emeraldPrimary,
                  foregroundColor: Colors.white,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text('Add', style: TextStyle(fontWeight: FontWeight.w700)),
                  onPressed: _openAddProduct,
                ),
              ],
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              children: [
                TextField(
                  controller: _searchController,
                  onChanged: (_) {
                    setState(() {});
                    refreshProducts();
                  },
                  decoration: InputDecoration(
                    hintText: 'Search barcode, name or brand',
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                              refreshProducts();
                            },
                          )
                        : null,
                  ),
                ),
                const SizedBox(height: 10),
                if (_categories.isNotEmpty)
                  SizedBox(
                    height: 36,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) => CategoryPill(
                        label: _categories[i],
                        isSelected: _selectedCategory.toLowerCase() == _categories[i].toLowerCase(),
                        selectedColor: AppColors.emeraldPrimary,
                        onTap: () => _onCategorySelected(_categories[i]),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary))
                : _products.isEmpty
                    ? EmptyStateWidget(
                        icon: _trash ? Icons.delete_outline_rounded : Icons.inventory_2_outlined,
                        title: _trash ? 'The trash is empty' : 'No products found',
                        description: _trash
                            ? 'Products you move to the trash appear here and can be restored.'
                            : 'Try a different search or category.',
                        accentColor: AppColors.emeraldPrimary,
                      )
                    : RefreshIndicator(
                        color: AppColors.emeraldPrimary,
                        onRefresh: refreshProducts,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                          itemCount: _products.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 10),
                          itemBuilder: (ctx, i) => _productCard(_products[i]),
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _productCard(Product p) {
    final status = BarcodeCheck.check(p.barcode);
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.borderDefault),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _openDetail(p),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.brand.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textMuted,
                            letterSpacing: 0.5)),
                    const SizedBox(height: 2),
                    Text(p.name,
                        style:
                            const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        AdminBadge.category(p.category),
                        AdminBadge.neutral(p.unitSize),
                        Text(p.barcode,
                            style:
                                const TextStyle(fontFamily: 'monospace', fontSize: 12, color: AppColors.textSecondary)),
                        if (status == BarcodeStatus.badCheckDigit)
                          const Icon(Icons.warning_amber_rounded, size: 15, color: AppColors.tagAmberText),
                      ],
                    ),
                  ],
                ),
              ),
              if (_trash && _auth.canEditCatalog)
                IconButton(
                  tooltip: 'Restore',
                  onPressed: () => _restoreProducts([p]),
                  icon: const Icon(Icons.restore_from_trash_rounded, color: AppColors.emeraldPrimary),
                )
              else
                const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}
