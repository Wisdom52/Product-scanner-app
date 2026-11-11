import 'package:flutter/material.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../account/shop_dialogs.dart';
import '../inventory/shop_add_stock_sheet.dart';
import '../receipt_dialog.dart';

class ShopDashboardScreen extends StatefulWidget {
  final Shop shop;
  final Function(int) onNavigateTab;
  final VoidCallback? onInventoryChanged;
  final VoidCallback? onEditShop;

  const ShopDashboardScreen({
    super.key,
    required this.shop,
    required this.onNavigateTab,
    this.onInventoryChanged,
    this.onEditShop,
  });

  @override
  State<ShopDashboardScreen> createState() => ShopDashboardScreenState();
}

class ShopDashboardScreenState extends State<ShopDashboardScreen> {
  Map<String, dynamic> _metrics    = {};
  List<ShopItem>       _lowStock   = [];
  List<Sale>           _recentSales= [];
  bool _isLoading = true;

  @override
  void initState() { super.initState(); refreshDashboard(); }

  Future<void> refreshDashboard() async {
    setState(() => _isLoading = true);
    try {
      final m = await DatabaseHelper.instance.getShopMetrics(widget.shop.id!);
      final l = await DatabaseHelper.instance.getLowStockItems(widget.shop.id!, limit: 5);
      final s = await DatabaseHelper.instance.getShopSales(widget.shop.id!, limit: 5);
      if (mounted) setState(() {
        _metrics = m; _lowStock = l; _recentSales = s; _isLoading = false;
      });
    } catch (_) { if (mounted) setState(() => _isLoading = false); }
  }

  Future<void> _quickRestock(ShopItem item, int delta) async {
    await DatabaseHelper.instance.adjustShopStock(widget.shop.id!, item.barcode, delta);
    widget.onInventoryChanged?.call();
    refreshDashboard();
  }

  Future<void> _viewReceipt(Sale sale) async {
    final items = await DatabaseHelper.instance.getSaleItems(sale.id!);
    if (!mounted) return;
    await ReceiptDialog.show(context, shop: widget.shop, sale: sale, items: items);
  }

  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out of shop?'),
        content: Text('Exit "${widget.shop.name}" and return to the portal?'),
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
    if (ok == true) AppModeService.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.shop.currency;
    final revenue = (_metrics['today_revenue'] as num?)?.toDouble() ?? 0.0;
    final profit  = (_metrics['today_profit']  as num?)?.toDouble() ?? 0.0;
    final orders  = (_metrics['today_orders']  as num?)?.toInt()    ?? 0;
    final units   = (_metrics['total_units']   as num?)?.toInt()    ?? 0;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.shopPrimary))
          : RefreshIndicator(
              color: AppColors.shopPrimary,
              onRefresh: refreshDashboard,
              child: CustomScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                slivers: [
                  // ── App bar ──────────────────────────────────────────────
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
                              colors: [AppColors.shopPrimary, Color(0xFF7B7EF8)],
                              begin: Alignment.topLeft, end: Alignment.bottomRight,
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 18),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(widget.shop.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900,
                                      color: AppColors.textPrimary, letterSpacing: -0.3)),
                              Row(
                                children: [
                                  Container(
                                    width: 6, height: 6,
                                    decoration: const BoxDecoration(
                                      color: AppColors.green, shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Text('Shop Owner · Active',
                                      style: TextStyle(fontSize: 10, color: AppColors.textMuted,
                                          fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    actions: [
                      if (AppModeService.instance.allShops.length > 1)
                        Container(
                          margin: const EdgeInsets.only(right: 4),
                          decoration: BoxDecoration(
                            color: AppColors.shopBgLight,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: IconButton(
                            icon: const Icon(Icons.swap_horiz_rounded, size: 20, color: AppColors.shopPrimary),
                            onPressed: () => SwitchShopSheet.show(context),
                            tooltip: 'Switch Shop',
                          ),
                        ),
                      Container(
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: IconButton(
                          icon: const Icon(Icons.settings_outlined, size: 20, color: AppColors.textSecondary),
                          onPressed: widget.onEditShop,
                          tooltip: 'Shop Settings',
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
                          onPressed: _confirmSignOut,
                          tooltip: 'Sign Out',
                        ),
                      ),
                    ],
                  ),

                  // ── Body ─────────────────────────────────────────────────
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([

                        // Shop hero banner
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [AppColors.shopPrimary, Color(0xFF6568F5)],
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
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.2),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'TODAY\'S PERFORMANCE',
                                        style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800,
                                            color: Colors.white70, letterSpacing: 0.5),
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    Text('$cur ${revenue.toStringAsFixed(0)}',
                                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w900,
                                            color: Colors.white, letterSpacing: -0.8)),
                                    Text('Revenue · $orders orders today',
                                        style: const TextStyle(fontSize: 12, color: Colors.white70)),
                                    const SizedBox(height: 14),
                                    GestureDetector(
                                      onTap: () => widget.onNavigateTab(1),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: Colors.white,
                                          borderRadius: BorderRadius.circular(10),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.point_of_sale_rounded,
                                                color: AppColors.shopPrimary, size: 16),
                                            SizedBox(width: 6),
                                            Text('Open Cashier',
                                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                                                    color: AppColors.shopPrimary)),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 10),
                              const Icon(Icons.trending_up_rounded, size: 54, color: Colors.white12),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // KPI row
                        Row(
                          children: [
                            Expanded(child: _kpiCard('Profit', '$cur ${profit.toStringAsFixed(0)}',
                                Icons.savings_rounded, AppColors.green, AppColors.greenBg)),
                            const SizedBox(width: 10),
                            Expanded(child: _kpiCard('Stock Units', '$units',
                                Icons.inventory_2_rounded, AppColors.amber, AppColors.tagAmberBg)),
                          ],
                        ),

                        const SizedBox(height: 20),

                        // Quick actions
                        Row(
                          children: [
                            Expanded(child: _actionBtn(
                              Icons.qr_code_scanner_rounded, 'Lookup Product',
                              onTap: () {
                                ShopAddStockSheet.show(context,
                                    shop: widget.shop, barcode: '',
                                    onInventoryChanged: () {
                                      widget.onInventoryChanged?.call();
                                      refreshDashboard();
                                    });
                              },
                            )),
                            const SizedBox(width: 10),
                            Expanded(child: _actionBtn(
                              Icons.inventory_2_outlined, 'My Stock',
                              onTap: () => widget.onNavigateTab(2),
                            )),
                            const SizedBox(width: 10),
                            Expanded(child: _actionBtn(
                              Icons.receipt_long_outlined, 'Sales Log',
                              onTap: () => widget.onNavigateTab(3),
                            )),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // Low stock alerts
                        if (_lowStock.isNotEmpty) ...[
                          _sectionHeader(
                            icon: Icons.warning_amber_rounded,
                            iconColor: AppColors.amber,
                            title: 'Low Stock (${_lowStock.length})',
                            action: 'Restock All', onAction: () => widget.onNavigateTab(2),
                          ),
                          const SizedBox(height: 10),
                          ..._lowStock.map((item) => _lowStockRow(item, cur)),
                          const SizedBox(height: 20),
                        ],

                        // Recent sales
                        _sectionHeader(
                          icon: Icons.receipt_outlined,
                          iconColor: AppColors.shopPrimary,
                          title: 'Recent Sales',
                          action: 'Full History', onAction: () => widget.onNavigateTab(3),
                        ),
                        const SizedBox(height: 10),
                        if (_recentSales.isEmpty)
                          _emptyCard('No sales yet. Open the Cashier tab to make a sale!')
                        else
                          ..._recentSales.map((s) => _saleRow(s, cur)),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  Widget _kpiCard(String label, String value, IconData icon, Color color, Color bg) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Row(
        children: [
          Container(width: 38, height: 38,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 18)),
          const SizedBox(width: 10),
          Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900,
                  color: color, letterSpacing: -0.3)),
              Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textMuted,
                  fontWeight: FontWeight.w500)),
            ],
          )),
        ],
      ),
    );
  }

  Widget _actionBtn(IconData icon, String label, {required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.shopBgLight,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.shopPrimary.withValues(alpha: 0.2)),
        ),
        child: Column(
          children: [
            Icon(icon, color: AppColors.shopPrimary, size: 22),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.shopPrimary)),
          ],
        ),
      ),
    );
  }

  Widget _sectionHeader({
    required IconData icon, required Color iconColor,
    required String title, required String action, required VoidCallback? onAction,
  }) {
    return Row(
      children: [
        Icon(icon, size: 18, color: iconColor),
        const SizedBox(width: 6),
        Expanded(child: Text(title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary))),
        if (action.isNotEmpty && onAction != null)
          GestureDetector(
            onTap: onAction,
            child: Text(action,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.shopPrimary)),
          ),
      ],
    );
  }

  Widget _lowStockRow(ShopItem item, String cur) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.tagAmberBg.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.amber.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(item.productName,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary)),
                Text('${item.unitSize} · Only ${item.stockQuantity} left (alert: ${item.lowStockThreshold})',
                    style: const TextStyle(fontSize: 11, color: AppColors.tagAmberText, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _quickRestock(item, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.amber,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Text('+10',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _saleRow(Sale s, String cur) {
    return GestureDetector(
      onTap: () => _viewReceipt(s),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: Row(
          children: [
            Container(
              width: 40, height: 40,
              decoration: BoxDecoration(
                color: AppColors.shopBgLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.receipt_rounded, color: AppColors.shopPrimary, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(s.receiptNumber,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary)),
                  Text('${s.itemsCount} items · ${s.paymentMethod}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text('$cur ${s.totalAmount.toStringAsFixed(0)}',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: AppColors.textPrimary)),
                if (s.profit > 0)
                  Text('+${s.profit.toStringAsFixed(0)} profit',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.green)),
              ],
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textMuted, size: 18),
          ],
        ),
      ),
    );
  }

  Widget _emptyCard(String text) {
    return Container(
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
