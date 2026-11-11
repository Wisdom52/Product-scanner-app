import 'package:flutter/material.dart';
import '../services/app_mode_service.dart';
import 'auth/auth_gateway_screen.dart';
import 'main_shell.dart';
import 'shop/shop_shell.dart';

/// Root navigation router that switches cleanly between the
/// Authentication/Portal Gateway, Administrator workspace,
/// and Shop Owner workspace.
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

    // 2. If authenticated as Shop Owner with active shop
    if (service.isShopOwner && service.activeShop != null) {
      return ShopShell(
        key: ValueKey('shop_${service.activeShop!.id}'),
        shop: service.activeShop!,
      );
    }

    // 3. Authenticated Administrator Workspace
    return const MainShell();
  }
}

