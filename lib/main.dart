import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'config/supabase_config.dart';
import 'screens/root_navigation.dart';
import 'services/app_mode_service.dart';
import 'services/database_helper.dart';
import 'services/remote_catalog_service.dart';
import 'services/insights_service.dart';
import 'services/shop_auth_service.dart';
import 'services/shop_directory_service.dart';
import 'theme/app_theme.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Set system UI overlay style for seamless light theme
  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  // Initialize SQLite database instance eagerly
  await DatabaseHelper.instance.database;

  // Initialize App Mode & Shop Service
  await AppModeService.instance.init();

  // Connect to the admin's online catalog (optional — the app works offline
  // without it) and deliver any product requests queued while offline.
  await SupabaseConfig.initialize();
  await ShopDirectoryService.instance.init(); // saved account status (e.g. suspended)
  // Reopen the shop the owner stayed logged in to (works offline; the
  // session is checked with the server once online).
  await InsightsService.instance.init();
  await ShopAuthService.instance.init();
  RemoteCatalogService.instance.startBackgroundSync();
  _syncOnResume = AppLifecycleListener(
    onResume: () => RemoteCatalogService.instance.syncAll(),
  );

  // When a shop owner logs in (or edits their shop), list the shop's
  // administrative details in the admin directory. Nothing else is shared.
  AppModeService.instance.addListener(() {
    final mode = AppModeService.instance;
    final main = mode.currentMainShop;
    if (mode.isShopOwner && main != null) {
      ShopDirectoryService.instance.ensureRegistered(main);
    }
  });

  runApp(const StockPulseApp());
}

// Kept alive for the lifetime of the app.
// ignore: unused_element
AppLifecycleListener? _syncOnResume;

class StockPulseApp extends StatelessWidget {
  const StockPulseApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'StockPulse Scanner & Retail',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      home: const RootNavigation(),
    );
  }
}
