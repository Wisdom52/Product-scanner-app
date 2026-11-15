import 'package:flutter/material.dart';
import '../../models/shop.dart';
import '../../services/database_helper.dart';
import '../../theme/app_colors.dart';
import 'account/shop_dialogs.dart';
import 'dashboard/shop_dashboard_screen.dart';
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

  final GlobalKey<ShopDashboardScreenState> _dashKey = GlobalKey();
  final GlobalKey<ShopInventoryScreenState> _invKey = GlobalKey();
  final GlobalKey<ShopSalesHistoryScreenState> _salesKey = GlobalKey();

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

  void _onTabTapped(int index, {int? subTab}) {
    setState(() => _currentIndex = index);
    if (index == 0) {
      _dashKey.currentState?.refreshDashboard();
    } else if (index == 2) {
      _invKey.currentState?.refreshInventory();
      _refreshBadge();
    } else if (index == 3) {
      _salesKey.currentState?.refreshSales();
    }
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          ShopDashboardScreen(
            key: _dashKey,
            shop: _shop,
            onNavigateTab: _onTabTapped,
            onInventoryChanged: _onDataChanged,
            onEditShop: _openShopSettings,
          ),
          ShopPosScreen(
            shop: _shop,
            onInventoryChanged: _onDataChanged,
          ),
          ShopInventoryScreen(
            key: _invKey,
            shop: _shop,
          ),
          ShopSalesHistoryScreen(
            key: _salesKey,
            shop: _shop,
          ),
        ],
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: Color(0xFFE2E8F0), width: 1)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              _navItem(0, Icons.dashboard_outlined, Icons.dashboard_rounded, 'Overview'),
              _navItem(1, Icons.point_of_sale_outlined, Icons.point_of_sale_rounded, 'Cashier'),
              _navItem(2, Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Inventory', badge: _lowStockCount),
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
                  size: 24,
                  color: active ? AppColors.emeraldPrimary : const Color(0xFF64748B),
                ),
                if (badge > 0)
                  Positioned(
                    top: -4,
                    right: -8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      constraints: const BoxConstraints(minWidth: 16, minHeight: 14),
                      child: Text(
                        badge > 99 ? '99+' : '$badge',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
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
                fontSize: 11,
                fontWeight: active ? FontWeight.w800 : FontWeight.w500,
                color: active ? AppColors.emeraldPrimary : const Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
