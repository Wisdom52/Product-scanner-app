import 'package:flutter/material.dart';
import '../../services/password_policy.dart';
import '../../services/shop_auth_service.dart';
import 'auth_widgets.dart';
import 'shop_login_screen.dart';

/// Register a Duka — opens a new shop account on the StockPulse server. The
/// phone number and password become the owner's login.
class ShopRegisterScreen extends StatefulWidget {
  const ShopRegisterScreen({super.key});

  @override
  State<ShopRegisterScreen> createState() => _ShopRegisterScreenState();
}

class _ShopRegisterScreenState extends State<ShopRegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _shopNameController = TextEditingController();
  final _ownerController = TextEditingController();
  final _locationController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();

  static const _currencies = ['KES', 'UGX', 'TZS', 'RWF', 'USD', 'EUR', 'GBP'];
  String _currency = 'KES';
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    for (final c in [
      _shopNameController,
      _ownerController,
      _locationController,
      _phoneController,
      _passwordController,
      _confirmController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _register() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final error = await ShopAuthService.instance.signUp(
      phone: kenyanPhoneE164(_phoneController.text),
      password: _passwordController.text,
      shopName: _shopNameController.text,
      ownerName: _ownerController.text,
      location: _locationController.text,
      currency: _currency,
    );
    if (!mounted) return;
    if (error != null) {
      setState(() {
        _isLoading = false;
        _errorMessage = error;
      });
      return;
    }
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  String? _required(String? v, String message) => (v == null || v.trim().isEmpty) ? message : null;

  @override
  Widget build(BuildContext context) {
    return AuthPage(
      title: 'Register your Duka',
      subtitle: 'Create your shop account. You will log in with your phone number and password.',
      footer: AuthFooterLink(
        prompt: 'Already registered?',
        action: 'Log in',
        onTap: () => Navigator.of(context)
            .pushReplacement(MaterialPageRoute(builder: (_) => const ShopLoginScreen())),
      ),
      children: [
        if (_errorMessage != null) AuthErrorBanner(_errorMessage!),
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AuthLabel('Shop name'),
                AuthTextField(
                  controller: _shopNameController,
                  hint: 'e.g. Sunrise Mini Mart',
                  icon: Icons.storefront_outlined,
                  validator: (v) => _required(v, 'Enter your shop name'),
                ),
                const SizedBox(height: 14),
                const AuthLabel('Owner name'),
                AuthTextField(
                  controller: _ownerController,
                  hint: 'Your full name',
                  icon: Icons.person_outline_rounded,
                  autofillHints: const [AutofillHints.name],
                  validator: (v) => _required(v, 'Enter the owner\'s name'),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AuthLabel('Location / town'),
                          AuthTextField(
                            controller: _locationController,
                            hint: 'e.g. Westlands',
                            icon: Icons.location_on_outlined,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AuthLabel('Currency'),
                          DropdownButtonFormField<String>(
                            initialValue: _currency,
                            items: [for (final c in _currencies) DropdownMenuItem(value: c, child: Text(c))],
                            onChanged: (v) => setState(() => _currency = v ?? 'KES'),
                            decoration: InputDecoration(
                              filled: true,
                              fillColor: Colors.white,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 22),
                const Text('Your login',
                    style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF0F172A))),
                const SizedBox(height: 12),
                const AuthLabel('Phone number'),
                PhoneField(controller: _phoneController),
                const SizedBox(height: 14),
                const AuthLabel('Password'),
                PasswordField(
                  controller: _passwordController,
                  hint: 'At least ${PasswordPolicy.minLength} characters, letters and numbers',
                  isNewPassword: true,
                  action: TextInputAction.next,
                  validator: (v) => PasswordPolicy.validate(
                    v,
                    phone: kenyanPhoneE164(_phoneController.text),
                    shopName: _shopNameController.text,
                  ),
                ),
                PasswordStrengthChecklist(
                  password: _passwordController,
                  phone: _phoneController,
                  shopName: _shopNameController,
                ),
                const SizedBox(height: 14),
                const AuthLabel('Confirm password'),
                PasswordField(
                  controller: _confirmController,
                  hint: 'Type the password again',
                  isNewPassword: true,
                  onSubmitted: _register,
                  validator: (v) => v != _passwordController.text ? 'Passwords don\'t match' : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 22),
        AuthPrimaryButton(label: 'Create My Duka', loading: _isLoading, onPressed: _register),
      ],
    );
  }
}
