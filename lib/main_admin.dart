import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';
import 'package:sqflite/sqflite.dart';
import 'admin/admin_root.dart';
import 'admin/services/admin_auth_service.dart';
import 'config/supabase_config.dart';
import 'services/database_helper.dart';
import 'theme/app_theme.dart';

/// Entry point for the StockPulse Administrator web portal.
///
///   flutter run -d chrome -t lib/main_admin.dart
///   flutter build web -t lib/main_admin.dart
///
/// The shop/merchant mobile app uses `lib/main.dart` and contains no admin code.
void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kIsWeb) {
    // SQLite in the browser (WASM, persisted to IndexedDB).
    databaseFactory = databaseFactoryFfiWeb;
  }

  // Local browser storage (admin scan history only).
  await DatabaseHelper.instance.database;

  // The master catalog and shop product requests live in Supabase.
  await SupabaseConfig.initialize();
  await AdminAuthService.instance.init();

  runApp(const StockPulseAdminApp());
}

class StockPulseAdminApp extends StatelessWidget {
  const StockPulseAdminApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StockPulse Admin',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const AdminRoot(),
    );
  }
}
