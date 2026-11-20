import 'package:flutter/material.dart';
import '../../models/shop.dart';
import '../../services/app_mode_service.dart';
import '../../services/database_helper.dart';
import '../../theme/app_colors.dart';
import '../../widgets/empty_state.dart';
import '../shop/account/shop_dialogs.dart';

/// Screen for the Administrator to view and manage registered merchant shops.
class AdminShopsScreen extends StatefulWidget {
  const AdminShopsScreen({super.key});

  @override
  State<AdminShopsScreen> createState() => AdminShopsScreenState();
}

class AdminShopsScreenState extends State<AdminShopsScreen> {
  List<Shop> _shops = [];
  Map<int, int> _shopProductCounts = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    refreshShops();
  }

  Future<void> refreshShops() async {
    setState(() => _isLoading = true);

    try {
      final shops = await DatabaseHelper.instance.getShops();
      final Map<int, int> counts = {};

      for (final s in shops) {
        if (s.id != null) {
          final inv = await DatabaseHelper.instance.getShopInventory(s.id!);
          counts[s.id!] = inv.length;
        }
      }

      if (mounted) {
        setState(() {
          _shops = shops;
          _shopProductCounts = counts;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _enterShop(Shop shop) async {
    AppModeService.instance.switchToShop(shop);
  }

  Future<void> _deleteShop(Shop shop) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Shop Account?'),
        content: Text(
          'Are you sure you want to delete "${shop.name}"? All associated inventory and sales for this shop will be permanently deleted.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await DatabaseHelper.instance.deleteShop(shop.id!);
      await AppModeService.instance.refreshShops();
      refreshShops();
    }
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
            tooltip: 'Add Shop',
            icon: const Icon(Icons.add_business_rounded, color: AppColors.emeraldPrimary),
            onPressed: () async {
              final newShop = await CreateShopDialog.show(context);
              if (newShop != null) {
                refreshShops();
              }
            },
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
            onPressed: refreshShops,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _shops.isEmpty
              ? const Center(
                  child: EmptyStateWidget(
                    icon: Icons.storefront_outlined,
                    title: 'No shop accounts registered',
                    description: 'Create a shop account for merchants to begin stocking items and using POS.',
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _shops.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (ctx, i) {
                    final s = _shops[i];
                    final stockedCount = _shopProductCounts[s.id] ?? 0;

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
                                      s.name,
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Owner: ${s.ownerName}',
                                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline, color: AppColors.textMuted, size: 20),
                                onPressed: () => _deleteShop(s),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              if (s.location.isNotEmpty) ...[
                                const Icon(Icons.location_on_outlined, size: 14, color: AppColors.textMuted),
                                const SizedBox(width: 4),
                                Text(s.location, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                const SizedBox(width: 12),
                              ],
                              if (s.phone.isNotEmpty) ...[
                                const Icon(Icons.phone_outlined, size: 14, color: AppColors.textMuted),
                                const SizedBox(width: 4),
                                Text(s.phone, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          const Divider(height: 1, color: AppColors.borderDefault),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.borderDefault),
                                ),
                                child: Text(
                                  '$stockedCount Products Stocked',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.secondary),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppColors.borderDefault),
                                ),
                                child: Text(
                                  'Currency: ${s.currency}',
                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: s.isBranch ? const Color(0xFFF1F5F9) : const Color(0xFFF0FDFA),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: s.isBranch ? const Color(0xFFCBD5E1) : const Color(0xFF99F6E4),
                                  ),
                                ),
                                child: Text(
                                  s.isBranch ? 'Branch' : 'Main Shop',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: s.isBranch ? const Color(0xFF475569) : const Color(0xFF0F766E),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              ElevatedButton.icon(
                                onPressed: () => _enterShop(s),
                                icon: const Icon(Icons.login_rounded, size: 16),
                                label: const Text('Open Shop', style: TextStyle(fontWeight: FontWeight.w700)),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.secondary,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
