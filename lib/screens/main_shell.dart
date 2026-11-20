import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'admin/admin_shops_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'export/export_screen.dart';
import 'products/products_screen.dart';
import 'scan/scan_screen.dart';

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

  void _onTabTapped(int index) {
    setState(() => _currentIndex = index);
    if (index == 0) _dashboardKey.currentState?.refreshData();
    else if (index == 2) _productsKey.currentState?.refreshProducts();
    else if (index == 3) _shopsKey.currentState?.refreshShops();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: [
          DashboardScreen(key: _dashboardKey, onNavigateTab: _onTabTapped),
          ScanScreen(onDatabaseChanged: _onDatabaseChanged),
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
              _navItem(2, Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Catalog'),
              _centerScanButton(),
              _navItem(3, Icons.storefront_outlined, Icons.storefront_rounded, 'Shops'),
              _navItem(4, Icons.backup_outlined, Icons.backup_rounded, 'Backup'),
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

  Widget _centerScanButton() {
    final active = _currentIndex == 1;
    return GestureDetector(
      onTap: () => _onTabTapped(1),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                gradient: active
                    ? const LinearGradient(
                        colors: [AppColors.emeraldPrimary, AppColors.mintAccent],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: active ? null : AppColors.surfaceContainerHigh,
                shape: BoxShape.circle,
                boxShadow: active
                    ? [
                        BoxShadow(
                          color: AppColors.emeraldPrimary.withValues(alpha: 0.4),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Icon(
                Icons.qr_code_scanner_rounded,
                color: active ? Colors.white : AppColors.textMuted,
                size: 22,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Scan',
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
