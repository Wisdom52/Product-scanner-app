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

  // A failure in any startup step must not leave the page blank: log it and
  // open the portal anyway (the login screen reports connection problems).
  Future<void> step(String name, Future<void> Function() run) async {
    try {
      await run().timeout(const Duration(seconds: 20));
    } catch (e, st) {
      debugPrint('Admin startup: $name failed: $e\n$st');
    }
  }

  // Local browser storage (admin scan history only).
  await step('local database', () => DatabaseHelper.instance.database);

  // The master catalog and shop product requests live in Supabase.
  await step('Supabase', SupabaseConfig.initialize);
  await step('sign-in check', AdminAuthService.instance.init);

  // A screen that fails to build shows a message instead of a blank area.
  ErrorWidget.builder = (details) => _BuildErrorPanel(details);

  runApp(const StockPulseAdminApp());
}

class _BuildErrorPanel extends StatelessWidget {
  const _BuildErrorPanel(this.details);

  final FlutterErrorDetails details;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, color: Colors.redAccent, size: 40),
              const SizedBox(height: 12),
              const Text(
                'This part of the portal could not be displayed.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: Colors.black87),
              ),
              const SizedBox(height: 6),
              Text(
                kReleaseMode
                    ? 'Reload the page. If it keeps happening, check that supabase/schema.sql has been run on the database.'
                    : details.exceptionAsString(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.black54),
              ),
            ],
          ),
        ),
      ),
    );
  }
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
