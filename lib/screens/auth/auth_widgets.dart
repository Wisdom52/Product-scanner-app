import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/password_policy.dart';
import '../../theme/app_colors.dart';

// Shared building blocks for the Duka login and registration screens.

const _font = 'Plus Jakarta Sans';
const kAuthTeal = Color(0xFF0F766E);

/// Small uppercase field label.
class AuthLabel extends StatelessWidget {
  final String text;
  const AuthLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.56,
            color: Color(0xFF475569),
          ),
        ),
      );
}

InputDecoration _decoration({String? hint, Widget? prefix, Widget? suffix}) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontFamily: _font, fontSize: 13, color: Color(0xFF94A3B8)),
      prefixIcon: prefix,
      suffixIcon: suffix,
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
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: kAuthTeal, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.error, width: 1.5),
      ),
    );

const _inputStyle = TextStyle(
  fontFamily: _font,
  fontSize: 13,
  fontWeight: FontWeight.w600,
  color: Color(0xFF1E293B),
);

/// Digits of a phone number as typed (spaces, dashes and + ignored).
String phoneDigits(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');

/// Kenyan mobile number as +2547XXXXXXXX, whichever way it was typed after
/// the +254 prefix (712…, 0712…, 254712…).
String kenyanPhoneE164(String input) {
  var d = phoneDigits(input);
  if (d.startsWith('254')) d = d.substring(3);
  if (d.startsWith('0')) d = d.substring(1);
  return '+254$d';
}

/// Validates a Kenyan mobile number typed after the +254 prefix
/// (7XX XXX XXX, 1XX XXX XXX, or with a leading 0 / 254).
String? validateKenyanPhone(String? v) {
  var d = phoneDigits(v ?? '');
  if (d.isEmpty) return 'Enter your phone number';
  if (d.startsWith('254')) d = d.substring(3);
  if (d.startsWith('0')) d = d.substring(1);
  if (d.length != 9 || !(d.startsWith('7') || d.startsWith('1'))) {
    return 'Enter a valid number, e.g. 712 345 678';
  }
  return null;
}

/// Text field in the auth screens' style.
class AuthTextField extends StatelessWidget {
  final TextEditingController controller;
  final String? hint;
  final IconData? icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final TextInputAction? action;
  final TextCapitalization capitalization;
  final Iterable<String>? autofillHints;

  const AuthTextField({
    super.key,
    required this.controller,
    this.hint,
    this.icon,
    this.validator,
    this.keyboardType,
    this.action = TextInputAction.next,
    this.capitalization = TextCapitalization.words,
    this.autofillHints,
  });

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        validator: validator,
        keyboardType: keyboardType,
        textInputAction: action,
        textCapitalization: capitalization,
        autofillHints: autofillHints,
        style: _inputStyle,
        decoration: _decoration(
          hint: hint,
          prefix: icon == null ? null : Icon(icon, size: 18, color: const Color(0xFF94A3B8)),
        ),
      );
}

/// Kenyan phone number with a fixed +254 prefix.
class PhoneField extends StatelessWidget {
  final TextEditingController controller;
  final TextInputAction action;
  const PhoneField({super.key, required this.controller, this.action = TextInputAction.next});

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: controller,
        keyboardType: TextInputType.phone,
        textInputAction: action,
        autofillHints: const [AutofillHints.telephoneNumberNational],
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9 +]')),
          LengthLimitingTextInputFormatter(16),
        ],
        validator: validateKenyanPhone,
        style: _inputStyle,
        decoration: _decoration(
          hint: '7XX XXX XXX',
          prefix: Container(
            margin: const EdgeInsets.only(right: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: const BoxDecoration(
              color: Color(0xFFF1F5F9),
              borderRadius: BorderRadius.only(topLeft: Radius.circular(12), bottomLeft: Radius.circular(12)),
              border: Border(right: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('🇰🇪', style: TextStyle(fontSize: 14)),
                SizedBox(width: 4),
                Text('+254',
                    style: TextStyle(
                        fontFamily: _font, fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF475569))),
              ],
            ),
          ),
        ),
      );
}

/// Password field with a show/hide toggle.
class PasswordField extends StatefulWidget {
  final TextEditingController controller;
  final String hint;
  final String? Function(String?)? validator;
  final TextInputAction action;
  final VoidCallback? onSubmitted;
  final bool isNewPassword;

  const PasswordField({
    super.key,
    required this.controller,
    this.hint = 'Enter your password',
    this.validator,
    this.action = TextInputAction.done,
    this.onSubmitted,
    this.isNewPassword = false,
  });

  @override
  State<PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<PasswordField> {
  bool _obscure = true;

  @override
  Widget build(BuildContext context) => TextFormField(
        controller: widget.controller,
        obscureText: _obscure,
        validator: widget.validator,
        textInputAction: widget.action,
        autofillHints: [widget.isNewPassword ? AutofillHints.newPassword : AutofillHints.password],
        onFieldSubmitted: widget.onSubmitted == null ? null : (_) => widget.onSubmitted!(),
        style: _inputStyle,
        decoration: _decoration(
          hint: widget.hint,
          prefix: const Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFF94A3B8)),
          suffix: IconButton(
            tooltip: _obscure ? 'Show password' : 'Hide password',
            icon: Icon(_obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                size: 18, color: const Color(0xFF94A3B8)),
            onPressed: () => setState(() => _obscure = !_obscure),
          ),
        ),
      );
}

/// Red message box shown above a form.
class AuthErrorBanner extends StatelessWidget {
  final String message;
  const AuthErrorBanner(this.message, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: AppColors.errorBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            const Icon(Icons.info_outline_rounded, color: AppColors.error, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(message,
                  style: const TextStyle(
                      fontFamily: _font, fontSize: 12, color: AppColors.error, fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );
}

/// Full-width teal action button with a loading state.
class AuthPrimaryButton extends StatelessWidget {
  final String label;
  final bool loading;
  final VoidCallback onPressed;
  const AuthPrimaryButton({super.key, required this.label, required this.loading, required this.onPressed});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 50,
        child: ElevatedButton(
          onPressed: loading ? null : onPressed,
          style: ElevatedButton.styleFrom(
            backgroundColor: kAuthTeal,
            foregroundColor: Colors.white,
            disabledBackgroundColor: kAuthTeal.withValues(alpha: 0.6),
            elevation: 4,
            shadowColor: kAuthTeal.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          child: loading
              ? const SizedBox(
                  width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(label, style: const TextStyle(fontFamily: _font, fontSize: 13, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward_rounded, size: 18),
                  ],
                ),
        ),
      );
}

/// Page scaffold shared by the auth screens: back button, title, subtitle,
/// scrollable body (so the keyboard never causes an overflow).
class AuthPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;
  final Widget? footer;
  const AuthPage({super.key, required this.title, required this.subtitle, required this.children, this.footer});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF8F9FC),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Color(0xFF475569)),
            onPressed: () => Navigator.pop(context),
          ),
          titleSpacing: 0,
          title: const Text('Back',
              style: TextStyle(fontFamily: _font, fontSize: 14, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 0),
                    sliver: SliverList(
                      delegate: SliverChildListDelegate([
                        Text(title,
                            style: const TextStyle(
                                fontFamily: _font,
                                fontSize: 26,
                                fontWeight: FontWeight.w900,
                                color: Color(0xFF0F172A),
                                letterSpacing: -0.5)),
                        const SizedBox(height: 4),
                        Text(subtitle,
                            style: const TextStyle(fontFamily: _font, fontSize: 12, color: Color(0xFF64748B))),
                        const SizedBox(height: 20),
                        ...children,
                      ]),
                    ),
                  ),
                  if (footer != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                        child: Align(alignment: Alignment.bottomCenter, child: footer),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
}

/// "New retailer? Register your Duka" style footer link.
class AuthFooterLink extends StatelessWidget {
  final String prompt;
  final String action;
  final VoidCallback onTap;
  const AuthFooterLink({super.key, required this.prompt, required this.action, required this.onTap});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.only(top: 16),
        decoration: const BoxDecoration(border: Border(top: BorderSide(color: Color(0xFFE2E8F0)))),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('$prompt ', style: const TextStyle(fontFamily: _font, fontSize: 12, color: Color(0xFF475569))),
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(action,
                    style: const TextStyle(
                        fontFamily: _font, fontSize: 12, fontWeight: FontWeight.w800, color: kAuthTeal)),
              ),
            ),
          ],
        ),
      );
}

/// Live password feedback under a new-password field: a strength bar and the
/// rules from [PasswordPolicy] ticked off as they are met.
class PasswordStrengthChecklist extends StatelessWidget {
  final TextEditingController password;
  final TextEditingController? phone;
  final TextEditingController? shopName;
  const PasswordStrengthChecklist({super.key, required this.password, this.phone, this.shopName});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([password, if (phone != null) phone!, if (shopName != null) shopName!]),
      builder: (context, _) {
        final pw = password.text;
        final tel = phone == null ? '' : kenyanPhoneE164(phone!.text);
        final name = shopName?.text ?? '';
        final strength = PasswordPolicy.strength(pw);
        const labels = ['', 'Weak', 'Fair', 'Good', 'Strong'];
        const colors = [Color(0xFFE2E8F0), AppColors.error, Color(0xFFD97706), Color(0xFF0D9488), kAuthTeal];
        final problems = PasswordPolicy.problems(pw, phone: tel, shopName: name);

        Widget rule(String text, bool ok) => Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  Icon(ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                      size: 14, color: ok ? kAuthTeal : const Color(0xFF94A3B8)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(text,
                        style: TextStyle(
                            fontFamily: _font,
                            fontSize: 11.5,
                            color: ok ? const Color(0xFF334155) : const Color(0xFF64748B))),
                  ),
                ],
              ),
            );

        return Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  for (var i = 1; i <= 4; i++) ...[
                    if (i > 1) const SizedBox(width: 4),
                    Expanded(
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        height: 4,
                        decoration: BoxDecoration(
                          color: strength >= i ? colors[strength] : const Color(0xFFE2E8F0),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 48,
                    child: Text(labels[strength],
                        textAlign: TextAlign.right,
                        style: TextStyle(
                            fontFamily: _font, fontSize: 11, fontWeight: FontWeight.w700, color: colors[strength])),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              rule('At least ${PasswordPolicy.minLength} characters', pw.length >= PasswordPolicy.minLength),
              rule('Letters and numbers',
                  RegExp(r'[A-Za-z]').hasMatch(pw) && RegExp(r'[0-9]').hasMatch(pw)),
              rule('Not a common password', pw.isNotEmpty && !PasswordPolicy.commonPasswords.contains(pw.toLowerCase())),
              rule('Not your phone number or shop name',
                  pw.isNotEmpty && !problems.any((p) => p.contains('phone') || p.contains('shop name'))),
            ],
          ),
        );
      },
    );
  }
}
