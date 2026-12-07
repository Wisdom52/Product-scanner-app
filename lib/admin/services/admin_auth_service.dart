import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../config/supabase_config.dart';

/// Administrator roles (see supabase/schema.sql).
enum AdminRole {
  superAdmin('super_admin', 'Super Admin',
      'Everything, including the team, security settings and the audit log.'),
  catalogEditor('catalog_editor', 'Catalog Editor',
      'Edit the catalog, categories and brands, and review product requests.'),
  support('support', 'Support',
      'Manage shop accounts, plans and support notes. Read-only catalog.'),
  viewer('viewer', 'Viewer', 'Read-only access to every page.');

  final String value;
  final String label;
  final String description;
  const AdminRole(this.value, this.label, this.description);

  static AdminRole? fromValue(String? v) {
    for (final r in values) {
      if (r.value == v) return r;
    }
    return null;
  }
}

enum LoginStep { done, needsMfa, needsMfaSetup, failed, checkEmail }

class LoginOutcome {
  final LoginStep step;
  final String? message;
  const LoginOutcome(this.step, [this.message]);
}

/// Authentication for the Administrator web portal, backed by Supabase Auth.
///
/// A user may enter the portal only if they are listed in the `admins` table.
/// Two-factor authentication is required: after their password, admins enter
/// a code from their authenticator app (and set one up on their first
/// sign-in). The database grants nothing to a session without a verified
/// code. Sessions persist across reloads, but not past [idleLimit] without use.
class AdminAuthService extends ChangeNotifier {
  static final AdminAuthService instance = AdminAuthService._internal();
  AdminAuthService._internal();

  bool _isAuthenticated = false;
  bool get isAuthenticated => _isAuthenticated;

  AdminRole? _role;
  AdminRole? get role => _role;

  String? _email;
  String? get email => _email ?? _auth?.currentUser?.email;

  String? get userId => _auth?.currentUser?.id;

  /// Set while the password was accepted but a 2FA code is still required.
  String? _mfaFactorId;
  bool get needsMfa => _mfaFactorId != null;

  /// Set while the password was accepted but the admin has no authenticator
  /// app yet and must add one before entering.
  bool _mfaSetupRequired = false;
  bool get needsMfaSetup => _mfaSetupRequired;

  /// Signed out after this long without mouse or keyboard use, including
  /// when the portal is reopened later.
  static const idleLimit = Duration(minutes: 30);
  static const _kLastActive = 'admin_last_active';
  DateTime _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);

  /// Record activity (called by the workspace on input; saved at most every
  /// 30 seconds).
  void touch() {
    final now = DateTime.now();
    if (now.difference(_lastSaved) < const Duration(seconds: 30)) return;
    _lastSaved = now;
    SharedPreferences.getInstance()
        .then((p) => p.setInt(_kLastActive, now.millisecondsSinceEpoch))
        .catchError((_) => false);
  }

  /// Why the admin was signed out (e.g. inactivity), shown on the login page.
  String? signOutReason;

  bool get isSuperAdmin => _role == AdminRole.superAdmin;
  bool get canEditCatalog => _role == AdminRole.superAdmin || _role == AdminRole.catalogEditor;
  bool get canManageShops => _role == AdminRole.superAdmin || _role == AdminRole.support;

  GoTrueClient? get _auth => SupabaseConfig.isReady ? SupabaseConfig.client.auth : null;

  StreamSubscription<AuthState>? _authSub;

  /// Restore a saved session (if it still belongs to an admin) and keep in
  /// sync with sign-outs / expired sessions.
  Future<void> init() async {
    final auth = _auth;
    if (auth == null) return;

    if (auth.currentSession != null) {
      // The portal was closed without signing out: the session may only be
      // reused within the idle limit.
      try {
        final prefs = await SharedPreferences.getInstance();
        final last = prefs.getInt(_kLastActive);
        if (last == null ||
            DateTime.now().difference(DateTime.fromMillisecondsSinceEpoch(last)) >= idleLimit) {
          await signOut(reason: 'You were signed out after ${idleLimit.inMinutes} minutes of inactivity.');
        }
      } catch (_) {}
    }

    if (auth.currentSession != null) {
      try {
        final outcome = await _afterPassword(logSignIn: false);
        if (outcome.step == LoginStep.failed) await auth.signOut();
      } catch (_) {
        _clear();
      }
    }

    _authSub ??= auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.signedOut && (_isAuthenticated || needsMfa || needsMfaSetup)) {
        _clear();
        notifyListeners();
      }
    });
    notifyListeners();
  }

  void _clear() {
    _isAuthenticated = false;
    _role = null;
    _email = null;
    _mfaFactorId = null;
    _mfaSetupRequired = false;
  }

  /// Sign in with email and password.
  Future<LoginOutcome> login({required String email, required String password}) async {
    final auth = _auth;
    if (auth == null) {
      return const LoginOutcome(LoginStep.failed,
          'Online database is not configured. Run with --dart-define-from-file=supabase.json');
    }
    if (email.trim().isEmpty || password.isEmpty) {
      return const LoginOutcome(LoginStep.failed, 'Please enter your email and password');
    }
    signOutReason = null;

    try {
      await auth.signInWithPassword(email: email.trim(), password: password);
    } on AuthException catch (e) {
      return LoginOutcome(LoginStep.failed, e.message);
    } catch (_) {
      return const LoginOutcome(LoginStep.failed, 'Could not reach the server. Check your internet connection.');
    }

    try {
      final outcome = await _afterPassword(logSignIn: true);
      if (outcome.step == LoginStep.failed) await auth.signOut();
      return outcome;
    } catch (_) {
      await auth.signOut();
      _clear();
      return const LoginOutcome(LoginStep.failed, 'Could not verify administrator access.');
    }
  }

  /// Create an account for an invited administrator.
  Future<LoginOutcome> acceptInvite({required String email, required String password}) async {
    final auth = _auth;
    if (auth == null) {
      return const LoginOutcome(LoginStep.failed, 'Online database is not configured.');
    }
    if (password.length < 12) {
      return const LoginOutcome(LoginStep.failed, 'Choose a password of at least 12 characters.');
    }
    try {
      final res = await auth.signUp(
        email: email.trim(),
        password: password,
        emailRedirectTo: kIsWeb ? Uri.base.origin : null,
      );
      if (res.session == null) {
        return const LoginOutcome(LoginStep.checkEmail,
            'Account created. Open the confirmation link we emailed you, then sign in here.');
      }
      final outcome = await _afterPassword(logSignIn: true);
      if (outcome.step == LoginStep.failed) await auth.signOut();
      return outcome;
    } on AuthException catch (e) {
      return LoginOutcome(LoginStep.failed, e.message);
    } catch (_) {
      return const LoginOutcome(LoginStep.failed, 'Could not reach the server.');
    }
  }

  /// After the password is accepted: claim any invitation, require the 2FA
  /// code if the user enabled it, then load the admin profile.
  Future<LoginOutcome> _afterPassword({required bool logSignIn}) async {
    final auth = _auth!;
    try {
      await SupabaseConfig.client.rpc('claim_admin_invite');
    } catch (_) {
      // Older database without invitations, or no invitation: ignore.
    }

    final aal = auth.mfa.getAuthenticatorAssuranceLevel();
    if (aal.nextLevel == AuthenticatorAssuranceLevels.aal2 &&
        aal.currentLevel != AuthenticatorAssuranceLevels.aal2) {
      final factors = (auth.currentUser?.factors ?? const <Factor>[])
          .where((f) => f.factorType == FactorType.totp && f.status == FactorStatus.verified)
          .toList();
      if (factors.isNotEmpty) {
        _mfaFactorId = factors.first.id;
        _isAuthenticated = false;
        notifyListeners();
        return const LoginOutcome(LoginStep.needsMfa);
      }
    }
    if (auth.mfa.getAuthenticatorAssuranceLevel().currentLevel != AuthenticatorAssuranceLevels.aal2) {
      // No authenticator app yet: administrators must add one first.
      final pending = await SupabaseConfig.client.rpc('admin_pending_role');
      if (AdminRole.fromValue(pending as String?) == null) {
        _clear();
        return const LoginOutcome(LoginStep.failed, 'This account is not an administrator.');
      }
      _mfaSetupRequired = true;
      _isAuthenticated = false;
      notifyListeners();
      return const LoginOutcome(LoginStep.needsMfaSetup);
    }
    return _loadProfile(logSignIn: logSignIn);
  }

  /// The admin added their authenticator app during sign-in: enter.
  Future<LoginOutcome> completeMfaSetup() async {
    try {
      final outcome = await _loadProfile(logSignIn: true);
      if (outcome.step == LoginStep.failed) await _auth?.signOut();
      return outcome;
    } catch (_) {
      await _auth?.signOut();
      _clear();
      return const LoginOutcome(LoginStep.failed, 'Could not verify administrator access.');
    }
  }

  Future<LoginOutcome> _loadProfile({required bool logSignIn}) async {
    final me = await SupabaseConfig.client.rpc('admin_me');
    final role = me is Map ? AdminRole.fromValue(me['role'] as String?) : null;
    if (role == null) {
      _clear();
      return const LoginOutcome(LoginStep.failed, 'This account is not an administrator.');
    }
    _role = role;
    _email = (me as Map)['email'] as String?;
    _mfaFactorId = null;
    _mfaSetupRequired = false;
    _isAuthenticated = true;
    _lastSaved = DateTime.fromMillisecondsSinceEpoch(0);
    touch();
    notifyListeners();
    if (logSignIn) unawaited(logAction('auth.sign_in', 'admin', entityId: userId, summary: _email));
    return const LoginOutcome(LoginStep.done);
  }

  /// Second step of sign-in: the 6-digit code from the authenticator app.
  Future<LoginOutcome> verifyMfa(String code) async {
    final auth = _auth;
    final factorId = _mfaFactorId;
    if (auth == null || factorId == null) {
      return const LoginOutcome(LoginStep.failed, 'Sign in again.');
    }
    try {
      await auth.mfa.challengeAndVerify(factorId: factorId, code: code.trim());
    } on AuthException catch (e) {
      return LoginOutcome(LoginStep.needsMfa, e.message);
    } catch (_) {
      return const LoginOutcome(LoginStep.needsMfa, 'Could not verify the code. Try again.');
    }
    try {
      final outcome = await _loadProfile(logSignIn: true);
      if (outcome.step == LoginStep.failed) await auth.signOut();
      return outcome;
    } catch (_) {
      await auth.signOut();
      _clear();
      return const LoginOutcome(LoginStep.failed, 'Could not verify administrator access.');
    }
  }

  Future<void> signOut({String? reason}) async {
    signOutReason = reason;
    _clear();
    notifyListeners();
    final auth = _auth;
    if (auth != null) {
      try {
        await auth.signOut();
      } catch (_) {}
    }
  }

  // ── Own two-factor authentication ─────────────────────────────────────────

  /// Verified authenticator apps of the signed-in admin.
  Future<List<Factor>> verifiedFactors() async {
    final res = await _auth!.mfa.listFactors();
    return res.totp;
  }

  /// Start adding an authenticator app. Returns the secret and QR data.
  Future<AuthMFAEnrollResponse> startMfaEnrollment() async {
    final auth = _auth!;
    // Remove abandoned, unverified attempts first.
    for (final f in auth.currentUser?.factors ?? const <Factor>[]) {
      if (f.status != FactorStatus.verified) {
        try {
          await auth.mfa.unenroll(f.id);
        } catch (_) {}
      }
    }
    return auth.mfa.enroll(
      factorType: FactorType.totp,
      issuer: 'StockPulse Admin',
      friendlyName: 'Authenticator ${DateTime.now().millisecondsSinceEpoch}',
    );
  }

  /// Finish adding an authenticator app with the first code it shows.
  Future<void> confirmMfaEnrollment(String factorId, String code) async {
    await _auth!.mfa.challengeAndVerify(factorId: factorId, code: code.trim());
    unawaited(logAction('auth.mfa_enabled', 'admin', entityId: userId, summary: email));
  }

  /// Remove an authenticator app. The last one can't be removed: two-factor
  /// authentication is required.
  Future<void> removeMfaFactor(String factorId) async {
    final factors = await verifiedFactors();
    if (factors.where((f) => f.status == FactorStatus.verified && f.id != factorId).isEmpty) {
      throw Exception('Two-factor authentication is required. Add another authenticator app first.');
    }
    await _auth!.mfa.unenroll(factorId);
    unawaited(logAction('auth.mfa_disabled', 'admin', entityId: userId, summary: email));
  }

  // ── Audit ─────────────────────────────────────────────────────────────────

  /// Record an action that happens outside the database (sign-in, exports,
  /// imports). Best effort.
  Future<void> logAction(
    String action,
    String entityType, {
    String? entityId,
    String? summary,
    Map<String, dynamic>? details,
  }) async {
    if (!SupabaseConfig.isReady) return;
    try {
      await SupabaseConfig.client.rpc('log_admin_action', params: {
        'p_action': action,
        'p_entity_type': entityType,
        'p_entity_id': entityId,
        'p_summary': summary,
        'p_details': details,
      });
    } catch (e) {
      debugPrint('Audit log skipped: $e');
    }
  }
}
