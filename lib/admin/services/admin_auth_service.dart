import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';

/// Authentication for the Administrator web portal, backed by Supabase Auth.
///
/// A user may enter the portal only if they are listed in the `admins` table
/// (see supabase/schema.sql). Sessions persist across page reloads.
///
/// Lives only in the admin web build and is never referenced by the shop app.
class AdminAuthService extends ChangeNotifier {
  static final AdminAuthService instance = AdminAuthService._internal();
  AdminAuthService._internal();

  bool _isAuthenticated = false;
  bool get isAuthenticated => _isAuthenticated;

  String? get email => SupabaseConfig.isReady ? SupabaseConfig.client.auth.currentUser?.email : null;

  StreamSubscription<AuthState>? _authSub;

  /// Restore a saved session (if it still belongs to an admin) and keep in
  /// sync with sign-outs / expired sessions.
  Future<void> init() async {
    if (!SupabaseConfig.isReady) return;
    final auth = SupabaseConfig.client.auth;

    if (auth.currentSession != null) {
      try {
        _isAuthenticated = await _isAdmin();
      } catch (_) {
        _isAuthenticated = false;
      }
      if (!_isAuthenticated) await auth.signOut();
    }

    _authSub ??= auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut && _isAuthenticated) {
        _isAuthenticated = false;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  Future<bool> _isAdmin() async {
    final result = await SupabaseConfig.client.rpc('is_admin');
    return result == true;
  }

  /// Sign in. Returns null on success, or an error message to show.
  Future<String?> login({required String email, required String password}) async {
    if (!SupabaseConfig.isReady) {
      return 'Online database is not configured. Run with --dart-define-from-file=supabase.json';
    }
    if (email.trim().isEmpty || password.isEmpty) {
      return 'Please enter your email and password';
    }

    final auth = SupabaseConfig.client.auth;
    try {
      await auth.signInWithPassword(email: email.trim(), password: password);
    } on AuthException catch (e) {
      return e.message;
    } catch (_) {
      return 'Could not reach the server. Check your internet connection.';
    }

    try {
      if (!await _isAdmin()) {
        await auth.signOut();
        return 'This account is not an administrator.';
      }
    } catch (_) {
      await auth.signOut();
      return 'Could not verify administrator access.';
    }

    _isAuthenticated = true;
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    _isAuthenticated = false;
    notifyListeners();
    if (SupabaseConfig.isReady) {
      try {
        await SupabaseConfig.client.auth.signOut();
      } catch (_) {}
    }
  }
}
