import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/shop.dart';
import '../../../services/remote_catalog_service.dart';
import '../../../theme/app_colors.dart';

/// Requests this shop sent to the StockPulse admin, and their answers
/// (approved, or rejected with a reason).
class ShopRequestsSheet extends StatefulWidget {
  final Shop shop;
  const ShopRequestsSheet({super.key, required this.shop});

  static Future<void> show(BuildContext context, Shop shop) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ShopRequestsSheet(shop: shop),
    );
  }

  @override
  State<ShopRequestsSheet> createState() => _ShopRequestsSheetState();
}

class _ShopRequestsSheetState extends State<ShopRequestsSheet> {
  List<ShopRequestStatus>? _items;
  String? _error;

  static final _date = DateFormat('d MMM yyyy');

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final items = await RemoteCatalogService.instance.fetchMyRequests(widget.shop);
      if (!mounted) return;
      setState(() => _items = items);
      RemoteCatalogService.instance.markAnswersSeen(widget.shop);
    } catch (e) {
      if (mounted) {
        setState(() => _error = e is OnlineUnavailableException
            ? 'You are offline. Connect to the internet to see your requests.'
            : 'Could not load your requests.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.8,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40, height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                decoration: BoxDecoration(color: AppColors.slateBorder, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 12, 4),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('My Product Requests', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Text(
                'Products you asked StockPulse to add, and details you reported as wrong.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
            ),
            const Divider(height: 1),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
        ),
      );
    }
    final items = _items;
    if (items == null) return const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary));
    if (items.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'No requests yet. When you scan a product that StockPulse doesn\'t know, you can send it for review.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.textSecondary),
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: items.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _tile(items[i]),
    );
  }

  Widget _tile(ShopRequestStatus r) {
    final (label, color, bg, icon) = switch (r.status) {
      'approved' => ('Approved', AppColors.tagGreenText, AppColors.tagGreenBg, Icons.check_circle_rounded),
      'rejected' => ('Not added', AppColors.tagRedText, AppColors.tagRedBg, Icons.cancel_rounded),
      _ => ('Waiting for review', AppColors.tagAmberText, AppColors.tagAmberBg, Icons.hourglass_top_rounded),
    };
    final detail = switch ((r.status, r.resolution)) {
      ('approved', 'linked') => 'This barcode now finds an existing catalog product. Scan it again to add it.',
      ('approved', 'corrected') => 'The catalog details were corrected. Thank you!',
      ('approved', _) => 'Now in the catalog. Scan it again to add it to your shop.',
      ('rejected', _) => (r.rejectionReason?.isNotEmpty ?? false) ? 'Reason: ${r.rejectionReason}' : null,
      _ => null,
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(r.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, size: 13, color: color),
                    const SizedBox(width: 4),
                    Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${r.kind == 'correction' ? 'Correction' : 'New product'} · ${r.barcode} · sent ${_date.format(r.createdAt)}',
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
          if (detail != null) ...[
            const SizedBox(height: 8),
            Text(detail, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.35)),
          ],
        ],
      ),
    );
  }
}
