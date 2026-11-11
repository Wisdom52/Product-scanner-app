import 'package:flutter/material.dart';
import '../../models/shop.dart';
import '../../services/database_helper.dart';
import '../../theme/app_colors.dart';
import 'account/shop_dialogs.dart';
import 'dashboard/shop_dashboard_screen.dart';
import 'inventory/shop_add_stock_sheet.dart';
import 'inventory/shop_inventory_screen.dart';
import 'pos/shop_pos_screen.dart';
import 'sales/shop_sales_history_screen.dart';

class ShopShell extends StatefulWidget {
  final Shop shop;
  const ShopShell({super.key, required this.shop});

  @override
  State<ShopShell> createState() => _ShopShellState();
}

class _ShopShellState extends State<ShopShell> {
  int _currentIndex = 0;
  late Shop _shop;
  int _lowStockCount = 0;

  final GlobalKey<ShopDashboardScreenState>   _dashKey = GlobalKey();
  final GlobalKey<ShopInventoryScreenState>   _invKey  = GlobalKey();
  final GlobalKey<ShopSalesHistoryScreenState>_salesKey= GlobalKey();

  @override
  void initState() {
    super.initState();
    _shop = widget.shop;
    _refreshBadge();
  }

  Future<void> _refreshBadge() async {
    if (_shop.id == null) return;
    try {
      final low = await DatabaseHelper.instance.getLowStockItems(_shop.id!);
      if (mounted) setState(() => _lowStockCount = low.length);
    } catch (_) {}
  }

  void _onDataChanged() {
    _dashKey.currentState?.refreshDashboard();
    _invKey.currentState?.refreshInventory();
    _salesKey.currentState?.refreshSales();
    _refreshBadge();
  }

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
    if (index == 0) _dashKey.currentState?.refreshDashboard();
    else if (index == 2) { _invKey.currentState?.refreshInventory(); _refreshBadge(); }
    else if (index == 3) _salesKey.currentState?.refreshSales();
  }

  Future<void> _openShopSettings() async {
    final updated = await EditShopDialog.show(context, _shop);
    if (!mounted) return;
    if (updated != null) {
      setState(() => _shop = updated);
      _onDataChanged();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  void _openBarcodeLookup() {
    ShopAddStockSheet.show(
      context,
      shop: _shop,
      barcode: '',
      onInventoryChanged: _onDataChanged,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          ShopDashboardScreen(
            key: _dashKey, shop: _shop,
            onNavigateTab: _onTabTapped,
            onInventoryChanged: _onDataChanged,
            onEditShop: _openShopSettings,
          ),
          ShopPosScreen(shop: _shop, onInventoryChanged: _onDataChanged),
          ShopInventoryScreen(key: _invKey, shop: _shop),
          ShopSalesHistoryScreen(key: _salesKey, shop: _shop),
        ],
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.borderDefault, width: 1)),
      ),
      child: SafeArea(
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              _navItem(0, Icons.home_outlined, Icons.home_rounded, 'Overview'),
              _navItem(1, Icons.point_of_sale_outlined, Icons.point_of_sale_rounded, 'Cashier'),
              _centerLookupButton(),
              _navItem(2, Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Stock',
                  badge: _lowStockCount),
              _navItem(3, Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Sales'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label, {int badge = 0}) {
    final active = _currentIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(index),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Icon(
                  active ? activeIcon : icon,
                  size: 22,
                  color: active ? AppColors.shopPrimary : AppColors.textMuted,
                ),
                if (badge > 0)
                  Positioned(
                    top: -4, right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.amber,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 14),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: const TextStyle(
                          fontSize: 9, fontWeight: FontWeight.w900, color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? AppColors.shopPrimary : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _centerLookupButton() {
    return GestureDetector(
      onTap: _openBarcodeLookup,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 46, height: 46,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.shopPrimary, Color(0xFF7B7EF8)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.shopPrimary.withValues(alpha: 0.35),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 22),
            ),
            const SizedBox(height: 2),
            const Text(
              'Lookup',
              style: TextStyle(
                fontSize: 10, fontWeight: FontWeight.w700,
                color: AppColors.shopPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
