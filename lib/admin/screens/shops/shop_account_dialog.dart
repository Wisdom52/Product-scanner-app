import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../services/admin_auth_service.dart';
import '../../services/admin_data_service.dart';
import '../../services/catalog_service.dart' show AuditEntry;
import '../../widgets/admin_ui.dart';
import 'admin_shops_screen.dart' show ShopStatusBadge;

/// One shop's account: status, plan and billing, health, privacy-safe
/// usage, support notes and the history of account changes.
class ShopAccountDialog extends StatefulWidget {
  final ShopAccount shop;
  const ShopAccountDialog(this.shop, {super.key});

  static Future<void> show(BuildContext context, ShopAccount shop) =>
      showAdminModal(context, maxWidth: 760, builder: (_) => ShopAccountDialog(shop));

  @override
  State<ShopAccountDialog> createState() => _ShopAccountDialogState();
}

class _ShopAccountDialogState extends State<ShopAccountDialog> {
  late ShopAccount _shop = widget.shop;
  List<ShopNote> _notes = [];
  List<AuditEntry> _history = [];
  bool _loading = true;
  bool _saving = false;
  final _noteCtrl = TextEditingController();

  late String _plan = _shop.plan;
  late String _billing = _shop.billingStatus;
  late DateTime? _paidUntil = _shop.paidUntil;

  static final _date = DateFormat('d MMM yyyy');
  static final _time = DateFormat('d MMM yyyy, HH:mm');

  AdminAuthService get _auth => AdminAuthService.instance;
  bool get _canManage => _auth.canManageShops;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        AdminDataService.instance.shopNotes(_shop.id),
        AdminDataService.instance.shopHistory(_shop.id),
        AdminDataService.instance.shopOverview(),
      ]);
      if (!mounted) return;
      setState(() {
        _notes = results[0] as List<ShopNote>;
        _history = results[1] as List<AuditEntry>;
        final fresh = (results[2] as List<ShopAccount>).where((s) => s.id == _shop.id);
        if (fresh.isNotEmpty) _shop = fresh.first;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.textPrimary,
    ));
  }

  String _err(Object e) => e.toString().replaceAll('Exception: ', '');

  Future<void> _setStatus(ShopStatus status) async {
    String? reason;
    if (status == ShopStatus.suspended || status == ShopStatus.deactivated) {
      final ctrl = TextEditingController();
      reason = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('${status == ShopStatus.suspended ? 'Suspend' : 'Deactivate'} ${_shop.name}?'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status == ShopStatus.suspended
                      ? 'The shop keeps its own data and can still sell offline, but online catalog lookups and '
                          'product requests stop until you reactivate it. The shop sees your reason.'
                      : 'Use this for closed shops or ended contracts. Online services stop permanently until '
                          'you reactivate it. The shop sees your reason.',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Reason shown to the shop'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(status == ShopStatus.suspended ? 'Suspend' : 'Deactivate'),
            ),
          ],
        ),
      );
      ctrl.dispose();
      if (reason == null) return;
    }
    setState(() => _saving = true);
    try {
      await AdminDataService.instance.setShopAccount(_shop.id, status: status, statusReason: reason ?? '');
      _snack('${_shop.name} is now ${status.label.toLowerCase()}');
      await _load();
    } catch (e) {
      _snack('Could not update: ${_err(e)}', error: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  /// Support reset for an owner who forgot their password: a temporary
  /// password (and, if needed, a corrected login number).
  Future<void> _resetLogin() async {
    // 10 random characters with at least one letter and one digit (the shop
    // password rules), avoiding look-alikes such as 0/O and 1/l.
    const letters = 'abcdefghjkmnpqrstuvwxyz';
    const digits = '23456789';
    const chars = letters + digits;
    final rnd = Random.secure();
    final picked = [
      letters[rnd.nextInt(letters.length)],
      digits[rnd.nextInt(digits.length)],
      for (var i = 0; i < 8; i++) chars[rnd.nextInt(chars.length)],
    ]..shuffle(rnd);
    final tempPassword = picked.join();
    final phoneCtrl = TextEditingController(text: _shop.loginPhone.isNotEmpty ? '+${_shop.loginPhone}' : _shop.phone);
    final reasonCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Reset login for ${_shop.name}?'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Only do this after confirming you are talking to the shop owner (e.g. call back the '
                'registered number). The shop is signed out on every phone.',
                style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: phoneCtrl,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Login phone number'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'How did you confirm this is the owner? (kept in the audit log)',
                  hintText: 'e.g. Called back the registered number, owner confirmed shop name and location',
                ),
              ),
              const SizedBox(height: 14),
              const Text('Temporary password', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              const SizedBox(height: 4),
              SelectableText(tempPassword,
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 2)),
              const SizedBox(height: 4),
              const Text('Give it to the owner; they must choose a new password when they log in.',
                  style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Reset login')),
        ],
      ),
    );
    final phone = phoneCtrl.text;
    final reason = reasonCtrl.text.trim();
    phoneCtrl.dispose();
    reasonCtrl.dispose();
    if (ok != true) return;
    if (reason.length < 10) {
      _snack('Describe how you confirmed the identity of the owner (at least 10 characters).', error: true);
      return;
    }
    setState(() => _saving = true);
    try {
      await AdminDataService.instance.resetShopLogin(_shop.id, temporaryPassword: tempPassword, phone: phone, reason: reason);
      await Clipboard.setData(ClipboardData(text: tempPassword));
      _snack('Login reset. Temporary password $tempPassword copied to the clipboard');
      await _load();
    } catch (e) {
      _snack('Could not reset login: ${_err(e)}', error: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _saveBilling() async {
    setState(() => _saving = true);
    try {
      await AdminDataService.instance.setShopAccount(
        _shop.id,
        plan: _plan,
        billingStatus: _billing,
        paidUntil: _paidUntil,
        clearPaidUntil: _paidUntil == null,
      );
      _snack('Plan and billing saved');
      await _load();
    } catch (e) {
      _snack('Could not save: ${_err(e)}', error: true);
    }
    if (mounted) setState(() => _saving = false);
  }

  Future<void> _addNote() async {
    final body = _noteCtrl.text.trim();
    if (body.isEmpty) return;
    try {
      await AdminDataService.instance.addShopNote(_shop.id, body);
      _noteCtrl.clear();
      await _load();
    } catch (e) {
      _snack('Could not add note: ${_err(e)}', error: true);
    }
  }

  Future<void> _deleteNote(ShopNote n) async {
    try {
      await AdminDataService.instance.deleteShopNote(n.id);
      await _load();
    } catch (e) {
      _snack('Could not delete note: ${_err(e)}', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final billingDirty = _plan != _shop.plan || _billing != _shop.billingStatus || _paidUntil != _shop.paidUntil;

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('Account status'),
        Row(children: [
          ShopStatusBadge(_shop.status),
          if (_shop.verifiedAt != null) ...[
            const SizedBox(width: 8),
            Text('since ${_date.format(_shop.verifiedAt!)}', style: const TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ],
        ]),
        if (_shop.statusReason.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text('Reason: ${_shop.statusReason}', style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
        ],
        if (_canManage) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_shop.status == ShopStatus.unverified)
                AdminButton(label: 'Verify', icon: Icons.verified_rounded, primary: true,
                    onPressed: _saving ? null : () => _setStatus(ShopStatus.verified)),
              if (_shop.status == ShopStatus.suspended || _shop.status == ShopStatus.deactivated)
                AdminButton(label: 'Reactivate', icon: Icons.play_circle_outline_rounded, primary: true,
                    onPressed: _saving ? null : () => _setStatus(ShopStatus.verified)),
              if (_shop.status != ShopStatus.suspended && _shop.status != ShopStatus.deactivated)
                AdminButton(label: 'Suspend', icon: Icons.pause_circle_outline_rounded, color: AppColors.tagAmberText,
                    onPressed: _saving ? null : () => _setStatus(ShopStatus.suspended)),
              if (_shop.status != ShopStatus.deactivated)
                AdminButton(label: 'Deactivate', icon: Icons.block_rounded, color: AppColors.error,
                    onPressed: _saving ? null : () => _setStatus(ShopStatus.deactivated)),
            ],
          ),
        ],

        _section('Login'),
        _kv('Phone number', _shop.loginPhone.isEmpty ? 'Not set' : '+${_shop.loginPhone}'),
        _kv('Password', _shop.hasPassword ? 'Set' : "Not set (owner can't log in)"),
        if (_canManage)
          Align(
            alignment: Alignment.centerLeft,
            child: AdminButton(label: 'Reset login', icon: Icons.lock_reset_rounded,
                onPressed: _saving ? null : _resetLogin),
          ),

        _section('Plan & billing'),
        _dropdownRow('Plan', _plan, shopPlans, _canManage ? (v) => setState(() => _plan = v) : null),
        _dropdownRow('Billing', _billing, billingStatuses, _canManage ? (v) => setState(() => _billing = v) : null),
        Row(
          children: [
            const SizedBox(width: 90, child: Text('Paid until', style: TextStyle(fontSize: 13, color: AppColors.textSecondary))),
            Text(_paidUntil == null ? '—' : _date.format(_paidUntil!),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _shop.isPaymentLate ? AppColors.error : AppColors.textPrimary,
                )),
            const Spacer(),
            if (_canManage) ...[
              TextButton(
                onPressed: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _paidUntil ?? DateTime.now().add(const Duration(days: 30)),
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) setState(() => _paidUntil = picked);
                },
                child: const Text('Change'),
              ),
              if (_paidUntil != null)
                TextButton(onPressed: () => setState(() => _paidUntil = null), child: const Text('Clear')),
            ],
          ],
        ),
        if (_canManage && billingDirty)
          Align(
            alignment: Alignment.centerRight,
            child: AdminButton(label: 'Save plan & billing', primary: true, onPressed: _saving ? null : _saveBilling),
          ),

        _section('Health'),
        _kv('App version', _shop.appVersion.isEmpty ? 'Unknown (older app)' : _shop.appVersion),
        _kv('Last synced', _shop.lastSeenAt == null ? '—' : _time.format(_shop.lastSeenAt!)),
        _kv('Registered', _shop.registeredAt == null ? '—' : _date.format(_shop.registeredAt!)),
        _kv('Currency', _shop.currency),
        _kv('Branches', _shop.branchNames.isEmpty ? '${_shop.branchCount}' : _shop.branchNames.join(', ')),

        _section('Usage (no sales or stock data)'),
        _kv('Product requests',
            '${_shop.requestsTotal} total · ${_shop.requestsPending} pending · ${_shop.requestsApproved} approved · ${_shop.requestsRejected} rejected'),
        _kv('Online lookups (30 days)',
            _shop.lookups30d == 0
                ? 'None'
                : '${_shop.lookups30d} · catalog found ${(_shop.coverage30d! * 100).round()}%'),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _section('Support notes'),
        if (_canManage)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _noteCtrl,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(hintText: 'Add a note (call log, agreement, issue…)'),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _addNote,
                style: IconButton.styleFrom(backgroundColor: AppColors.emeraldPrimary),
                icon: const Icon(Icons.send_rounded, size: 18),
              ),
            ],
          ),
        const SizedBox(height: 10),
        if (_loading)
          const LinearProgressIndicator(minHeight: 2)
        else if (_notes.isEmpty)
          const Text('No notes yet.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted))
        else
          for (final n in _notes)
            Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.surfaceContainerLow, borderRadius: BorderRadius.circular(10)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(n.body, style: const TextStyle(fontSize: 13, height: 1.4)),
                        const SizedBox(height: 4),
                        Text('${n.authorEmail} · ${_time.format(n.createdAt)}',
                            style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                      ],
                    ),
                  ),
                  if (_auth.isSuperAdmin || (_canManage && n.authorId == _auth.userId))
                    IconButton(
                      tooltip: 'Delete note',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _deleteNote(n),
                      icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMuted),
                    ),
                ],
              ),
            ),

        _section('Account history'),
        if (!_loading && _history.isEmpty)
          const Text('No account changes yet.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
        for (final e in _history)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 5),
                  child: CircleAvatar(radius: 3, backgroundColor: AppColors.borderMedium),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_describe(e), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      Text('${e.actorEmail} · ${_time.format(e.createdAt)}',
                          style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );

    return Container(
      color: Colors.white,
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 18, 12, 14),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.shopBgLight,
                  child: Text(_shop.name.isEmpty ? '?' : _shop.name[0].toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.emeraldPrimary)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: AdminCellText(_shop.name,
                      secondary: [_shop.ownerName, _shop.phone, _shop.location].where((x) => x.isNotEmpty).join(' · ')),
                ),
                IconButton(onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded)),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 4, 22, 24),
              child: compact
                  ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [left, right])
                  : Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: left),
                        const SizedBox(width: 28),
                        Expanded(child: right),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }

  String _describe(AuditEntry e) {
    switch (e.action) {
      case 'shop.verified':
        return 'Verified';
      case 'shop.suspended':
        return 'Suspended${(e.newData?['status_reason'] ?? '') != '' ? ': ${e.newData!['status_reason']}' : ''}';
      case 'shop.deactivated':
        return 'Deactivated';
      case 'shop.unverified':
        return 'Marked unverified';
      case 'shop.update':
        final c = e.changes.keys.where((k) => const {'plan', 'billing_status', 'paid_until'}.contains(k));
        return c.isEmpty ? 'Account updated' : 'Changed ${c.map((k) => k.replaceAll('_', ' ')).join(', ')}';
      default:
        return e.action;
    }
  }

  Widget _section(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 10),
        child: Text(text.toUpperCase(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textMuted, letterSpacing: 0.6)),
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 172, child: Text(k, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary))),
            Expanded(child: Text(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
          ],
        ),
      );

  Widget _dropdownRow(String label, String value, Map<String, String> items, ValueChanged<String>? onChanged) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            SizedBox(width: 90, child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary))),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: items.containsKey(value) ? value : items.keys.first,
                borderRadius: BorderRadius.circular(12),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: onChanged == null ? null : (v) => onChanged(v!),
              ),
            ),
          ],
        ),
      );
}
