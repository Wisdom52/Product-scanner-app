import 'package:flutter/material.dart';
import '../../services/shop_auth_service.dart';
import 'auth_widgets.dart';
import 'shop_register_screen.dart';

/// Duka Login — the owner signs in with their phone number and password,
/// checked by the StockPulse server (Supabase). After the first sign-in the
/// shop also opens offline on this phone.
class ShopLoginScreen extends StatefulWidget {
  const ShopLoginScreen({super.key});

  @override
  State<ShopLoginScreen> createState() => _ShopLoginScreenState();
}

class _ShopLoginScreenState extends State<ShopLoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _keepLoggedIn = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    // e.g. "Your session has ended" after a password change elsewhere.
    _errorMessage = ShopAuthService.instance.signedOutReason;
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final error = await ShopAuthService.instance.signIn(
      phone: kenyanPhoneE164(_phoneController.text),
      password: _passwordController.text,
      keepSignedIn: _keepLoggedIn,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _isLoading = false;
        _errorMessage = error;
      });
      return;
    }
    // Signed in: the root navigator now shows the shop.
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _forgotPassword() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forgot your password?'),
        content: const Text(
          'For your security, passwords can only be reset by StockPulse support.\n\n'
          'Contact support from the phone number registered to your Duka. Once they have '
          'confirmed it\'s you, they will set a temporary password that you can change after '
          'logging in (Account → Change password).',
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK'))],
      ),
    );
  }

  void _openRegister() {
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const ShopRegisterScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Duka Login',
      subtitle: 'Log in with the phone number and password you registered with.',
      footer: AuthFooterLink(prompt: 'New retailer?', action: 'Register your Duka', onTap: _openRegister),
      children: [
        if (_errorMessage != null) AuthErrorBanner(_errorMessage!),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AuthLabel('Phone number'),
                PhoneField(controller: _phoneController),
                const SizedBox(height: 16),
                const AuthLabel('Password'),
                PasswordField(
                  controller: _passwordController,
                  validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
                  onSubmitted: _login,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Checkbox(
              value: _keepLoggedIn,
              activeColor: kAuthTeal,
              visualDensity: VisualDensity.compact,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              onChanged: (v) => setState(() => _keepLoggedIn = v ?? true),
            ),
            GestureDetector(
              onTap: () => setState(() => _keepLoggedIn = !_keepLoggedIn),
              child: const Text('Keep me logged in',
                  style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: Color(0xFF475569))),
            ),
            const Spacer(),
            TextButton(
              onPressed: _forgotPassword,
              child: const Text('Forgot password?',
                  style: TextStyle(fontFamily: 'Plus Jakarta Sans', fontSize: 12, color: Color(0xFF64748B))),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AuthPrimaryButton(label: 'Enter My Duka', loading: _isLoading, onPressed: _login),
      ],
    );
  }
}
