import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_data_service.dart';
import '../../widgets/admin_ui.dart';
import 'shop_account_dialog.dart';

/// Directory of merchant shops with their account status, plan and
/// privacy-safe usage. The admin cannot see any shop's sales, stock,
/// prices, customers, debts or expenses — those never leave the shop's phone.
class AdminShopsScreen extends StatefulWidget {
  const AdminShopsScreen({super.key});

  @override
  State<AdminShopsScreen> createState() => AdminShopsScreenState();
}

class AdminShopsScreenState extends State<AdminShopsScreen> {
  List<ShopAccount> _shops = [];
  bool _isLoading = true;
  String? _error;
  String _statusFilter = 'all';
  final _search = TextEditingController();

  static final _dateFormat = DateFormat('d MMM yyyy');

  @override
  void initState() {
    super.initState();
    refreshShops();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> refreshShops() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final shops = await AdminDataService.instance.shopOverview();
      if (mounted) {
        setState(() {
          _shops = shops;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _isLoading = false;
        });
      }
    }
  }

  List<ShopAccount> get _visible {
    final q = _search.text.trim().toLowerCase();
    return _shops.where((s) {
      if (_statusFilter != 'all' && s.status.value != _statusFilter) return false;
      if (q.isEmpty) return true;
      return '${s.name} ${s.ownerName} ${s.phone} ${s.location}'.toLowerCase().contains(q);
    }).toList();
  }

  Future<void> _open(ShopAccount s) async {
    await ShopAccountDialog.show(context, s);
    refreshShops();
  }

  String _seen(ShopAccount s) {
    final d = s.daysSinceSeen;
    if (d == null) return '—';
    if (d == 0) return 'Today';
    if (d == 1) return 'Yesterday';
    return '$d days ago';
  }

  Color _seenColor(ShopAccount s) {
    final d = s.daysSinceSeen ?? 999;
    if (d > 30) return AppColors.error;
    if (d > 7) return AppColors.tagAmberText;
    return AppColors.textSecondary;
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final n = _shops.length;
    final blocked = _shops.where((s) => s.status == ShopStatus.suspended || s.status == ShopStatus.deactivated).length;
    final unverified = _shops.where((s) => s.status == ShopStatus.unverified).length;
    return AdminPage(
      title: 'Merchant Shops',
      subtitle: '$n shop account${n == 1 ? '' : 's'} · $unverified awaiting verification'
          '${blocked > 0 ? ' · $blocked suspended or deactivated' : ''}',
      scrollable: false,
      actions: [AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: refreshShops)],
      compactActions: [
        IconButton(tooltip: 'Refresh', icon: const Icon(Icons.refresh_rounded), onPressed: refreshShops),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: compact ? const EdgeInsets.fromLTRB(16, 12, 16, 0) : EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.shopBg,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCCFBF1)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.privacy_tip_outlined, color: AppColors.emeraldPrimary, size: 18),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Directory and account details only. Each shop\'s sales, stock, customers and finances stay private on its own device. '
                          'Usage numbers are counts of catalog lookups and requests.',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: const InputDecoration(
                            isDense: true,
                            fillColor: Colors.white,
                            hintText: 'Search shop, owner, phone or location',
                            prefixIcon: Icon(Icons.search_rounded, size: 20),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _statusFilter,
                        borderRadius: BorderRadius.circular(12),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                        items: [
                          const DropdownMenuItem(value: 'all', child: Text('All statuses')),
                          for (final s in ShopStatus.values) DropdownMenuItem(value: s.value, child: Text(s.label)),
                        ],
                        onChanged: (v) => setState(() => _statusFilter = v ?? 'all'),
                      ),
                    ),
                    if (!compact) const Spacer(),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: compact ? _buildCards() : _buildTable()),
        ],
      ),
    );
  }

  Widget? _placeholder() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary));
    }
    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyStateWidget(
          icon: Icons.cloud_off_rounded,
          title: 'Could not load shops',
          description: _error!,
          accentColor: AppColors.error,
          actionLabel: 'Retry',
          actionIcon: Icons.refresh_rounded,
          onAction: refreshShops,
        ),
      );
    }
    if (_visible.isEmpty) {
      return SingleChildScrollView(
        child: EmptyStateWidget(
          icon: Icons.storefront_outlined,
          title: _shops.isEmpty ? 'No shops registered yet' : 'No shops match',
          description: _shops.isEmpty
              ? 'Shops appear here once a merchant signs in to the StockPulse mobile app while online.'
              : 'Try a different search or status.',
          accentColor: AppColors.emeraldPrimary,
        ),
      );
    }
    return null;
  }

  Widget _buildTable() {
    final placeholder = _placeholder();
    final shops = _visible;
    return AdminTable(
      expand: true,
      columns: const [
        AdminColumn('Shop', flex: 4),
        AdminColumn('Status', width: 112),
        AdminColumn('Plan', flex: 2),
        AdminColumn('Contact', flex: 3),
        AdminColumn('Last sync', flex: 2),
        AdminColumn('App', width: 64),
        AdminColumn('Requests', width: 80),
        AdminColumn('Coverage', width: 80),
      ],
      rowCount: placeholder == null ? shops.length : 0,
      empty: placeholder,
      onRowTap: (i) => _open(shops[i]),
      cells: (i) {
        final s = shops[i];
        const muted = TextStyle(fontSize: 13, color: AppColors.textSecondary);
        return [
          Row(
            children: [
              CircleAvatar(
                radius: 17,
                backgroundColor: AppColors.shopBgLight,
                child: Text(
                  s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.emeraldPrimary),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: AdminCellText(
                  s.name,
                  secondary: [s.ownerName, if (s.branchCount > 0) '${s.branchCount} branch${s.branchCount == 1 ? '' : 'es'}']
                      .where((x) => x.isNotEmpty)
                      .join(' · '),
                ),
              ),
            ],
          ),
          ShopStatusBadge(s.status),
          AdminCellText(shopPlans[s.plan] ?? s.plan,
              secondary: s.isPaymentLate ? 'Payment overdue' : billingStatuses[s.billingStatus]),
          AdminCellText(s.phone.isEmpty ? '—' : s.phone, secondary: s.location),
          Text(_seen(s), style: TextStyle(fontSize: 13, color: _seenColor(s))),
          Text(s.appVersion.isEmpty ? '—' : s.appVersion, style: muted),
          Tooltip(
            message: '${s.requestsPending} pending · ${s.requestsApproved} approved · ${s.requestsRejected} rejected',
            child: Text(s.requestsPending > 0 ? '${s.requestsTotal} (${s.requestsPending})' : '${s.requestsTotal}', style: muted),
          ),
          Tooltip(
            message: '${s.lookups30d} online lookups in 30 days',
            child: Text(s.coverage30d == null ? '—' : '${(s.coverage30d! * 100).round()}%', style: muted),
          ),
        ];
      },
    );
  }

  Widget _buildCards() {
    final placeholder = _placeholder();
    if (placeholder != null) return placeholder;
    final shops = _visible;
    return RefreshIndicator(
      onRefresh: refreshShops,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        itemCount: shops.length,
        separatorBuilder: (_, __) => const SizedBox(height: 10),
        itemBuilder: (ctx, i) {
          final s = shops[i];
          return Material(
            color: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: AppColors.borderDefault),
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: () => _open(s),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(child: AdminCellText(s.name, secondary: s.ownerName)),
                        ShopStatusBadge(s.status),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        AdminBadge.neutral(shopPlans[s.plan] ?? s.plan),
                        AdminBadge.neutral('Synced ${_seen(s).toLowerCase()}', icon: Icons.sync_rounded),
                        if (s.requestsPending > 0)
                          AdminBadge.category('${s.requestsPending} pending request${s.requestsPending == 1 ? '' : 's'}'),
                      ],
                    ),
                    if (s.registeredAt != null) ...[
                      const SizedBox(height: 8),
                      Text('Registered ${_dateFormat.format(s.registeredAt!)}',
                          style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class ShopStatusBadge extends StatelessWidget {
  final ShopStatus status;
  const ShopStatusBadge(this.status, {super.key});

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case ShopStatus.verified:
        return const AdminBadge(
            text: 'Verified', icon: Icons.verified_rounded, color: AppColors.tagGreenText, background: AppColors.tagGreenBg);
      case ShopStatus.unverified:
        return const AdminBadge.neutral('Unverified', icon: Icons.hourglass_empty_rounded);
      case ShopStatus.suspended:
        return const AdminBadge(
            text: 'Suspended', icon: Icons.pause_circle_outline_rounded,
            color: AppColors.tagAmberText, background: AppColors.tagAmberBg);
      case ShopStatus.deactivated:
        return const AdminBadge(
            text: 'Deactivated', icon: Icons.block_rounded, color: AppColors.tagRedText, background: AppColors.tagRedBg);
    }
  }
}
