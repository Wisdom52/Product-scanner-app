import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Factor;
import '../../../theme/app_colors.dart';
import '../../services/admin_auth_service.dart';
import '../../services/admin_data_service.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/mfa_setup_dialog.dart';

/// Your own sign-in security, the admin team and invitations.
class TeamScreen extends StatefulWidget {
  const TeamScreen({super.key});

  @override
  State<TeamScreen> createState() => _TeamScreenState();
}

class _TeamScreenState extends State<TeamScreen> {
  List<AdminMember> _team = [];
  List<AdminInvite> _invites = [];
  List<Factor> _factors = [];
  bool _loading = true;
  String? _error;

  final _inviteEmail = TextEditingController();
  String _inviteRole = AdminRole.catalogEditor.value;

  static final _time = DateFormat('d MMM yyyy, HH:mm');

  AdminAuthService get _auth => AdminAuthService.instance;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _inviteEmail.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        AdminDataService.instance.listAdmins(),
        _auth.isSuperAdmin ? AdminDataService.instance.listInvites() : Future.value(<AdminInvite>[]),
        _auth.verifiedFactors(),
      ]);
      if (!mounted) return;
      setState(() {
        _team = results[0] as List<AdminMember>;
        _invites = results[1] as List<AdminInvite>;
        _factors = results[2] as List<Factor>;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.textPrimary,
    ));
  }

  String _err(Object e) {
    final s = e.toString();
    final m = RegExp(r'message: ([^,]+)').firstMatch(s);
    return (m?.group(1) ?? s).replaceAll('Exception: ', '');
  }

  // ── Two-factor ────────────────────────────────────────────────────────────

  Future<void> _setupMfa() async {
    final done = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => const MfaSetupDialog());
    if (done == true) {
      _snack('Two-factor authentication is on. You will need a code at every sign-in.');
      _load();
    }
  }

  /// Two-factor authentication is required, so an authenticator app can
  /// only be replaced: the new one is added first, then the old one removed.
  Future<void> _replaceFactor(Factor old) async {
    final done = await showDialog<bool>(context: context, barrierDismissible: false, builder: (_) => const MfaSetupDialog());
    if (done != true) return;
    try {
      await _auth.removeMfaFactor(old.id);
      _snack('Your new authenticator app is set up.');
    } catch (e) {
      _snack('New app added, but the old one could not be removed: ${_err(e)}', error: true);
    }
    _load();
  }

  // ── Team ──────────────────────────────────────────────────────────────────

  Future<void> _invite() async {
    final email = _inviteEmail.text.trim();
    if (email.isEmpty) return;
    try {
      await AdminDataService.instance.inviteAdmin(email, _inviteRole);
      _inviteEmail.clear();
      _snack('Invitation saved for $email. Ask them to open the portal and choose "Invited to join?".');
      _load();
    } catch (e) {
      _snack('Could not invite: ${_err(e)}', error: true);
    }
  }

  Future<void> _revoke(AdminInvite i) async {
    try {
      await AdminDataService.instance.revokeInvite(i.email);
      _load();
    } catch (e) {
      _snack('Could not revoke: ${_err(e)}', error: true);
    }
  }

  Future<void> _setRole(AdminMember m, String role) async {
    try {
      await AdminDataService.instance.setAdminRole(m.userId, role);
      _snack('${m.email} is now ${AdminRole.fromValue(role)?.label ?? role}');
      _load();
    } catch (e) {
      _snack('Could not change role: ${_err(e)}', error: true);
    }
  }

  Future<void> _remove(AdminMember m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${m.email}?'),
        content: const Text('They lose access to the portal immediately. Their past actions stay in the audit log.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AdminDataService.instance.removeAdmin(m.userId);
      _load();
    } catch (e) {
      _snack('Could not remove: ${_err(e)}', error: true);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final withoutMfa = _team.where((m) => !m.mfaEnabled).length;
    return AdminPage(
      title: 'Team & Security',
      subtitle: '${_team.length} administrator${_team.length == 1 ? '' : 's'}'
          '${withoutMfa > 0 ? ' · $withoutMfa without two-factor sign-in' : ''}',
      onRefresh: _load,
      actions: [AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: _load)],
      body: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
            )
          : _error != null
              ? AdminEmptyNote(icon: Icons.cloud_off_rounded, text: 'Could not load the team.\n$_error')
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AdminSplit(primary: _myAccountCard(), secondary: _rolesCard(), primaryFlex: 3, secondaryFlex: 2),
                    const SizedBox(height: 16),
                    _teamCard(compact),
                    if (_auth.isSuperAdmin) ...[
                      const SizedBox(height: 16),
                      _invitesCard(compact),
                    ],
                  ],
                ),
    );
  }

  Widget _myAccountCard() {
    final on = _factors.isNotEmpty;
    return AdminCard(
      title: 'Your account',
      subtitle: '${_auth.email ?? ''} · ${_auth.role?.label ?? ''}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40, height: 40,
                decoration: BoxDecoration(
                  color: on ? AppColors.tagGreenBg : AppColors.tagAmberBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(on ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                    color: on ? AppColors.tagGreenText : AppColors.tagAmberText),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(on ? 'Two-factor authentication is on' : 'Two-factor authentication is off',
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 3),
                    Text(
                      on
                          ? 'Required for every administrator: signing in needs your password and a code from your authenticator app.'
                          : 'Add an authenticator app (Google Authenticator, Microsoft Authenticator, 1Password…) '
                              'so a stolen password alone cannot open the portal.',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (on)
                AdminButton(label: 'Replace app', icon: Icons.swap_horiz_rounded, onPressed: () => _replaceFactor(_factors.first))
              else
                AdminButton(label: 'Set up', icon: Icons.qr_code_rounded, primary: true, onPressed: _setupMfa),
            ],
          ),
          const Divider(height: 28),
          const Row(
            children: [
              Icon(Icons.timer_outlined, size: 18, color: AppColors.textMuted),
              SizedBox(width: 10),
              Expanded(
                child: Text('You are signed out automatically after 30 minutes without activity.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Row(
            children: [
              Icon(Icons.history_rounded, size: 18, color: AppColors.textMuted),
              SizedBox(width: 10),
              Expanded(
                child: Text('Every change you make is recorded in the audit log.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rolesCard() {
    return AdminCard(
      title: 'Roles',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final r in AdminRole.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.label, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  Text(r.description, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.35)),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _roleBadge(String role) {
    final r = AdminRole.fromValue(role);
    return r == AdminRole.superAdmin
        ? AdminBadge(text: r!.label, color: AppColors.tagVioletText, background: AppColors.tagVioletBg)
        : AdminBadge.neutral(r?.label ?? role);
  }

  Widget _teamCard(bool compact) {
    final me = _auth.userId;
    return AdminCard(
      title: 'Administrators',
      padding: EdgeInsets.zero,
      child: AdminTable(
        bordered: false,
        columns: [
          const AdminColumn('Email', flex: 4),
          AdminColumn('Role', width: _auth.isSuperAdmin ? 170 : 130),
          const AdminColumn('2FA', width: 90),
          if (!compact) const AdminColumn('Last sign-in', flex: 2),
          if (_auth.isSuperAdmin) const AdminColumn('', width: 48, alignEnd: true),
        ],
        rowCount: _team.length,
        cells: (i) {
          final m = _team[i];
          final isMe = m.userId == me;
          return [
            AdminCellText(m.email, secondary: isMe ? 'You' : null),
            _auth.isSuperAdmin && !isMe
                ? DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: m.role,
                      borderRadius: BorderRadius.circular(12),
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                      items: [for (final r in AdminRole.values) DropdownMenuItem(value: r.value, child: Text(r.label))],
                      onChanged: (v) {
                        if (v != null && v != m.role) _setRole(m, v);
                      },
                    ),
                  )
                : _roleBadge(m.role),
            m.mfaEnabled
                ? const AdminBadge(text: 'On', icon: Icons.verified_user_rounded,
                    color: AppColors.tagGreenText, background: AppColors.tagGreenBg)
                : const AdminBadge(text: 'Off', icon: Icons.gpp_maybe_rounded,
                    color: AppColors.tagAmberText, background: AppColors.tagAmberBg),
            if (!compact)
              Text(m.lastSignInAt == null ? 'Never' : _time.format(m.lastSignInAt!),
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
            if (_auth.isSuperAdmin)
              isMe
                  ? const SizedBox.shrink()
                  : IconButton(
                      tooltip: 'Remove access',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _remove(m),
                      icon: const Icon(Icons.person_remove_outlined, size: 18, color: AppColors.error),
                    ),
          ];
        },
      ),
    );
  }

  Widget _invitesCard(bool compact) {
    final form = Row(
      children: [
        Expanded(
          child: TextField(
            controller: _inviteEmail,
            keyboardType: TextInputType.emailAddress,
            onSubmitted: (_) => _invite(),
            decoration: const InputDecoration(
              isDense: true,
              hintText: 'colleague@example.com',
              prefixIcon: Icon(Icons.alternate_email_rounded, size: 18),
            ),
          ),
        ),
        const SizedBox(width: 10),
        DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _inviteRole,
            borderRadius: BorderRadius.circular(12),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            items: [for (final r in AdminRole.values) DropdownMenuItem(value: r.value, child: Text(r.label))],
            onChanged: (v) => setState(() => _inviteRole = v ?? _inviteRole),
          ),
        ),
        const SizedBox(width: 10),
        AdminButton(label: 'Invite', icon: Icons.send_rounded, primary: true, onPressed: _invite),
      ],
    );

    return AdminCard(
      title: 'Invitations',
      subtitle: 'Invited people open the portal, choose "Invited to join?" and create their account with this email.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          form,
          const SizedBox(height: 14),
          if (_invites.isEmpty)
            const Text('No pending invitations.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted))
          else
            for (final i in _invites)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    const Icon(Icons.mail_outline_rounded, size: 18, color: AppColors.textMuted),
                    const SizedBox(width: 10),
                    Expanded(child: AdminCellText(i.email, secondary: 'Invited ${_time.format(i.createdAt)}')),
                    _roleBadge(i.role),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Revoke invitation',
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _revoke(i),
                      icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}
