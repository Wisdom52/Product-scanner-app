import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../services/catalog_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/barcode_strip.dart';
import '../../../widgets/category_pill.dart';
import '../../../widgets/empty_state.dart';
import '../scan/product_detail_sheet.dart';
import '../scan/scan_screen.dart';
import 'product_form_dialog.dart';
import 'product_import_dialog.dart';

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
      final fetchedCategories = await CatalogService.instance.getCategories();
      final fetchedProducts = await CatalogService.instance.getProducts(
        searchQuery: _searchController.text,
        category: _selectedCategory,
        sortBy: _sortBy,
      );

      if (mounted) {
        setState(() {
          _categories = ['All', ...fetchedCategories];
          _products = fetchedProducts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onCategorySelected(String category) {
    setState(() => _selectedCategory = category);
    refreshProducts();
  }

  void _onSearchChanged(String query) {
    refreshProducts();
  }

  void _showSortSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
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
            const Text(
              'Sort Catalog By',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            _buildSortOption('Product Name (A - Z)', 'name_asc'),
            _buildSortOption('Product Name (Z - A)', 'name_desc'),
            _buildSortOption('Brand (A - Z)', 'brand_asc'),
            _buildSortOption('Recently Added First', 'date_desc'),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _buildSortOption(String label, String value) {
    final isSelected = _sortBy == value;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(
        label,
        style: TextStyle(
          fontSize: 14,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? AppColors.primary : AppColors.textPrimary,
        ),
      ),
      trailing: isSelected
          ? const Icon(Icons.check_circle_rounded, color: AppColors.primary, size: 20)
          : null,
      onTap: () {
        setState(() => _sortBy = value);
        Navigator.of(context).pop();
        refreshProducts();
      },
    );
  }

  Future<void> _openEditProduct(Product product) async {
    final updated = await ProductFormDialog.show(context, product: product);
    if (updated != null) {
      refreshProducts();
      widget.onDatabaseChanged?.call();
    }
  }

  Future<void> _openAddProduct() async {
    final created = await ProductFormDialog.show(context);
    if (created != null) {
      refreshProducts();
      widget.onDatabaseChanged?.call();
    }
  }

  /// Scan a barcode: opens the product if it's in the catalog, otherwise the
  /// registration form with the barcode already filled in.
  Future<void> _openScanner() async {
    await ScanScreen.open(
      context,
      onDatabaseChanged: () {
        refreshProducts();
        widget.onDatabaseChanged?.call();
      },
    );
    refreshProducts();
  }

  Future<void> _confirmDelete(Product product) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 24),
            SizedBox(width: 8),
            Text(
              'Delete Product?',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Text(
          'Are you sure you want to permanently delete "${product.name}"? This cannot be undone.',
          style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      if (product.id != null) {
        await CatalogService.instance.deleteProduct(product.id!);
        refreshProducts();
        widget.onDatabaseChanged?.call();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Removed "${product.name}"'),
              backgroundColor: AppColors.textPrimary,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text(
          'Product Catalog',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        actions: [
          IconButton(
            tooltip: 'Import external products',
            icon: const Icon(Icons.file_download_outlined, size: 22),
            onPressed: () => ProductImportDialog.show(
              context,
              onImportCompleted: () {
                refreshProducts();
                widget.onDatabaseChanged?.call();
              },
            ),
          ),
          IconButton(
            tooltip: 'Sort options',
            icon: const Icon(Icons.tune_rounded, size: 20),
            onPressed: _showSortSheet,
          ),
        ],
      ),
      floatingActionButton: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FloatingActionButton.extended(
            heroTag: 'catalog_scan',
            backgroundColor: Colors.white,
            foregroundColor: AppColors.primary,
            elevation: 3,
            icon: const Icon(Icons.qr_code_scanner_rounded),
            label: const Text('Scan', style: TextStyle(fontWeight: FontWeight.w700)),
            onPressed: _openScanner,
          ),
          const SizedBox(width: 10),
          FloatingActionButton.extended(
            heroTag: 'catalog_add',
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 3,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w700)),
            onPressed: _openAddProduct,
          ),
        ],
      ),
      body: Column(
        children: [
          // Sticky Search bar & Filter Strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: Colors.white,
            child: Column(
              children: [
                // Search Input Field
                TextField(
                  controller: _searchController,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Search barcode, product name, or brand...',
                    prefixIcon: const Icon(Icons.search_rounded, color: AppColors.textSecondary),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              _onSearchChanged('');
                            },
                          )
                        : null,
                  ),
                ),

                const SizedBox(height: 10),

                // Category Filter Pills (Horizontal)
                if (_categories.isNotEmpty)
                  SizedBox(
                    height: 38,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: _categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (ctx, i) {
                        final cat = _categories[i];
                        return CategoryPill(
                          label: cat,
                          isSelected: _selectedCategory.toLowerCase() == cat.toLowerCase(),
                          onTap: () => _onCategorySelected(cat),
                        );
                      },
                    ),
                  ),

                const SizedBox(height: 8),

                // Telemetry line: Items count & Active sort label
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Showing ${_products.length} registered item${_products.length == 1 ? '' : 's'}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                    GestureDetector(
                      onTap: _showSortSheet,
                      child: Row(
                        children: const [
                          Icon(Icons.swap_vert_rounded, size: 16, color: AppColors.primary),
                          SizedBox(width: 2),
                          Text(
                            'Sort',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primary,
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

          const Divider(height: 1, color: AppColors.borderDefault),

          // Product List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _products.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.inventory_2_outlined,
                        title: 'No Products Found',
                        description: _searchController.text.isNotEmpty
                            ? 'No products matched "${_searchController.text}". Try a different search term.'
                            : 'No products in this category yet. Register products by scanning barcodes.',
                        actionLabel: 'Add New Product',
                        onAction: _openAddProduct,
                      )
                    : RefreshIndicator(
                        color: AppColors.primary,
                        onRefresh: refreshProducts,
                        child: ListView.separated(
                          padding: const EdgeInsets.only(
                            left: 16,
                            right: 16,
                            top: 12,
                            bottom: 84, // Space for FAB
                          ),
                          itemCount: _products.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 12),
                          itemBuilder: (ctx, i) {
                            final product = _products[i];
                            return _buildProductCard(product);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildProductCard(Product product) {
    return GestureDetector(
      onTap: () {
        ProductDetailSheet.show(
          context,
          product: product,
          onEdited: () => _openEditProduct(product),
          onDeleted: refreshProducts,
        );
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderDefault, width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color.fromRGBO(19, 27, 46, 0.02),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Category Badge & Unit Size Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.tagCoralBg,
                    borderRadius: BorderRadius.circular(9999),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
                  ),
                  child: Text(
                    product.category,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: AppColors.tagCoralText,
                      letterSpacing: 0.3,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.borderDefault),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.scale_outlined, size: 12, color: AppColors.textSecondary),
                      const SizedBox(width: 4),
                      Text(
                        product.unitSize,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),

            const SizedBox(height: 10),

            // Row 2: Brand
            Text(
              product.brand.toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: AppColors.textMuted,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 3),

            // Row 3: Product Name
            Text(
              product.name,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
                letterSpacing: -0.2,
                height: 1.25,
              ),
            ),

            const SizedBox(height: 12),

            // Row 4: Barcode Strip
            BarcodeStrip(barcode: product.barcode),

            const SizedBox(height: 12),

            // Row 5: Action buttons (Edit & Delete)
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  onPressed: () => _openEditProduct(product),
                  icon: const Icon(Icons.edit_outlined, size: 15),
                  label: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.error,
                    side: const BorderSide(color: AppColors.errorBg),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  ),
                  onPressed: () => _confirmDelete(product),
                  icon: const Icon(Icons.delete_outline, size: 15),
                  label: const Text('Delete', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
