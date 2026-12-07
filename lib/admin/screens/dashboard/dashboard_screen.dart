import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../theme/app_colors.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../main_shell.dart' show AdminPages;
import '../../widgets/admin_ui.dart';
import '../products/product_form_dialog.dart';
import '../products/product_import_dialog.dart';
import '../scan/product_detail_sheet.dart';
import '../scan/product_registration_sheet.dart';
import '../scan/scan_screen.dart';

class DashboardScreen extends StatefulWidget {
  /// Navigate to a portal page (see AdminPages).
  final Function(int) onNavigateTab;
  final VoidCallback? onDatabaseChanged;
  final RequestsFeed feed;

  const DashboardScreen({
    super.key,
    required this.onNavigateTab,
    required this.feed,
    this.onDatabaseChanged,
  });

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  int _totalProducts = 0;
  int _totalCategories = 0;
  int _totalShops = 0;
  List<Product> _recentProducts = [];
  List<AdminScan> _recentScans = [];
  bool _isLoading = true;

  static final _dateFormat = DateFormat('d MMM yyyy');

  @override
  void initState() {
    super.initState();
    refreshData();
  }

  Future<void> refreshData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        CatalogService.instance.getTotalProductsCount(),
        CatalogService.instance.getTotalCategoriesCount(),
        CatalogService.instance.getShopsCount(),
        CatalogService.instance.getRecentlyAddedProducts(limit: 6),
        CatalogService.instance.getRecentScans(limit: 6),
      ]);
      if (mounted) {
        setState(() {
          _totalProducts = results[0] as int;
          _totalCategories = results[1] as int;
          _totalShops = results[2] as int;
          _recentProducts = results[3] as List<Product>;
          _recentScans = results[4] as List<AdminScan>;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _changed() {
    refreshData();
    widget.onDatabaseChanged?.call();
  }

  Future<void> _openByBarcode(String barcode) async {
    final product = await CatalogService.instance.getProductByBarcode(barcode);
    if (!mounted) return;
    if (product != null) {
      await ProductDetailSheet.show(
        context,
        product: product,
        onDeleted: _changed,
        onEdited: () async {
          if (await ProductFormDialog.show(context, product: product) != null) _changed();
        },
      );
    } else {
      await ProductRegistrationSheet.show(context, barcode: barcode, onProductSaved: _changed);
    }
  }

  Future<void> _openScanner() async {
    await ScanScreen.open(context, onDatabaseChanged: widget.onDatabaseChanged);
    refreshData();
  }

  Future<void> _addProduct() async {
    if (await ProductFormDialog.show(context) != null) _changed();
  }

  void _import() => ProductImportDialog.show(context, onImportCompleted: _changed);

  String _relative(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    if (d.inDays < 7) return '${d.inDays} d ago';
    return _dateFormat.format(t);
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    return AdminPage(
      title: 'Dashboard',
      subtitle: 'Master catalog overview · ${DateFormat('EEEE, d MMMM yyyy').format(DateTime.now())}',
      onRefresh: refreshData,
      actions: [
        AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: refreshData),
        if (AdminAuthService.instance.canEditCatalog) ...[
          AdminButton(label: 'Add Product', icon: Icons.add_rounded, onPressed: _addProduct),
          AdminButton(label: 'Scan Barcode', icon: Icons.qr_code_scanner_rounded, primary: true, onPressed: _openScanner),
        ],
      ],
      compactActions: [
        IconButton(tooltip: 'Scan', icon: const Icon(Icons.qr_code_scanner_rounded), onPressed: _openScanner),
        IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded), onPressed: refreshData),
        IconButton(
          tooltip: 'Sign out',
          icon: const Icon(Icons.logout_rounded, color: AppColors.error),
          onPressed: () => confirmAdminSignOut(context),
        ),
      ],
      body: _isLoading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListenableBuilder(
                  listenable: widget.feed,
                  builder: (context, _) => AdminGrid(
                    minTileWidth: compact ? 150 : 220,
                    spacing: compact ? 12 : 16,
                    children: [
                      KpiCard(
                        label: 'Catalog Products',
                        value: NumberFormat.decimalPattern().format(_totalProducts),
                        footnote: 'Shared with every shop',
                        icon: Icons.inventory_2_rounded,
                        color: AppColors.emeraldPrimary,
                        dense: compact,
                        onTap: () => widget.onNavigateTab(AdminPages.catalog),
                      ),
                      KpiCard(
                        label: 'Categories',
                        value: '$_totalCategories',
                        footnote: 'Distinct product groups',
                        icon: Icons.category_rounded,
                        color: AppColors.tagVioletText,
                        dense: compact,
                        onTap: () => widget.onNavigateTab(AdminPages.catalog),
                      ),
                      KpiCard(
                        label: 'Registered Shops',
                        value: '$_totalShops',
                        footnote: 'Merchant accounts',
                        icon: Icons.storefront_rounded,
                        color: AppColors.amberDark,
                        dense: compact,
                        onTap: () => widget.onNavigateTab(AdminPages.shops),
                      ),
                      KpiCard(
                        label: 'Pending Requests',
                        value: '${widget.feed.pendingCount}',
                        footnote: widget.feed.pendingCount == 0 ? 'All caught up' : 'Awaiting your review',
                        icon: Icons.inbox_rounded,
                        color: widget.feed.pendingCount == 0 ? AppColors.green : AppColors.error,
                        dense: compact,
                        onTap: () => widget.onNavigateTab(AdminPages.requests),
                      ),
                    ],
                  ),
                ),
                SizedBox(height: compact ? 16 : 20),
                AdminSplit(equalHeight: true, primary: _pendingRequestsCard(), secondary: _quickActionsCard()),
                const SizedBox(height: 16),
                AdminSplit(equalHeight: true, primary: _recentProductsCard(compact), secondary: _scanHistoryCard()),
              ],
            ),
    );
  }

  // ── Cards ─────────────────────────────────────────────────────────────────

  Widget _pendingRequestsCard() {
    return ListenableBuilder(
      listenable: widget.feed,
      builder: (context, _) {
        final pending = widget.feed.withStatus('pending');
        return AdminCard(
          title: 'Pending Product Requests',
          subtitle: 'Products shops scanned that are not yet in the catalog',
          trailing: TextButton(onPressed: () => widget.onNavigateTab(AdminPages.requests), child: const Text('View all')),
          padding: EdgeInsets.zero,
          child: widget.feed.isLoading
              ? const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
                )
              : widget.feed.error != null
                  ? const AdminEmptyNote(icon: Icons.cloud_off_rounded, text: 'Could not load requests.')
                  : pending.isEmpty
                      ? const AdminEmptyNote(icon: Icons.task_alt_rounded, text: 'No requests waiting. You are all caught up.')
                      : Column(children: [for (final r in pending.take(5)) _requestRow(r)]),
        );
      },
    );
  }

  Widget _requestRow(Map<String, dynamic> r) {
    final created = DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal();
    final shop = (r['shop_name'] as String?)?.trim() ?? '';
    return InkWell(
      onTap: () => widget.onNavigateTab(AdminPages.requests),
      hoverColor: AppColors.surfaceContainerLow,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.borderSubtle))),
        child: Row(
          children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(color: AppColors.tagAmberBg, borderRadius: BorderRadius.circular(9)),
              child: const Icon(Icons.hourglass_top_rounded, size: 18, color: AppColors.tagAmberText),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AdminCellText(
                r['name'] as String? ?? '',
                secondary: [r['brand'], if (shop.isNotEmpty) 'from $shop']
                    .whereType<String>()
                    .where((s) => s.isNotEmpty)
                    .join(' · '),
              ),
            ),
            if (created != null) ...[
              const SizedBox(width: 12),
              Text(_relative(created), style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
            const SizedBox(width: 8),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _quickActionsCard() {
    return AdminCard(
      title: 'Quick Actions',
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          if (AdminAuthService.instance.canEditCatalog) ...[
            _actionTile(Icons.qr_code_scanner_rounded, 'Scan a barcode', 'Look up or register a product',
                AppColors.emeraldPrimary, _openScanner),
            _actionTile(Icons.add_box_outlined, 'Add product manually', 'Enter the five catalog fields',
                AppColors.tagVioletText, _addProduct),
            _actionTile(Icons.upload_file_rounded, 'Import products', 'Bulk add from CSV or JSON',
                AppColors.amberDark, _import),
          ],
          _actionTile(Icons.rule_rounded, 'Check data quality', 'Duplicates, barcode issues, names',
              AppColors.tagVioletText, () => widget.onNavigateTab(AdminPages.quality)),
          _actionTile(Icons.insights_outlined, 'View reports', 'Coverage, review times, growth',
              AppColors.emeraldPrimary, () => widget.onNavigateTab(AdminPages.reports)),
          _actionTile(Icons.cloud_download_outlined, 'Export a backup', 'Download catalog or shops directory',
              AppColors.green, () => widget.onNavigateTab(AdminPages.backup)),
        ],
      ),
    );
  }

  Widget _actionTile(IconData icon, String title, String subtitle, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      hoverColor: AppColors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        child: Row(
          children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(9)),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(child: AdminCellText(title, secondary: subtitle)),
            const Icon(Icons.arrow_forward_rounded, color: AppColors.textMuted, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _recentProductsCard(bool compact) {
    final Widget child;
    if (_recentProducts.isEmpty) {
      child = const AdminEmptyNote(
        icon: Icons.inventory_2_outlined,
        text: 'No products yet. Scan a barcode or add one manually.',
      );
    } else if (compact) {
      child = Column(
        children: [
          for (final p in _recentProducts)
            ListTile(
              onTap: () => _openByBarcode(p.barcode),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
              subtitle: Text('${p.brand} · ${p.category}', maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
              trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 18),
            ),
        ],
      );
    } else {
      child = AdminTable(
        bordered: false,
        columns: const [
          AdminColumn('Product', flex: 4),
          AdminColumn('Category', flex: 3),
          AdminColumn('Barcode', flex: 3),
          AdminColumn('Added', flex: 2, alignEnd: true),
        ],
        rowCount: _recentProducts.length,
        onRowTap: (i) => _openByBarcode(_recentProducts[i].barcode),
        cells: (i) {
          final p = _recentProducts[i];
          return [
            AdminCellText(p.name, secondary: p.brand),
            AdminBadge.category(p.category),
            AdminCellText(p.barcode, mono: true),
            Text(_relative(p.createdAt), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ];
        },
      );
    }
    return AdminCard(
      title: 'Recently Added Products',
      subtitle: 'Latest additions to the master catalog',
      trailing: TextButton(onPressed: () => widget.onNavigateTab(AdminPages.catalog), child: const Text('Open catalog')),
      padding: EdgeInsets.zero,
      child: child,
    );
  }

  Widget _scanHistoryCard() {
    return AdminCard(
      title: 'Scan History',
      subtitle: 'Recent scans by any administrator',
      padding: EdgeInsets.zero,
      child: _recentScans.isEmpty
          ? const AdminEmptyNote(icon: Icons.qr_code_2_rounded, text: 'No scans yet.')
          : Column(children: [for (final s in _recentScans) _scanRow(s)]),
    );
  }

  Widget _scanRow(AdminScan s) {
    return InkWell(
      onTap: () => _openByBarcode(s.barcode),
      hoverColor: AppColors.surfaceContainerLow,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.borderSubtle))),
        child: Row(
          children: [
            Container(
              width: 32, height: 32,
              decoration: BoxDecoration(
                color: s.matched ? AppColors.tagGreenBg : AppColors.tagAmberBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                s.matched ? Icons.check_rounded : Icons.help_outline_rounded,
                color: s.matched ? AppColors.tagGreenText : AppColors.tagAmberText,
                size: 16,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AdminCellText(
                s.productName ?? 'Unknown barcode',
                secondary: '${s.barcode} · ${s.adminEmail.split('@').first}',
              ),
            ),
            const SizedBox(width: 8),
            Text(_relative(s.scannedAt), style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ),
      ),
    );
  }
}
