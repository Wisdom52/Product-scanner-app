import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/admin_auth_service.dart';
import '../../widgets/mfa_setup_dialog.dart';
import '../../../theme/app_colors.dart';

enum _Mode { signIn, invite, mfa, mfaSetup }

/// Administrator sign-in: password, then a 2FA code (admins without an
/// authenticator app add one first). Invited admins create their account
/// here too.
class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _codeController = TextEditingController();
  bool _obscure = true;
  String? _error;
  String? _info;
  bool _isLoading = false;
  late _Mode _mode;

  AdminAuthService get _auth => AdminAuthService.instance;

  @override
  void initState() {
    super.initState();
    // A session restored after reload may still need its 2FA code.
    _mode = _auth.needsMfa
        ? _Mode.mfa
        : _auth.needsMfaSetup
            ? _Mode.mfaSetup
            : _Mode.signIn;
    _info = _auth.signOutReason;
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _setMode(_Mode m) => setState(() {
        _mode = m;
        _error = null;
        _info = null;
      });

  Future<void> _submit() async {
    setState(() {
      _isLoading = true;
      _error = null;
      _info = null;
    });

    final LoginOutcome outcome;
    switch (_mode) {
      case _Mode.signIn:
        outcome = await _auth.login(email: _emailController.text, password: _passwordController.text);
      case _Mode.invite:
        outcome = await _auth.acceptInvite(email: _emailController.text, password: _passwordController.text);
      case _Mode.mfa:
        outcome = await _auth.verifyMfa(_codeController.text);
      case _Mode.mfaSetup:
        final added = await showDialog<bool>(
            context: context, barrierDismissible: false, builder: (_) => const MfaSetupDialog());
        outcome = added == true
            ? await _auth.completeMfaSetup()
            : const LoginOutcome(LoginStep.needsMfaSetup);
    }
    if (!mounted) return;

    setState(() {
      _isLoading = false;
      switch (outcome.step) {
        case LoginStep.done:
          break; // AdminRoot swaps in the workspace.
        case LoginStep.needsMfa:
          _mode = _Mode.mfa;
          _error = outcome.message;
          _codeController.clear();
        case LoginStep.needsMfaSetup:
          _mode = _Mode.mfaSetup;
          _error = outcome.message;
        case LoginStep.checkEmail:
          _mode = _Mode.signIn;
          _info = outcome.message;
        case LoginStep.failed:
          if (_mode == _Mode.mfa || _mode == _Mode.mfaSetup) _mode = _Mode.signIn;
          _error = outcome.message;
      }
    });
  }

  Future<void> _cancelMfa() async {
    await _auth.signOut();
    if (mounted) _setMode(_Mode.signIn);
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final form = SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: _buildForm(),
          ),
        ),
      ),
    );
    if (!wide) {
      return Scaffold(backgroundColor: AppColors.surfaceContainerLow, body: form);
    }
    return Scaffold(
      backgroundColor: AppColors.surfaceContainerLow,
      body: Row(
        children: [
          Expanded(flex: 5, child: _buildBrandPanel()),
          Expanded(flex: 4, child: form),
        ],
      ),
    );
  }

  Widget _buildForm() {
    final (title, subtitle) = switch (_mode) {
      _Mode.signIn => ('Sign in', 'Use your administrator account to manage the master catalog.'),
      _Mode.invite => ('Accept your invitation', 'Create the account for the email address you were invited with.'),
      _Mode.mfa => ('Two-factor verification', 'Enter the 6-digit code from your authenticator app.'),
      _Mode.mfaSetup => ('Set up two-factor sign-in',
          'Every administrator needs an authenticator app (Google Authenticator, Microsoft Authenticator, '
              '1Password…). Add one now to continue.'),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64, height: 64,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.borderDefault),
            ),
            child: Icon(
              _mode == _Mode.mfa || _mode == _Mode.mfaSetup
                  ? Icons.verified_user_rounded
                  : Icons.admin_panel_settings_rounded,
              color: AppColors.emeraldPrimary, size: 32,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.5)),
        const SizedBox(height: 6),
        Text(subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4)),
        const SizedBox(height: 28),
        Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderDefault),
          ),
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mode == _Mode.mfa)
                  ..._mfaFields()
                else if (_mode == _Mode.mfaSetup)
                  Text(
                    'Signed in as ${_auth.email ?? ''}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                  )
                else
                  ..._passwordFields(),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  _notice(_error!, error: true),
                ],
                if (_info != null) ...[
                  const SizedBox(height: 14),
                  _notice(_info!),
                ],
                const SizedBox(height: 20),
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: _isLoading ? null : _submit,
                    child: _isLoading
                        ? const SizedBox(
                            width: 20, height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          )
                        : Text(switch (_mode) {
                            _Mode.signIn => 'Sign In',
                            _Mode.invite => 'Create Account',
                            _Mode.mfa => 'Verify',
                            _Mode.mfaSetup => 'Add Authenticator App',
                          }),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        switch (_mode) {
          _Mode.signIn => TextButton(
              onPressed: () => _setMode(_Mode.invite),
              child: const Text('Invited to join? Create your account'),
            ),
          _Mode.invite => TextButton(
              onPressed: () => _setMode(_Mode.signIn),
              child: const Text('Already have an account? Sign in'),
            ),
          _Mode.mfa || _Mode.mfaSetup => TextButton(
              onPressed: _isLoading ? null : _cancelMfa,
              child: const Text('Use a different account'),
            ),
        },
      ],
    );
  }

  List<Widget> _passwordFields() => [
        _label('Email'),
        TextField(
          controller: _emailController,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: 'admin@example.com',
            prefixIcon: Icon(Icons.alternate_email_rounded, size: 20),
          ),
        ),
        const SizedBox(height: 16),
        _label(_mode == _Mode.invite ? 'Choose a password' : 'Password'),
        TextField(
          controller: _passwordController,
          obscureText: _obscure,
          autofillHints: [_mode == _Mode.invite ? AutofillHints.newPassword : AutofillHints.password],
          onSubmitted: (_) => _submit(),
          decoration: InputDecoration(
            hintText: _mode == _Mode.invite ? 'At least 12 characters' : 'Enter your password',
            prefixIcon: const Icon(Icons.lock_rounded, size: 20),
            suffixIcon: IconButton(
              tooltip: _obscure ? 'Show password' : 'Hide password',
              icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
      ];

  List<Widget> _mfaFields() => [
        _label('Authentication code'),
        TextField(
          controller: _codeController,
          autofocus: true,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.oneTimeCode],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, letterSpacing: 8),
          onSubmitted: (_) => _submit(),
          decoration: const InputDecoration(hintText: '000000'),
        ),
        const SizedBox(height: 8),
        Text(
          'Signed in as ${_auth.email ?? ''}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
        ),
      ];

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
      );

  Widget _notice(String text, {bool error = false}) {
    final fg = error ? AppColors.error : AppColors.emeraldPrimary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: error ? AppColors.errorBg : AppColors.shopBg,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(error ? Icons.error_outline_rounded : Icons.info_outline_rounded, color: fg, size: 16),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: fg))),
        ],
      ),
    );
  }

  Widget _buildBrandPanel() {
    Widget feature(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 22),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Colors.white12),
                ),
                child: Icon(icon, color: AppColors.mintAccent, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white)),
                    const SizedBox(height: 3),
                    Text(text, style: const TextStyle(fontSize: 13, color: Colors.white60, height: 1.45)),
                  ],
                ),
              ),
            ],
          ),
        );

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.slateCharcoal, Color(0xFF0B3B37)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 64, vertical: 48),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.emeraldPrimary, AppColors.mintAccent],
                    begin: Alignment.topLeft, end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
              ),
              const SizedBox(width: 12),
              const Text('StockPulse',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Colors.white, letterSpacing: -0.3)),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text('ADMIN',
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.mintAccent, letterSpacing: 1)),
              ),
            ],
          ),
          const Spacer(),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'One master catalog\nfor every shop.',
                  style: TextStyle(
                    fontSize: 40, fontWeight: FontWeight.w800,
                    color: Colors.white, letterSpacing: -1.2, height: 1.15,
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Manage the shared FMCG product database that powers barcode lookups in every StockPulse shop.',
                  style: TextStyle(fontSize: 15, color: Colors.white70, height: 1.55),
                ),
                const SizedBox(height: 40),
                feature(Icons.inbox_rounded, 'Live product requests',
                    'Review and approve products shops could not find, as they arrive.'),
                feature(Icons.inventory_2_rounded, 'Single source of truth',
                    'Curate names, brands, categories and pack sizes once, for everyone.'),
                feature(Icons.privacy_tip_outlined, 'Private by design',
                    'Shop sales, stock and finances never leave the shop\'s own device.'),
              ],
            ),
          ),
          const Spacer(),
          const Text('Role-based access · Two-factor sign-in · Every change audited',
              style: TextStyle(fontSize: 12, color: Colors.white38)),
        ],
      ),
    );
  }
}
