import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../theme/app_colors.dart';
import '../services/admin_auth_service.dart';
import '../widgets/admin_ui.dart';
import 'audit/audit_log_screen.dart';
import 'dashboard/dashboard_screen.dart';
import 'export/export_screen.dart';
import 'insights/insights_screen.dart';
import 'products/products_screen.dart';
import 'quality/data_quality_screen.dart';
import 'reports/reports_screen.dart';
import 'requests/product_requests_screen.dart';
import 'shops/admin_shops_screen.dart';
import 'team/team_screen.dart';

/// Page indexes of the portal.
class AdminPages {
  static const dashboard = 0;
  static const catalog = 1;
  static const quality = 2;
  static const requests = 3;
  static const shops = 4;
  static const reports = 5;
  static const insights = 6;
  static const backup = 7;
  static const team = 8;
  static const audit = 9;
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  const _NavItem(this.icon, this.activeIcon, this.label);
}

/// Workspace frame of the admin portal.
///
/// - Desktop (≥ 1200 px): full sidebar with labels.
/// - Tablet / small laptop: collapsed icon rail.
/// - Phone: bottom navigation bar with a "More" menu.
///
/// Signs the admin out after [_idleLimit] without any mouse or keyboard use.
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  static const _items = [
    _NavItem(Icons.space_dashboard_outlined, Icons.space_dashboard_rounded, 'Dashboard'),
    _NavItem(Icons.inventory_2_outlined, Icons.inventory_2_rounded, 'Catalog'),
    _NavItem(Icons.rule_rounded, Icons.rule_rounded, 'Data Quality'),
    _NavItem(Icons.inbox_outlined, Icons.inbox_rounded, 'Requests'),
    _NavItem(Icons.storefront_outlined, Icons.storefront_rounded, 'Shops'),
    _NavItem(Icons.insights_outlined, Icons.insights_rounded, 'Reports'),
    _NavItem(Icons.query_stats_rounded, Icons.query_stats_rounded, 'Market Insights'),
    _NavItem(Icons.cloud_sync_outlined, Icons.cloud_sync_rounded, 'Backup & Data'),
    _NavItem(Icons.shield_outlined, Icons.shield_rounded, 'Team & Security'),
    _NavItem(Icons.history_rounded, Icons.history_rounded, 'Audit Log'),
  ];

  /// Sidebar sections: (title, first index, last index).
  static const _sections = [
    ('WORKSPACE', 0, 7),
    ('ADMINISTRATION', 8, 9),
  ];

  /// Pages on the phone bottom bar; the rest live under "More".
  static const _phonePages = [AdminPages.dashboard, AdminPages.catalog, AdminPages.requests, AdminPages.shops];

  static const _idleLimit = AdminAuthService.idleLimit;

  int _currentIndex = 0;
  final RequestsFeed _feed = RequestsFeed()..start();

  final GlobalKey<DashboardScreenState> _dashboardKey = GlobalKey();
  final GlobalKey<ProductsScreenState> _productsKey = GlobalKey();
  final GlobalKey<AdminShopsScreenState> _shopsKey = GlobalKey();
  final GlobalKey<DataQualityScreenState> _qualityKey = GlobalKey();
  final GlobalKey<ReportsScreenState> _reportsKey = GlobalKey();
  final GlobalKey<InsightsScreenState> _insightsKey = GlobalKey();
  final GlobalKey<AuditLogScreenState> _auditKey = GlobalKey();

  /// Pages are built the first time they are opened.
  final Set<int> _visited = {0};

  DateTime _lastActivity = DateTime.now();
  Timer? _idleTimer;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _idleTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (DateTime.now().difference(_lastActivity) >= _idleLimit) {
        _idleTimer?.cancel();
        AdminAuthService.instance.signOut(
          reason: 'You were signed out after ${_idleLimit.inMinutes} minutes of inactivity.',
        );
      }
    });
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _idleTimer?.cancel();
    _feed.dispose();
    super.dispose();
  }

  void _active() {
    _lastActivity = DateTime.now();
    AdminAuthService.instance.touch();
  }

  bool _onKey(KeyEvent _) {
    _active();
    return false;
  }

  void _onDatabaseChanged() {
    _dashboardKey.currentState?.refreshData();
    _productsKey.currentState?.refreshProducts();
    _shopsKey.currentState?.refreshShops();
    _qualityKey.currentState?.refresh();
  }

  void _onTabTapped(int index) {
    setState(() {
      _currentIndex = index;
      _visited.add(index);
    });
    switch (index) {
      case AdminPages.dashboard:
        _dashboardKey.currentState?.refreshData();
      case AdminPages.catalog:
        _productsKey.currentState?.refreshProducts();
      case AdminPages.quality:
        _qualityKey.currentState?.refresh();
      case AdminPages.shops:
        _shopsKey.currentState?.refreshShops();
      case AdminPages.reports:
        _reportsKey.currentState?.refresh();
      case AdminPages.insights:
        _insightsKey.currentState?.refresh();
      case AdminPages.audit:
        _auditKey.currentState?.refresh();
    }
  }

  Widget _page(int index) {
    if (!_visited.contains(index)) return const SizedBox.shrink();
    switch (index) {
      case AdminPages.dashboard:
        return DashboardScreen(
          key: _dashboardKey,
          feed: _feed,
          onNavigateTab: _onTabTapped,
          onDatabaseChanged: _onDatabaseChanged,
        );
      case AdminPages.catalog:
        return ProductsScreen(key: _productsKey, onDatabaseChanged: _onDatabaseChanged);
      case AdminPages.quality:
        return DataQualityScreen(key: _qualityKey, onDatabaseChanged: _onDatabaseChanged);
      case AdminPages.requests:
        return ProductRequestsScreen(feed: _feed, onDatabaseChanged: _onDatabaseChanged);
      case AdminPages.shops:
        return AdminShopsScreen(key: _shopsKey);
      case AdminPages.reports:
        return ReportsScreen(key: _reportsKey, onNavigateTab: _onTabTapped);
      case AdminPages.insights:
        return InsightsScreen(key: _insightsKey);
      case AdminPages.backup:
        return const ExportScreen();
      case AdminPages.team:
        return const TeamScreen();
      case AdminPages.audit:
        // The log holds personal data (old and new values): super admins only.
        if (!AdminAuthService.instance.isSuperAdmin) {
          return const AdminPage(
            title: 'Audit Log',
            body: AdminEmptyNote(
              icon: Icons.lock_outline_rounded,
              text: 'Only super admins can read the audit log.',
            ),
          );
        }
        return AuditLogScreen(key: _auditKey);
    }
    return const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < AdminBreakpoints.compact;

    final pages = Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _active(),
      onPointerHover: (_) => _active(),
      onPointerSignal: (_) => _active(),
      child: IndexedStack(
        index: _currentIndex,
        children: [for (var i = 0; i < _items.length; i++) _page(i)],
      ),
    );

    if (compact) {
      return Scaffold(body: pages, bottomNavigationBar: _buildBottomNav());
    }

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(
            items: _items,
            sections: _sections,
            extended: width >= AdminBreakpoints.expanded,
            selected: _currentIndex,
            onSelect: _onTabTapped,
            feed: _feed,
            badgeIndex: AdminPages.requests,
          ),
          Expanded(child: pages),
        ],
      ),
    );
  }

  // ── Phone layout ──────────────────────────────────────────────────────────

  Widget _buildBottomNav() {
    final onMore = !_phonePages.contains(_currentIndex);
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppColors.borderDefault, width: 1)),
      ),
      child: SafeArea(
        child: SizedBox(
          height: 64,
          child: ListenableBuilder(
            listenable: _feed,
            builder: (context, _) => Row(
              children: [
                for (final i in _phonePages)
                  _bottomNavItem(
                    icon: _currentIndex == i ? _items[i].activeIcon : _items[i].icon,
                    label: _items[i].label,
                    active: _currentIndex == i,
                    badge: i == AdminPages.requests ? _feed.pendingCount : 0,
                    onTap: () => _onTabTapped(i),
                  ),
                _bottomNavItem(
                  icon: Icons.more_horiz_rounded,
                  label: onMore ? _items[_currentIndex].label.split(' ').first : 'More',
                  active: onMore,
                  onTap: _showMoreSheet,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bottomNavItem({
    required IconData icon,
    required String label,
    required bool active,
    required VoidCallback onTap,
    int badge = 0,
  }) {
    final color = active ? AppColors.emeraldPrimary : AppColors.textMuted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              backgroundColor: AppColors.error,
              child: Icon(icon, size: 22, color: color),
            ),
            const SizedBox(height: 3),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, fontWeight: active ? FontWeight.w700 : FontWeight.w500, color: color)),
          ],
        ),
      ),
    );
  }

  void _showMoreSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (var i = 0; i < _items.length; i++)
              if (!_phonePages.contains(i))
                ListTile(
                  leading: Icon(_items[i].icon, color: AppColors.emeraldPrimary),
                  title: Text(_items[i].label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  selected: _currentIndex == i,
                  onTap: () {
                    Navigator.pop(ctx);
                    _onTabTapped(i);
                  },
                ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppColors.error),
              title: const Text('Sign Out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
              onTap: () {
                Navigator.pop(ctx);
                confirmAdminSignOut(context);
              },
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sidebar ─────────────────────────────────────────────────────────────────

class _Sidebar extends StatelessWidget {
  final List<_NavItem> items;
  final List<(String, int, int)> sections;
  final bool extended;
  final int selected;
  final ValueChanged<int> onSelect;
  final RequestsFeed feed;
  final int badgeIndex;

  const _Sidebar({
    required this.items,
    required this.sections,
    required this.extended,
    required this.selected,
    required this.onSelect,
    required this.feed,
    required this.badgeIndex,
  });

  static const _bg = AppColors.slateCharcoal;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      width: extended ? 256 : 80,
      color: _bg,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _brand(),
            Expanded(
              child: ListenableBuilder(
                listenable: feed,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    for (final (title, first, last) in sections) ...[
                      if (extended)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                          child: Text(
                            title,
                            style: const TextStyle(
                                fontSize: 10, fontWeight: FontWeight.w700, color: Colors.white38, letterSpacing: 1.2),
                          ),
                        )
                      else
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10, horizontal: 24),
                          child: Divider(color: Colors.white10, height: 1),
                        ),
                      for (var i = first; i <= last; i++)
                        _navTile(i, badge: i == badgeIndex ? feed.pendingCount : 0),
                    ],
                  ],
                ),
              ),
            ),
            _account(context),
          ],
        ),
      ),
    );
  }

  Widget _brand() {
    final logo = Container(
      width: 38, height: 38,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppColors.emeraldPrimary, AppColors.mintAccent],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
    );
    return Container(
      height: 76,
      padding: EdgeInsets.symmetric(horizontal: extended ? 20 : 0),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.white10))),
      alignment: extended ? Alignment.centerLeft : Alignment.center,
      child: extended
          ? Row(
              children: [
                logo,
                const SizedBox(width: 12),
                const Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('StockPulse',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3)),
                    Text('Admin Console',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: Colors.white54)),
                  ],
                ),
              ],
            )
          : logo,
    );
  }

  Widget _navTile(int index, {int badge = 0}) {
    final item = items[index];
    final active = selected == index;
    final fg = active ? Colors.white : Colors.white60;

    final icon = Badge(
      isLabelVisible: badge > 0 && !extended,
      smallSize: 8,
      backgroundColor: AppColors.error,
      child: Icon(active ? item.activeIcon : item.icon, size: 20, color: active ? AppColors.mintAccent : fg),
    );

    final tile = Padding(
      padding: EdgeInsets.symmetric(horizontal: extended ? 12 : 14, vertical: 2),
      child: Material(
        color: active ? Colors.white.withValues(alpha: 0.08) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          hoverColor: Colors.white.withValues(alpha: 0.05),
          onTap: () => onSelect(index),
          child: Container(
            height: 42,
            padding: EdgeInsets.symmetric(horizontal: extended ? 12 : 0),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              border: Border(
                left: BorderSide(color: active ? AppColors.mintAccent : Colors.transparent, width: 3),
              ),
            ),
            alignment: extended ? Alignment.centerLeft : Alignment.center,
            child: extended
                ? Row(
                    children: [
                      icon,
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          item.label,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                            color: fg,
                          ),
                        ),
                      ),
                      if (badge > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.error,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('$badge',
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white)),
                        ),
                    ],
                  )
                : icon,
          ),
        ),
      ),
    );

    return extended ? tile : Tooltip(message: item.label, preferBelow: false, child: tile);
  }

  Widget _account(BuildContext context) {
    final auth = AdminAuthService.instance;
    final email = auth.email ?? 'Administrator';
    final initial = email.isNotEmpty ? email[0].toUpperCase() : 'A';
    final avatar = CircleAvatar(
      radius: 17,
      backgroundColor: AppColors.emeraldPrimary,
      child: Text(initial, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white)),
    );
    final signOut = IconButton(
      tooltip: 'Sign out',
      onPressed: () => confirmAdminSignOut(context),
      icon: const Icon(Icons.logout_rounded, size: 19, color: Colors.white60),
    );

    return Container(
      decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white10))),
      padding: EdgeInsets.symmetric(horizontal: extended ? 16 : 0, vertical: 14),
      child: extended
          ? Row(
              children: [
                avatar,
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(email,
                          maxLines: 1, overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Colors.white)),
                      Row(
                        children: [
                          const CircleAvatar(radius: 3, backgroundColor: AppColors.mintAccent),
                          const SizedBox(width: 5),
                          Text(auth.role?.label ?? 'Administrator',
                              style: const TextStyle(fontSize: 11, color: Colors.white54)),
                        ],
                      ),
                    ],
                  ),
                ),
                signOut,
              ],
            )
          : Column(children: [
              Tooltip(message: '$email · ${auth.role?.label ?? ''}', child: avatar),
              const SizedBox(height: 6),
              signOut,
            ]),
    );
  }
}
