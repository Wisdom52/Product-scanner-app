import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/catalog_service.dart';

/// Read-only directory of registered merchant shops.
///
/// Shows administrative details only: name, owner, contact, location,
/// currency, branch count, registration / last-active dates, and how many
/// product requests each shop has sent. The admin cannot open a shop or see
/// its sales, stock, prices, customers, debts or expenses — those never leave
/// the shop's phone.
class AdminShopsScreen extends StatefulWidget {
  const AdminShopsScreen({super.key});

  @override
  State<AdminShopsScreen> createState() => AdminShopsScreenState();
}

class AdminShopsScreenState extends State<AdminShopsScreen> {
  List<Map<String, dynamic>> _shops = [];
  Map<String, int> _requestCounts = {};
  bool _isLoading = true;
  String? _error;

  final _dateFormat = DateFormat('dd MMM yyyy');

  @override
  void initState() {
    super.initState();
    refreshShops();
  }

  Future<void> refreshShops() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final shops = await CatalogService.instance.getShops();
      final counts = await CatalogService.instance.getRequestCountsByShop();
      if (mounted) {
        setState(() {
          _shops = shops;
          _requestCounts = counts;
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

  String _date(dynamic iso) {
    final d = DateTime.tryParse(iso as String? ?? '')?.toLocal();
    return d == null ? '—' : _dateFormat.format(d);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Registered Merchant Shops',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
            ),
            Text(
              '${_shops.length} shop accounts registered',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
            onPressed: refreshShops,
          ),
        ],
      ),
      body: Column(
        children: [
          // Privacy notice
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.shopBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCCFBF1)),
            ),
            child: const Row(
              children: [
                Icon(Icons.privacy_tip_outlined, color: AppColors.emeraldPrimary, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Directory details only. Each shop\'s sales, stock, customers and finances stay private on its own device.',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF0F766E)),
                  ),
                ),
              ],
            ),
          ),
          Expanded(child: _buildBody()),
        ],
      ),
    );
  }

  Widget _buildBody() {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load shops',
        description: _error!,
        accentColor: AppColors.error,
        actionLabel: 'Retry',
        onAction: refreshShops,
      );
    }
    if (_shops.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.storefront_outlined,
        title: 'No shops registered yet',
        description: 'Shops appear here once a merchant signs in to the StockPulse mobile app while online.',
        accentColor: AppColors.emeraldPrimary,
      );
    }

    return RefreshIndicator(
      onRefresh: refreshShops,
      child: ListView.separated(
        padding: const EdgeInsets.all(16),
        itemCount: _shops.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (ctx, i) => _shopCard(_shops[i]),
      ),
    );
  }

  Widget _shopCard(Map<String, dynamic> s) {
    final name = s['name'] as String? ?? '';
    final owner = s['owner_name'] as String? ?? '';
    final location = s['location'] as String? ?? '';
    final phone = s['phone'] as String? ?? '';
    final currency = s['currency'] as String? ?? '';
    final branches = s['branch_count'] as int? ?? 0;
    final requests = _requestCounts[s['id'] as String] ?? 0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: AppColors.tagVioletBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.storefront_rounded, color: AppColors.secondary, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Owner: $owner',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              if (location.isNotEmpty) _meta(Icons.location_on_outlined, location),
              if (phone.isNotEmpty) _meta(Icons.phone_outlined, phone),
              _meta(Icons.event_outlined, 'Registered ${_date(s['registered_at'])}'),
              _meta(Icons.schedule_rounded, 'Last active ${_date(s['last_seen_at'])}'),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.borderDefault),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _chip('$branches Branch${branches == 1 ? '' : 'es'}', AppColors.secondary, FontWeight.w700),
              _chip('Currency: $currency', AppColors.textSecondary, FontWeight.w600),
              _chip('$requests Product Request${requests == 1 ? '' : 's'}', AppColors.emeraldPrimary, FontWeight.w700),
            ],
          ),
        ],
      ),
    );
  }

  Widget _meta(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: AppColors.textMuted),
        const SizedBox(width: 4),
        Text(text, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
      ],
    );
  }

  Widget _chip(String text, Color color, FontWeight weight) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Text(text, style: TextStyle(fontSize: 11, fontWeight: weight, color: color)),
    );
  }
}
