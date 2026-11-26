import 'package:flutter/material.dart';
import '../services/app_mode_service.dart';
import 'auth/auth_gateway_screen.dart';
import 'shop/shop_shell.dart';

/// Root navigation router for the shop/merchant app: switches between the
/// Authentication/Portal Gateway and the Shop Owner workspace.
/// (The Administrator portal is a separate web app — see lib/main_admin.dart.)
class RootNavigation extends StatefulWidget {
  const RootNavigation({super.key});

  @override
  State<RootNavigation> createState() => _RootNavigationState();
}

class _RootNavigationState extends State<RootNavigation> {
  @override
  void initState() {
    super.initState();
    AppModeService.instance.addListener(_handleModeChange);
  }

  @override
  void dispose() {
    AppModeService.instance.removeListener(_handleModeChange);
    super.dispose();
  }

  void _handleModeChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final service = AppModeService.instance;

    // 1. If not authenticated, show the Auth / Gateway Portal Screen
    if (!service.isAuthenticated) {
      return const AuthGatewayScreen();
    }

    // 2. Authenticated Shop Owner workspace
    final shop = service.activeShop;
    if (shop == null) {
      return const AuthGatewayScreen();
    }
    return ShopShell(
      key: ValueKey('shop_${shop.id}'),
      shop: shop,
    );
  }
}

