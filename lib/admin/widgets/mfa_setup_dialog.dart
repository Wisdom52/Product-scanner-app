import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../theme/app_colors.dart';
import '../services/admin_auth_service.dart';

// ── 2FA enrollment ──────────────────────────────────────────────────────────

/// Add an authenticator app: scan the QR code, then confirm with a code.
/// Pops `true` once two-factor authentication is on.
class MfaSetupDialog extends StatefulWidget {
  const MfaSetupDialog({super.key});

  @override
  State<MfaSetupDialog> createState() => _MfaSetupDialogState();
}

class _MfaSetupDialogState extends State<MfaSetupDialog> {
  String? _factorId;
  String? _uri;
  String? _secret;
  String? _error;
  bool _busy = true;
  final _code = TextEditingController();

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final res = await AdminAuthService.instance.startMfaEnrollment();
      if (!mounted) return;
      setState(() {
        _factorId = res.id;
        _uri = res.totp?.uri;
        _secret = res.totp?.secret;
        _busy = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not start setup: $e';
          _busy = false;
        });
      }
    }
  }

  Future<void> _verify() async {
    if (_factorId == null || _code.text.trim().length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AdminAuthService.instance.confirmMfaEnrollment(_factorId!, _code.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'That code did not work. Check the time on your phone and try the newest code.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Set up two-factor authentication'),
      content: SizedBox(
        width: 420,
        child: _uri == null
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: _error != null
                      ? Text(_error!, style: const TextStyle(color: AppColors.error))
                      : const CircularProgressIndicator(),
                ),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('1. Scan this code with your authenticator app.',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.borderDefault),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: QrImageView(data: _uri!, size: 180, backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text('Can\'t scan? Enter this key manually:',
                        style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Expanded(
                          child: SelectableText(_secret ?? '',
                              style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w700)),
                        ),
                        IconButton(
                          tooltip: 'Copy key',
                          onPressed: () => Clipboard.setData(ClipboardData(text: _secret ?? '')),
                          icon: const Icon(Icons.copy_rounded, size: 18),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    const Text('2. Enter the 6-digit code the app shows.',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _code,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 6),
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _verify(),
                      decoration: const InputDecoration(hintText: '000000'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.error)),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(onPressed: _busy && _uri == null ? null : () => Navigator.pop(context, false), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _busy || _code.text.trim().length != 6 ? null : _verify,
          child: const Text('Turn On'),
        ),
      ],
    );
  }
}
