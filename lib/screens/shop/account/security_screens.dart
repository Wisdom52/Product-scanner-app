import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../services/app_lock_service.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/shop_auth_service.dart';
import '../../../theme/app_colors.dart';
import 'shop_dialogs.dart';

/// Full-screen layout shared by the PIN and password screens.
class _SecurityPage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final List<Widget> children;
  const _SecurityPage({required this.icon, required this.title, required this.message, required this.children});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(icon, size: 48, color: AppColors.emeraldPrimary),
                  const SizedBox(height: 16),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                  const SizedBox(height: 8),
                  Text(message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14, color: AppColors.textSecondary, height: 1.4)),
                  const SizedBox(height: 24),
                  ...children,
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

InputDecoration _pinDecoration(String label) => InputDecoration(
      labelText: label,
      counterText: '',
      prefixIcon: const Icon(Icons.pin_outlined, size: 20),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );

/// Asked for when the app opens, and after it was in the background for a
/// while, when the shop stays signed in on the phone.
class PinLockScreen extends StatefulWidget {
  const PinLockScreen({super.key});

  @override
  State<PinLockScreen> createState() => _PinLockScreenState();
}

class _PinLockScreenState extends State<PinLockScreen> {
  final _pin = TextEditingController();
  bool _checking = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  Future<void> _unlock() async {
    if (_pin.text.isEmpty || _checking) return;
    setState(() {
      _checking = true;
      _error = null;
    });
    final ok = await AppLockService.instance.unlock(_pin.text);
    if (!mounted) return;
    if (ok == false) {
      final left = AppLockService.instance.attemptsLeft;
      setState(() {
        _checking = false;
        _pin.clear();
        _error = 'Wrong PIN. $left attempt${left == 1 ? '' : 's'} left before you are signed out.';
      });
    }
  }

  void _forgot() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Forgot your PIN?'),
        content: const Text(
            'Sign out and log in again with your phone number and password. You can then set a new PIN. '
            'Your shop\'s records stay on this phone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              ShopAuthService.instance.signOut();
            },
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shop = AppModeService.instance.currentMainShop;
    return _SecurityPage(
      icon: Icons.lock_rounded,
      title: shop?.name ?? 'StockPulse',
      message: 'Enter your app PIN to open the shop.',
      children: [
        TextField(
          controller: _pin,
          autofocus: true,
          obscureText: true,
          maxLength: 6,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 22, letterSpacing: 8, fontWeight: FontWeight.w700),
          decoration: _pinDecoration('PIN'),
          onSubmitted: (_) => _unlock(),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _checking ? null : _unlock,
          child: _checking
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Unlock'),
        ),
        TextButton(onPressed: _forgot, child: const Text('Forgot PIN?')),
      ],
    );
  }
}

/// Choose an app PIN. Shown before the shop opens when the session is kept
/// on the phone without one, and from the account menu to change it.
class SetPinScreen extends StatefulWidget {
  /// Changing an existing PIN from the menu (can be cancelled).
  final bool changing;
  const SetPinScreen({super.key, this.changing = false});

  static Future<void> showChange(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SetPinScreen(changing: true)));

  @override
  State<SetPinScreen> createState() => _SetPinScreenState();
}

class _SetPinScreenState extends State<SetPinScreen> {
  final _formKey = GlobalKey<FormState>();
  final _pin = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _pin.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final ok = await AppLockService.instance.setPin(_pin.text);
    if (!mounted) return;
    if (!ok) {
      setState(() {
        _saving = false;
        _error = 'This phone couldn\'t save the PIN securely. Untick "Keep me logged in" instead.';
      });
      return;
    }
    if (widget.changing) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('App PIN changed.'), backgroundColor: AppColors.tagGreenText),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final page = _SecurityPage(
      icon: Icons.pin_rounded,
      title: widget.changing ? 'Change app PIN' : 'Set an app PIN',
      message: 'Your shop stays logged in on this phone. A PIN keeps your sales, stock and customer '
          'records safe if the phone is lost or someone else picks it up.',
      children: [
        Form(
          key: _formKey,
          child: Column(
            children: [
              TextFormField(
                controller: _pin,
                autofocus: true,
                obscureText: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                decoration: _pinDecoration('New PIN (4–6 digits)'),
                validator: AppLockService.validatePin,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                maxLength: 6,
                keyboardType: TextInputType.number,
                decoration: _pinDecoration('Confirm PIN'),
                validator: (v) => v != _pin.text ? 'The PINs don\'t match' : null,
                onFieldSubmitted: (_) => _save(),
              ),
            ],
          ),
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(_error!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 16),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('Save PIN')),
        if (!widget.changing)
          TextButton(
            onPressed: _saving ? null : () => ShopAuthService.instance.forgetSavedSession(),
            child: const Text('Don\'t keep me logged in on this phone'),
          ),
      ],
    );
    if (!widget.changing) return page;
    return Scaffold(
      appBar: AppBar(backgroundColor: Colors.white, elevation: 0, foregroundColor: AppColors.textPrimary),
      backgroundColor: Colors.white,
      body: page,
    );
  }
}

/// Support reset the password: a new one must be chosen before the shop
/// opens (the temporary password was seen by the support agent).
class ForcedPasswordChangeScreen extends StatelessWidget {
  const ForcedPasswordChangeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return _SecurityPage(
      icon: Icons.lock_reset_rounded,
      title: 'Choose a new password',
      message: 'StockPulse support set a temporary password for your account. Choose your own '
          'password now — nobody else should know it.',
      children: [
        FilledButton(
          onPressed: () => ChangePasswordDialog.show(context),
          child: const Text('Change password'),
        ),
        TextButton(
          onPressed: () => ShopAuthService.instance.signOut(),
          child: const Text('Sign out'),
        ),
      ],
    );
  }
}

/// The phones signed in to the shop's account, with sign-out buttons.
class SignedInDevicesSheet extends StatefulWidget {
  const SignedInDevicesSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
        builder: (_) => const SignedInDevicesSheet(),
      );

  @override
  State<SignedInDevicesSheet> createState() => _SignedInDevicesSheetState();
}

class _SignedInDevicesSheetState extends State<SignedInDevicesSheet> {
  List<ShopSession>? _sessions;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await ShopAuthService.instance.listSessions();
      if (mounted) setState(() => _sessions = list);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _end([String? id]) async {
    setState(() => _busy = true);
    try {
      final n = await ShopAuthService.instance.endSessions(id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(n == 1 ? 'Signed out 1 device.' : 'Signed out $n devices.')),
      );
      await _load();
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM yyyy, HH:mm');
    final sessions = _sessions;
    final others = sessions?.where((s) => !s.current).length ?? 0;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Signed-in devices', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            const Text('Phones logged in to this shop. Sign out any you don\'t recognise, then change your password.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            if (_error != null)
              Text(_error!, style: const TextStyle(color: AppColors.error, fontWeight: FontWeight.w600))
            else if (sessions == null)
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.5),
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in sessions)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(s.current ? Icons.smartphone_rounded : Icons.devices_other_rounded,
                            color: s.current ? AppColors.emeraldPrimary : AppColors.textSecondary),
                        title: Text(s.current ? '${s.device} (this phone)' : s.device,
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        subtitle: Text(
                          [
                            if (s.lastUsedAt != null) 'Last active ${fmt.format(s.lastUsedAt!)}',
                            if (s.createdAt != null) 'Signed in ${fmt.format(s.createdAt!)}',
                          ].join(' · '),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: s.current
                            ? null
                            : TextButton(onPressed: _busy ? null : () => _end(s.id), child: const Text('Sign out')),
                      ),
                  ],
                ),
              ),
            if (others > 0) ...[
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy ? null : () => _end(),
                child: const Text('Sign out all other devices'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
