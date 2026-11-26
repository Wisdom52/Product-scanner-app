import 'package:flutter/material.dart';
import 'screens/auth/admin_login_screen.dart';
import 'screens/main_shell.dart';
import 'services/admin_auth_service.dart';

/// Root router for the Administrator web portal.
///
/// - Not signed in → [AdminLoginScreen]
/// - Signed in     → admin workspace ([MainShell])
///
/// The admin portal cannot open a shop's workspace. Shops' sales, stock and
/// customer data stay private on their phones; the admin only sees the shop
/// directory and product requests (see supabase/schema.sql).
class AdminRoot extends StatefulWidget {
  const AdminRoot({super.key});

  @override
  State<AdminRoot> createState() => _AdminRootState();
}

class _AdminRootState extends State<AdminRoot> {
  @override
  void initState() {
    super.initState();
    AdminAuthService.instance.addListener(_onChange);
  }

  @override
  void dispose() {
    AdminAuthService.instance.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    if (!AdminAuthService.instance.isAuthenticated) {
      return const AdminLoginScreen();
    }
    return const MainShell();
  }
}
