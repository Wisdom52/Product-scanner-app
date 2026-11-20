import 'package:flutter/material.dart';
import '../models/shop.dart';
import 'database_helper.dart';

enum AppRole {
  admin,
  shopOwner,
}

/// Global service managing authentication state, active application role
/// (Admin vs Shop Owner), active Shop profile, and branch switching.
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

  /// Main shops only (primary merchant accounts without parent_id)
  List<Shop> get mainShops => _allShops.where((s) => s.isMainShop).toList();

  /// Returns the current main shop account for the active session.
  /// If the active shop is already a main shop, returns it.
  /// If the active shop is a branch, returns its parent main shop.
  Shop? get currentMainShop {
    if (_activeShop == null) return null;
    if (_activeShop!.isMainShop) return _activeShop;
    return _allShops.firstWhere(
      (s) => s.id == _activeShop!.parentId,
      orElse: () => _activeShop!,
    );
  }

  /// Get all branches belonging to a specific main shop
  List<Shop> getBranchesForShop(int mainShopId) {
    return _allShops.where((s) => s.parentId == mainShopId).toList();
  }

  /// Get branches for the currently logged-in main shop
  List<Shop> get currentBranches {
    final main = currentMainShop;
    if (main == null || main.id == null) return [];
    return getBranchesForShop(main.id!);
  }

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
      } else if (mainShops.isNotEmpty) {
        _activeShop = mainShops.first;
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
    if (pin.trim() == defaultAdminPin || pin.trim().toLowerCase() == 'admin' || pin.trim().isEmpty) {
      _currentRole = AppRole.admin;
      _isAuthenticated = true;
      notifyListeners();
      return true;
    }
    return false;
  }

  /// Authenticate into Shop Owner mode with a main shop account.
  /// Note: Branches do not get separate accounts. If a branch is passed,
  /// this automatically resolves to its parent main shop account.
  void loginAsShop(Shop shop) {
    final target = shop.isBranch
        ? (_allShops.firstWhere((s) => s.id == shop.parentId, orElse: () => shop))
        : shop;
    _activeShop = target;
    _currentRole = AppRole.shopOwner;
    _isAuthenticated = true;
    notifyListeners();
  }

  /// Switch the active workspace to a branch of the currently logged-in main shop
  void switchToBranch(Shop branch) {
    _activeShop = branch;
    notifyListeners();
  }

  /// Switch the active workspace back to the main shop
  void switchToMainShop() {
    final main = currentMainShop;
    if (main != null) {
      _activeShop = main;
      notifyListeners();
    }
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

  /// Sign up a new main merchant shop account and immediately authenticate into it.
  /// (Branches are created subsequently from within the shop profile area).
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
      parentId: null, // Always a main shop on signup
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

  /// Create a new main shop account (backward compatibility)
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

  /// Create a branch under an existing main shop
  Future<Shop> createBranch({
    required int mainShopId,
    required String name,
    String location = '',
    String phone = '',
  }) async {
    final parent = _allShops.firstWhere(
      (s) => s.id == mainShopId,
      orElse: () => _activeShop ?? Shop(name: 'Main', ownerName: 'Owner'),
    );

    final newBranch = Shop(
      name: name,
      ownerName: parent.ownerName,
      phone: phone.trim().isNotEmpty ? phone.trim() : parent.phone,
      location: location.trim(),
      currency: parent.currency,
      parentId: mainShopId,
    );

    final id = await DatabaseHelper.instance.insertShop(newBranch);
    final created = newBranch.copyWith(id: id);

    await refreshShops();
    return created;
  }

  /// Update an existing shop's or branch's details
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

  /// Delete a branch
  Future<void> deleteBranch(int branchId) async {
    if (_activeShop?.id == branchId) {
      _activeShop = currentMainShop;
    }
    await DatabaseHelper.instance.deleteShop(branchId);
    await refreshShops();
    notifyListeners();
  }

  /// Delete a shop and its data permanently
  Future<void> deleteShop(int shopId) async {
    // If deleting a main shop, delete all its branches too
    final branches = getBranchesForShop(shopId);
    for (final b in branches) {
      if (b.id != null) await DatabaseHelper.instance.deleteShop(b.id!);
    }

    await DatabaseHelper.instance.deleteShop(shopId);

    if (_activeShop?.id == shopId || _activeShop?.parentId == shopId) {
      _activeShop = null;
      _currentRole = AppRole.admin;
    }

    await refreshShops();
    notifyListeners();
  }
}
