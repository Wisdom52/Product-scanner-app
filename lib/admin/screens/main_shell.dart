import 'package:flutter/material.dart';
import '../../theme/app_colors.dart';
import 'shops/admin_shops_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'export/export_screen.dart';
import 'products/products_screen.dart';

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  final GlobalKey<DashboardScreenState>   _dashboardKey  = GlobalKey();
  final GlobalKey<ProductsScreenState>    _productsKey   = GlobalKey();
  final GlobalKey<AdminShopsScreenState>  _shopsKey      = GlobalKey();

  void _onDatabaseChanged() {
    _dashboardKey.currentState?.refreshData();
    _productsKey.currentState?.refreshProducts();
    _shopsKey.currentState?.refreshShops();
  }

  // Tabs: 0 Home · 1 Catalog (includes the scanner) · 2 Shops · 3 Backup
  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
    if (index == 0) {
      _dashboardKey.currentState?.refreshData();
    } else if (index == 1) {
      _productsKey.currentState?.refreshProducts();
    } else if (index == 2) {
      _shopsKey.currentState?.refreshShops();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(
            key: _dashboardKey,
            onNavigateTab: _onTabTapped,
            onDatabaseChanged: _onDatabaseChanged,
          ),
          ProductsScreen(key: _productsKey, onDatabaseChanged: _onDatabaseChanged),
          AdminShopsScreen(key: _shopsKey),
          const ExportScreen(),
        ],
      ),
      bottomNavigationBar: _buildNavBar(),
    );
  }

  Widget _buildNavBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: const Border(top: BorderSide(color: AppColors.borderDefault, width: 1)),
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
              _navItem(0, Icons.grid_view_rounded, Icons.grid_view_rounded, 'Home'),
              _navItem(1, Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Catalog'),
              _navItem(2, Icons.storefront_outlined, Icons.storefront_rounded, 'Shops'),
              _navItem(3, Icons.backup_outlined, Icons.backup_rounded, 'Backup'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _navItem(int index, IconData icon, IconData activeIcon, String label) {
    final active = _currentIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => _onTabTapped(index),
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              active ? activeIcon : icon,
              size: 22,
              color: active ? AppColors.emeraldPrimary : AppColors.textMuted,
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                color: active ? AppColors.emeraldPrimary : AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
