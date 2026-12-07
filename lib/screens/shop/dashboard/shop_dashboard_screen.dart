import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../models/shop_item.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../account/market_insights_sheet.dart';
import '../account/security_screens.dart';
import '../account/shop_dialogs.dart';
import '../receipt_dialog.dart';
import '../requests/shop_requests_sheet.dart';
import '../../../services/insights_service.dart';
import '../../../services/shop_auth_service.dart';
import '../../../services/shop_directory_service.dart';
import '../../../services/remote_catalog_service.dart';

class ShopDashboardScreen extends StatefulWidget {
  final Shop shop;
  final Function(int tab, {int? subTab}) onNavigateTab;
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
  Map<String, dynamic> _metrics = {};
  List<ShopItem> _lowStock = [];
  List<Sale> _recentSales = [];
  List<double> _last7Days = List.filled(7, 0.0);
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    refreshDashboard();
  }

  Future<void> refreshDashboard() async {
    setState(() => _isLoading = true);
    try {
      final m = await DatabaseHelper.instance.getShopMetrics(widget.shop.id!);
      final l = await DatabaseHelper.instance.getLowStockItems(widget.shop.id!, limit: 5);
      final s = await DatabaseHelper.instance.getShopSales(widget.shop.id!, limit: 5);
      final d = await DatabaseHelper.instance.getDailyRevenue(widget.shop.id!, days: 7);
      if (mounted) {
        setState(() {
          _metrics = m;
          _last7Days = d;
          _lowStock = l;
          _recentSales = s;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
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
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (ok == true) await ShopAuthService.instance.signOut();
  }

  /// Shown when the StockPulse admin suspended or deactivated this shop.
  Widget _accountNotice() {
    final status = ShopDirectoryService.instance.statusFor(widget.shop);
    if (status == null || !status.isBlocked) return const SizedBox.shrink();
    final deactivated = status.status == 'deactivated';
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.tagRedBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.tagRedText.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.block_rounded, color: AppColors.tagRedText, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deactivated ? 'Account deactivated' : 'Online services suspended',
                  style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.tagRedText),
                ),
                const SizedBox(height: 3),
                Text(
                  '${status.reason.isNotEmpty ? '${status.reason}. ' : ''}'
                  'You can keep selling and managing stock on this phone, but catalog lookups and product '
                  'requests are paused. Contact StockPulse support.',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.tagRedText, height: 1.4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showMerchantMenu() {
    final modeService = AppModeService.instance;
    final isBranch = widget.shop.isBranch;
    final mainShop = modeService.currentMainShop;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      // Let the sheet grow to fit its items (up to 90% of the screen) and
      // scroll on short screens, instead of overflowing.
      isScrollControlled: true,
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.slateBorder,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.shopBgLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.storefront_rounded, color: AppColors.emeraldPrimary),
                ),
                title: Text(
                  widget.shop.name,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  isBranch
                      ? 'Branch of ${mainShop?.name ?? "Main"} • ${widget.shop.location.isNotEmpty ? widget.shop.location : widget.shop.currency}'
                      : 'Main Store • ${widget.shop.location.isNotEmpty ? widget.shop.location : widget.shop.currency}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Divider(height: 20),
              ListTile(
                leading: const Icon(Icons.swap_horiz_rounded, color: AppColors.emeraldPrimary),
                title: const Text('Switch Branch / Store', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  SwitchShopSheet.show(context);
                },
              ),
              if (mainShop != null)
                ListTile(
                  leading: const Icon(Icons.add_business_outlined, color: AppColors.emeraldPrimary),
                  title: const Text('Set Up New Branch', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(ctx);
                    CreateBranchDialog.show(context, mainShop);
                  },
                ),
              ValueListenableBuilder<int>(
                valueListenable: RemoteCatalogService.instance.unseenAnswers,
                builder: (_, unseen, __) => ListTile(
                  leading: const Icon(Icons.inbox_outlined, color: AppColors.emeraldPrimary),
                  title: const Text('My Product Requests', style: TextStyle(fontWeight: FontWeight.w600)),
                  trailing: unseen > 0 ? Badge(label: Text('$unseen'), backgroundColor: AppColors.error) : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    ShopRequestsSheet.show(context, mainShop ?? widget.shop);
                  },
                ),
              ),
              ListenableBuilder(
                listenable: InsightsService.instance,
                builder: (_, __) => ListTile(
                  leading: const Icon(Icons.insights_rounded, color: AppColors.emeraldPrimary),
                  title: const Text('Market Insights', style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                    InsightsService.instance.consent ? 'Sharing anonymous totals' : 'Off',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    MarketInsightsSheet.show(context);
                  },
                ),
              ),
              ListTile(
                leading: const Icon(Icons.settings_outlined, color: AppColors.textPrimary),
                title: const Text('Shop Settings & Profile', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  widget.onEditShop?.call();
                },
              ),
              ListTile(
                leading: const Icon(Icons.lock_reset_rounded, color: AppColors.textPrimary),
                title: const Text('Change Password', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  ChangePasswordDialog.show(context);
                },
              ),
              ListTile(
                leading: const Icon(Icons.devices_rounded, color: AppColors.textPrimary),
                title: const Text('Signed-in Devices', style: TextStyle(fontWeight: FontWeight.w600)),
                onTap: () {
                  Navigator.pop(ctx);
                  SignedInDevicesSheet.show(context);
                },
              ),
              if (ShopAuthService.instance.keptSignedIn)
                ListTile(
                  leading: const Icon(Icons.pin_outlined, color: AppColors.textPrimary),
                  title: const Text('Change App PIN', style: TextStyle(fontWeight: FontWeight.w600)),
                  onTap: () {
                    Navigator.pop(ctx);
                    SetPinScreen.showChange(context);
                  },
                ),
              ListTile(
                leading: const Icon(Icons.logout_rounded, color: AppColors.error),
                title: const Text('Sign Out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmSignOut();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cur = widget.shop.currency;
    final revenue = (_metrics['today_revenue'] as num?)?.toDouble() ?? 0.0;
    final yesterdayRevenue = (_metrics['yesterday_revenue'] as num?)?.toDouble() ?? 0.0;
    final profit = (_metrics['today_profit'] as num?)?.toDouble() ?? 0.0;
    final orders = (_metrics['today_orders'] as num?)?.toInt() ?? 0;
    final avgBasket = orders > 0 ? (revenue / orders) : 0.0;
    final margin = revenue > 0 ? ((profit / revenue) * 100) : 0.0;
    final todayFormatted = DateFormat('EEE, MMM d').format(DateTime.now());
    final ownerGreeting = widget.shop.ownerName.isNotEmpty ? widget.shop.ownerName : widget.shop.name;
    final isBranch = widget.shop.isBranch;
    final displayLocation = isBranch
        ? 'Branch • ${widget.shop.location.isNotEmpty ? widget.shop.location : "Outlet"}'
        : (widget.shop.location.isNotEmpty ? widget.shop.location : 'Main Store');

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.06),
        toolbarHeight: 64,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.emeraldPrimary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: _showMerchantMenu,
                behavior: HitTestBehavior.opaque,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'StockPulse',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: Text(
                            '${widget.shop.name} • $displayLocation',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(Icons.expand_more_rounded, size: 14, color: AppColors.textSecondary),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        actions: [
          // Profile / Settings Button
          GestureDetector(
            onTap: _showMerchantMenu,
            child: ValueListenableBuilder<int>(
              valueListenable: RemoteCatalogService.instance.unseenAnswers,
              builder: (_, unseen, child) => Badge(
                isLabelVisible: unseen > 0,
                smallSize: 10,
                backgroundColor: AppColors.error,
                offset: const Offset(-12, 2),
                child: child,
              ),
              child: Container(
                margin: const EdgeInsets.only(right: 14),
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.emeraldPrimary.withValues(alpha: 0.3), width: 1.5),
                  color: AppColors.shopBgLight,
                ),
                child: Center(
                  child: Text(
                    ownerGreeting.isNotEmpty ? ownerGreeting[0].toUpperCase() : 'S',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: AppColors.emeraldPrimary,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary))
          : RefreshIndicator(
              color: AppColors.emeraldPrimary,
              onRefresh: refreshDashboard,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ListenableBuilder(
                      listenable: ShopDirectoryService.instance,
                      builder: (_, __) => _accountNotice(),
                    ),
                    // ── 1. Greeting ──────────────────────────────────────
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Hello, $ownerGreeting',
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.3,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Text('👋', style: TextStyle(fontSize: 18)),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${widget.shop.name} • $todayFormatted',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── 2. Hero Big POS Button ("New Sale") ───────────────
                    GestureDetector(
                      onTap: () => widget.onNavigateTab(1),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.emeraldPrimary,
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.emeraldPrimary.withValues(alpha: 0.28),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.qr_code_scanner_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'New Sale (Scan POS)',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                      letterSpacing: -0.2,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    'Tap to open scanner or keypad',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.onPrimaryContainer,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.2),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.arrow_forward_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Sub-actions (Restock & Data) ──────────────────────
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => widget.onNavigateTab(2),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCE9FF),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.add_box_rounded, color: AppColors.emeraldPrimary, size: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Restock Items',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: GestureDetector(
                            onTap: () => widget.onNavigateTab(3),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.04),
                                    blurRadius: 8,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFDCE9FF),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(Icons.insights_rounded, color: Color(0xFF565E74), size: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Analytics',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ── 3. Performance Overview Bento Grid ("Today's Pulse") ─
                    const Text(
                      "Today's Pulse",
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Gross Revenue Hero Card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 10,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Gross Revenue',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              _changeBadge(revenue, yesterdayRevenue),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              Text(
                                '$cur ${revenue.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: AppColors.textPrimary,
                                  letterSpacing: -0.6,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '$orders sales today',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSecondary,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Sparkline Graphic
                          // Last 7 days' revenue (today highlighted).
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              for (var i = 0; i < _last7Days.length; i++) ...[
                                if (i > 0) const SizedBox(width: 6),
                                _sparkBar(_sparkFraction(i), i == _last7Days.length - 1),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Dual Sub-metrics Grid (Net Profit + Orders)
                    Row(
                      children: [
                        // Net Profit Card
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Est. Net Profit',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Icon(Icons.savings_outlined, size: 18, color: Color(0xFF007952)),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '$cur ${profit.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF4FF),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${margin.toStringAsFixed(1)}% margin',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF007952),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        // Orders Count Card
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Orders Count',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    Icon(Icons.shopping_bag_outlined, size: 18, color: AppColors.emeraldPrimary),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  '$orders sales',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  'Avg: $cur ${avgBasket.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // ── 4. Priority Stock Watch ───────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Text(
                              'Priority Stock Watch',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.3,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: const BoxDecoration(
                                color: AppColors.error,
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                '${_lowStock.length}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        GestureDetector(
                          onTap: () => widget.onNavigateTab(2),
                          child: Text(
                            'View All (${_lowStock.length})',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emeraldPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: AppColors.error,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Low Stock Alert',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.error,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                '${_lowStock.length} critical items',
                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          if (_lowStock.isEmpty)
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              child: Text(
                                'All stocked items are above alert levels! 👍',
                                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              ),
                            )
                          else
                            ..._lowStock.map((item) => _buildLowStockRow(item, cur)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),

                    // ── 5. Live Today Recent Checkouts ────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Text(
                              'Recent Checkouts',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                                letterSpacing: -0.3,
                              ),
                            ),
                            SizedBox(width: 8),
                            Icon(Icons.point_of_sale_rounded, size: 16, color: AppColors.emeraldPrimary),
                          ],
                        ),
                        GestureDetector(
                          onTap: () => widget.onNavigateTab(3),
                          child: const Text(
                            'View All',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppColors.emeraldPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    Container(
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.04),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _recentSales.isEmpty
                          ? Padding(
                              padding: const EdgeInsets.all(20),
                              child: Center(
                                child: Text(
                                  'No checkouts yet today. Open Cashier to start selling!',
                                  style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                                  textAlign: TextAlign.center,
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: _recentSales.length,
                              separatorBuilder: (_, __) =>
                                  const Divider(height: 1, thickness: 1, color: Color(0xFFF1F5F9)),
                              itemBuilder: (ctx, i) {
                                final s = _recentSales[i];
                                return _buildSaleItem(s, cur);
                              },
                            ),
                    ),
                    const SizedBox(height: 20),

                    // ── 6. EOD Cash Drawer Tally Banner ───────────────────
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCE9FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.account_balance_wallet_rounded,
                              color: AppColors.emeraldPrimary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'EOD Cash Drawer Tally',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                SizedBox(height: 2),
                                Text(
                                  'Physical cash ready to balance',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          GestureDetector(
                            onTap: () => widget.onNavigateTab(3),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.05),
                                    blurRadius: 4,
                                    offset: const Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: const Text(
                                'Reconcile',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.emeraldPrimary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  /// Bar height for day [i] relative to the best of the last 7 days (a thin
  /// bar for days without sales).
  double _sparkFraction(int i) {
    final best = _last7Days.fold<double>(0.0, (m, v) => v > m ? v : m);
    if (best <= 0) return 0.06;
    return (_last7Days[i] / best).clamp(0.06, 1.0);
  }

  /// Today's revenue compared with yesterday's; hidden when there were no
  /// sales yesterday to compare with.
  Widget _changeBadge(double today, double yesterday) {
    if (yesterday <= 0) return const SizedBox.shrink();
    final pct = (today - yesterday) / yesterday * 100;
    final up = pct >= 0;
    final color = up ? const Color(0xFF007952) : AppColors.error;
    return Tooltip(
      message: 'Compared with yesterday',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: up ? const Color(0xFFEFF4FF) : AppColors.errorBg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(up ? Icons.trending_up_rounded : Icons.trending_down_rounded, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              '${up ? '+' : ''}${pct.toStringAsFixed(1)}% vs yesterday',
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sparkBar(double heightFraction, bool isHighlighted) {
    return Expanded(
      child: Container(
        height: 36 * heightFraction,
        decoration: BoxDecoration(
          color: isHighlighted ? AppColors.emeraldPrimary : const Color(0xFFDCE9FF),
          borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
        ),
      ),
    );
  }

  Widget _buildLowStockRow(ShopItem item, String cur) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Center(
              child: Icon(Icons.inventory_2_rounded, size: 20, color: AppColors.emeraldPrimary),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: AppColors.textPrimary),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  '${item.stockQuantity} left (Min ${item.lowStockThreshold})',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.error),
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () => _quickRestock(item, 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.emeraldPrimary,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.add_shopping_cart_rounded, size: 14, color: Colors.white),
                  SizedBox(width: 4),
                  Text(
                    'Reorder',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSaleItem(Sale s, String cur) {
    final isMpesa = s.paymentMethod.toLowerCase().contains('mpesa') || s.paymentMethod.toLowerCase().contains('m-pesa');
    final timeStr = DateFormat('hh:mm a').format(s.createdAt);

    return InkWell(
      onTap: () => _viewReceipt(s),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                isMpesa ? Icons.phone_android_rounded : Icons.payments_rounded,
                color: isMpesa ? AppColors.emeraldPrimary : const Color(0xFF565E74),
                size: 20,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '#${s.receiptNumber}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${s.paymentMethod} • $timeStr',
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  '$cur ${s.totalAmount.toStringAsFixed(0)}',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.check_circle_rounded, size: 12, color: Color(0xFF007952)),
                    SizedBox(width: 3),
                    Text(
                      'Paid',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF007952),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
