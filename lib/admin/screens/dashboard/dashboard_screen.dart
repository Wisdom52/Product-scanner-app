import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../models/scan_record.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../scan/product_detail_sheet.dart';
import '../requests/product_requests_screen.dart';
import '../scan/product_registration_sheet.dart';
import '../scan/scan_screen.dart';

class DashboardScreen extends StatefulWidget {
  /// Tabs: 0 Home · 1 Catalog · 2 Shops · 3 Backup
  final Function(int) onNavigateTab;
  final VoidCallback? onDatabaseChanged;
  const DashboardScreen({super.key, required this.onNavigateTab, this.onDatabaseChanged});

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen> {
  int _totalProducts = 0;
  int _totalCategories = 0;
  List<Product>    _recentProducts = [];
  List<ScanRecord> _recentScans    = [];
  bool _isLoading = true;
  late final Stream<List<Map<String, dynamic>>> _requests = CatalogService.instance.watchRequests();

  @override
  void initState() {
    super.initState();
    refreshData();
  }

  Future<void> refreshData() async {
    setState(() => _isLoading = true);
    try {
      final p  = await CatalogService.instance.getTotalProductsCount();
      final c  = await CatalogService.instance.getTotalCategoriesCount();
      final rp = await CatalogService.instance.getRecentlyAddedProducts(limit: 6);
      final rs = await DatabaseHelper.instance.getRecentlyScannedRecords(limit: 8);
      if (mounted) setState(() {
        _totalProducts = p; _totalCategories = c;
        _recentProducts = rp; _recentScans = rs;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _openByBarcode(String barcode) async {
    final product = await CatalogService.instance.getProductByBarcode(barcode);
    if (!mounted) return;
    if (product != null) {
      await ProductDetailSheet.show(context, product: product, onDeleted: refreshData, onEdited: refreshData);
    } else {
      await ProductRegistrationSheet.show(context, barcode: barcode, onProductSaved: refreshData);
    }
  }

  Future<void> _openScanner() async {
    await ScanScreen.open(context, onDatabaseChanged: widget.onDatabaseChanged);
    refreshData();
  }

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Return to the portal login screen?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (ok == true) AdminAuthService.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary))
          : RefreshIndicator(
              color: AppColors.adminPrimary,
              onRefresh: refreshData,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ── Sticky header ──────────────────────────────────────
                  SliverAppBar(
                    pinned: true,
                    backgroundColor: Colors.white,
                    elevation: 0,
                    scrolledUnderElevation: 1,
                    shadowColor: AppColors.borderDefault,
                    toolbarHeight: 64,
                    automaticallyImplyLeading: false,
                    title: Row(
                      children: [
                        Container(
                          width: 36, height: 36,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.emeraldPrimary, AppColors.mintAccent],
                              begin: Alignment.topLeft, end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'StockPulse',
                              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                                  color: AppColors.textPrimary, letterSpacing: -0.3),
                            ),
                            Row(
                              children: [
                                Container(
                                  width: 6, height: 6,
                                  decoration: const BoxDecoration(
                                    color: AppColors.green, shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text(
                                  'Admin · Online',
                                  style: TextStyle(fontSize: 10, color: AppColors.textMuted,
                                      fontWeight: FontWeight.w600),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ],
                    ),
                    actions: [
                      StreamBuilder<List<Map<String, dynamic>>>(
                        stream: _requests,
                        builder: (context, snap) {
                          final pending = (snap.data ?? const [])
                              .where((r) => r['status'] == 'pending')
                              .length;
                          return Container(
                            margin: const EdgeInsets.only(right: 4),
                            decoration: BoxDecoration(
                              color: AppColors.shopBgLight,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: IconButton(
                              tooltip: 'Product Requests',
                              onPressed: () async {
                                await ProductRequestsScreen.show(context);
                                refreshData();
                              },
                              icon: Badge(
                                isLabelVisible: pending > 0,
                                label: Text('$pending'),
                                backgroundColor: AppColors.error,
                                child: const Icon(Icons.inbox_rounded, size: 20, color: AppColors.emeraldPrimary),
                              ),
                            ),
                          );
                        },
                      ),
                      Container(
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: AppColors.shopBgLight,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.refresh_rounded, size: 20, color: AppColors.emeraldPrimary),
                          onPressed: refreshData, tooltip: 'Refresh',
                        ),
                      ),
                      Container(
                        margin: const EdgeInsets.only(right: 12),
                        decoration: BoxDecoration(
                          color: AppColors.errorBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.logout_rounded, size: 20, color: AppColors.error),
                          onPressed: _confirmSignOut, tooltip: 'Sign Out',
                        ),
                      ),
                    ],
                  ),

                  // ── Content ────────────────────────────────────────────
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([

                        // Welcome banner
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [Color(0xFF004D47), Color(0xFF0F766E)],
                              begin: Alignment.topLeft, end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Master Catalog',
                                      style: TextStyle(
                                        fontSize: 20, fontWeight: FontWeight.w800,
                                        color: Colors.white, letterSpacing: -0.4,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '$_totalProducts products across $_totalCategories categories',
                                      style: const TextStyle(fontSize: 12, color: Colors.white60),
                                    ),
                                    const SizedBox(height: 14),
                                    GestureDetector(
                                      onTap: _openScanner,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: AppColors.emeraldPrimary,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 16),
                                            SizedBox(width: 6),
                                            Text('Quick Scan',
                                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.white)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Icon(Icons.storage_rounded, size: 60, color: Colors.white12),
                            ],
                          ),
                        ),

                        const SizedBox(height: 20),

                        // Stats row
                        Row(
                          children: [
                            Expanded(child: _statCard(
                              label: 'Products', value: '$_totalProducts',
                              icon: Icons.inventory_2_rounded,
                              color: AppColors.emeraldPrimary, bg: AppColors.shopBgLight,
                              onTap: () => widget.onNavigateTab(1),
                            )),
                            const SizedBox(width: 12),
                            Expanded(child: _statCard(
                              label: 'Categories', value: '$_totalCategories',
                              icon: Icons.category_rounded,
                              color: AppColors.shopPrimary, bg: AppColors.shopBgLight,
                            )),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Quick action grid
                        GridView.count(
                          crossAxisCount: 4,
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisSpacing: 10,
                          mainAxisSpacing: 10,
                          childAspectRatio: 0.9,
                          children: [
                            _quickAction(Icons.qr_code_scanner_rounded, 'Scan', AppColors.emeraldPrimary, _openScanner),
                            _quickAction(Icons.inventory_2_rounded, 'Catalog', AppColors.shopPrimary, () => widget.onNavigateTab(1)),
                            _quickAction(Icons.storefront_rounded, 'Shops', AppColors.amber, () => widget.onNavigateTab(2)),
                            _quickAction(Icons.backup_rounded, 'Backup', AppColors.green, () => widget.onNavigateTab(3)),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // Recently added
                        _sectionHeader('Recently Added', 'View All', () => widget.onNavigateTab(1)),
                        const SizedBox(height: 10),
                        if (_recentProducts.isEmpty)
                          _emptyCard('No products yet. Tap "Scan" to add your first product.')
                        else
                          SizedBox(
                            height: 148,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _recentProducts.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 10),
                              itemBuilder: (ctx, i) => _productCard(_recentProducts[i]),
                            ),
                          ),

                        const SizedBox(height: 28),

                        // Scan history
                        _sectionHeader('Scan History', '', null),
                        const SizedBox(height: 10),
                        if (_recentScans.isEmpty)
                          _emptyCard('No scans yet. Aim the camera at a barcode to start.')
                        else
                          ...List.generate(_recentScans.length, (i) => _scanRow(_recentScans[i])),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Widget _statCard({
    required String label, required String value, required IconData icon,
    required Color color, required Color bg, VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(value,
                      style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: color, letterSpacing: -0.5)),
                  Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quickAction(IconData icon, String label, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: color, size: 26),
            const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader(String title, String action, VoidCallback? onAction) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
        if (action.isNotEmpty && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Text(action,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.emeraldPrimary)),
          ),
      ],
    );
  }

  Widget _productCard(Product p) {
    return GestureDetector(
      onTap: () => _openByBarcode(p.barcode),
      child: Container(
        width: 200,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: AppColors.shopBgLight,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(p.category,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.emeraldPrimary)),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.brand.toUpperCase(),
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                        color: AppColors.textMuted, letterSpacing: 0.5)),
                const SizedBox(height: 2),
                Text(p.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary, height: 1.2)),
              ],
            ),
            Row(
              children: [
                const Icon(Icons.qr_code, size: 13, color: AppColors.textMuted),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(p.barcode, maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 10,
                          color: AppColors.textSecondary)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _scanRow(ScanRecord s) {
    return GestureDetector(
      onTap: () => _openByBarcode(s.barcode),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: Row(
          children: [
            Container(
              width: 36, height: 36,
              decoration: BoxDecoration(
                color: s.isMatched ? AppColors.tagGreenBg : AppColors.tagAmberBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                s.isMatched ? Icons.check_rounded : Icons.help_outline_rounded,
                color: s.isMatched ? AppColors.tagGreenText : AppColors.tagAmberText,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s.productName ?? 'Unknown Barcode',
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w700,
                      color: s.isMatched ? AppColors.textPrimary : AppColors.tagAmberText,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${s.barcode}  ·  ${DateFormat('MMM d, HH:mm').format(s.scannedAt)}',
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Text(text, textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
    );
  }
}
