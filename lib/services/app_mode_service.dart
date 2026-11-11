import 'package:flutter/material.dart';
import '../models/shop.dart';
import 'database_helper.dart';

enum AppRole {
  admin,
  shopOwner,
}

/// Global service managing authentication state, active application role
/// (Admin vs Shop Owner), and active Shop profile.
class AppModeService extends ChangeNotifier {
  static final AppModeService instance = AppModeService._internal();
  AppModeService._internal();

  AppRole _currentRole = AppRole.admin;
  Shop? _activeShop;
  List<Shop> _allShops = [];
  bool _isInitialized = false;
  bool _isAuthenticated = false;

  AppRole get currentRole => _currentRole;
  Shop? get activeShop => _activeShop;
  List<Shop> get allShops => List.unmodifiable(_allShops);
  bool get isInitialized => _isInitialized;
  bool get isAuthenticated => _isAuthenticated;
  bool get isAdmin => _isAuthenticated && _currentRole == AppRole.admin;
  bool get isShopOwner => _isAuthenticated && _currentRole == AppRole.shopOwner;

  /// Default Admin PIN for testing or admin login
  static const String defaultAdminPin = '1234';

  /// Initialize service and load existing shops
  Future<void> init() async {
    if (_isInitialized) return;
    await refreshShops();

    _isInitialized = true;
    notifyListeners();
  }

  /// Reload shops from SQLite
  Future<void> refreshShops() async {
    _allShops = await DatabaseHelper.instance.getShops();

    // Update active shop reference if it exists in the new list
    if (_activeShop != null) {
      final index = _allShops.indexWhere((s) => s.id == _activeShop!.id);
      if (index != -1) {
        _activeShop = _allShops[index];
      } else if (_allShops.isNotEmpty) {
        _activeShop = _allShops.first;
      } else {
        _activeShop = null;
      }
    }

    notifyListeners();
  }

  /// Authenticate into Administrator mode
  bool loginAsAdmin({String pin = defaultAdminPin}) {
    // Allows defaultAdminPin or 'admin'
    if (pin.trim() == defaultAdminPin || pin.trim().toLowerCase() == 'admin' || pin.trim().isEmpty) {
      _currentRole = AppRole.admin;
      _isAuthenticated = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Authenticate into Shop Owner mode with a specific shop account
  void loginAsShop(Shop shop) {
    _activeShop = shop;
    _currentRole = AppRole.shopOwner;
    _isAuthenticated = true;
    notifyListeners();
  }

  /// Sign out to the Auth / Portal Gateway screen
  void signOut() {
    _isAuthenticated = false;
    _activeShop = null;
    notifyListeners();
  }

  /// Legacy helper for internal tab switching
  void switchToAdmin() {
    loginAsAdmin();
  }

  /// Legacy helper for internal tab switching
  void switchToShop(Shop shop) {
    loginAsShop(shop);
  }

  /// Sign up a new merchant shop account and immediately authenticate into it
  Future<Shop> signUpShop({
    required String name,
    required String ownerName,
    String phone = '',
    String location = '',
    String currency = 'KES',
  }) async {
    final newShop = Shop(
      name: name,
      ownerName: ownerName,
      phone: phone,
      location: location,
      currency: currency,
    );

    final id = await DatabaseHelper.instance.insertShop(newShop);
    final created = newShop.copyWith(id: id);

    await refreshShops();
    _activeShop = created;
    _currentRole = AppRole.shopOwner;
    _isAuthenticated = true;
    notifyListeners();

    return created;
  }

  /// Create a new shop account (backward compatibility)
  Future<Shop> createShop({
    required String name,
    required String ownerName,
    String phone = '',
    String location = '',
    String currency = 'KES',
  }) async {
    return await signUpShop(
      name: name,
      ownerName: ownerName,
      phone: phone,
      location: location,
      currency: currency,
    );
  }

  /// Update an existing shop's details
  Future<Shop> updateShop(Shop shop) async {
    await DatabaseHelper.instance.updateShop(shop);
    await refreshShops();

    // If we just edited the active shop, keep it in sync
    if (_activeShop?.id == shop.id) {
      final idx = _allShops.indexWhere((s) => s.id == shop.id);
      if (idx != -1) _activeShop = _allShops[idx];
    }

    notifyListeners();
    return _activeShop ?? shop;
  }

  /// Delete a shop and its data permanently
  Future<void> deleteShop(int shopId) async {
    await DatabaseHelper.instance.deleteShop(shopId);

    if (_activeShop?.id == shopId) {
      _activeShop = null;
      _currentRole = AppRole.admin;
    }

    await refreshShops();
    notifyListeners();
  }
}

