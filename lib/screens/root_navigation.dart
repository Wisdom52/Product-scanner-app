import 'package:flutter/material.dart';
import '../services/app_lock_service.dart';
import '../services/app_mode_service.dart';
import '../services/shop_auth_service.dart';
import 'auth/auth_gateway_screen.dart';
import 'shop/account/security_screens.dart';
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
  late final Listenable _state = Listenable.merge(
      [AppModeService.instance, ShopAuthService.instance, AppLockService.instance]);

  @override
  void initState() {
    super.initState();
    _state.addListener(_handleModeChange);
  }

  @override
  void dispose() {
    _state.removeListener(_handleModeChange);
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

    // 3. Security gates before the shop opens.
    final auth = ShopAuthService.instance;
    final lock = AppLockService.instance;
    if (auth.keptSignedIn && !lock.hasPin) return const SetPinScreen();
    if (lock.locked) return const PinLockScreen();
    if (auth.mustChangePassword) return const ForcedPasswordChangeScreen();

    return ShopShell(
      key: ValueKey('shop_${shop.id}'),
      shop: shop,
    );
  }
}

