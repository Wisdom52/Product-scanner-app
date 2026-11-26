import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/category_pill.dart';
import '../../../widgets/empty_state.dart';
import '../../services/catalog_service.dart';

/// Products that shops scanned but could not find in the master catalog.
/// New requests appear here in real time; the admin reviews, optionally
/// corrects the details, and approves (adds to catalog) or rejects them.
class ProductRequestsScreen extends StatefulWidget {
  const ProductRequestsScreen({super.key});

  static Future<void> show(BuildContext context) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ProductRequestsScreen()),
    );
  }

  @override
  State<ProductRequestsScreen> createState() => _ProductRequestsScreenState();
}

class _ProductRequestsScreenState extends State<ProductRequestsScreen> {
  static const _filters = ['pending', 'approved', 'rejected'];
  String _status = 'pending';
  late final Stream<List<Map<String, dynamic>>> _stream = CatalogService.instance.watchRequests();

  final _dateFormat = DateFormat('dd MMM yyyy, HH:mm');

  String _label(String s) => s[0].toUpperCase() + s.substring(1);

  Future<void> _approve(Map<String, dynamic> req) async {
    final edited = await _ApproveDialog.show(context, req);
    if (edited == null || !mounted) return;
    try {
      await CatalogService.instance.approveRequest(
        req['id'] as int,
        name: edited['name'],
        brand: edited['brand'],
        category: edited['category'],
        unitSize: edited['unit_size'],
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('"${edited['name']}" added to the master catalog'),
          backgroundColor: AppColors.tagGreenText,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Approval failed: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _reject(Map<String, dynamic> req) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject Request?'),
        content: Text('"${req['name']}" (${req['barcode']}) will not be added to the catalog.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Reject'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await CatalogService.instance.rejectRequest(req['id'] as int);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not reject: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> req) async {
    try {
      await CatalogService.instance.deleteRequest(req['id'] as int);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not delete: $e'), backgroundColor: AppColors.error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _stream,
      builder: (context, snap) {
        final all = snap.data ?? const [];
        final counts = {for (final f in _filters) f: all.where((r) => r['status'] == f).length};
        final visible = all.where((r) => r['status'] == _status).toList();

        return Scaffold(
          backgroundColor: Colors.white,
          appBar: AppBar(
            backgroundColor: Colors.white,
            elevation: 0,
            iconTheme: const IconThemeData(color: AppColors.textPrimary),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Product Requests',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                Text(
                  '${counts['pending']} awaiting review · live',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          body: Column(
            children: [
              SizedBox(
                height: 48,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  children: [
                    for (final f in _filters) ...[
                      CategoryPill(
                        label: _label(f),
                        count: counts[f],
                        isSelected: _status == f,
                        selectedColor: AppColors.emeraldPrimary,
                        onTap: () => setState(() => _status = f),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              Expanded(child: _buildBody(snap, visible)),
            ],
          ),
        );
      },
    );
  }

  Widget _buildBody(AsyncSnapshot<List<Map<String, dynamic>>> snap, List<Map<String, dynamic>> visible) {
    if (snap.hasError) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load requests',
        description: '${snap.error}',
        accentColor: AppColors.error,
      );
    }
    if (!snap.hasData) {
      return const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary));
    }
    if (visible.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.inbox_outlined,
        title: 'No $_status requests',
        description: _status == 'pending'
            ? 'When a shop scans a product that is not in the catalog, its request will appear here.'
            : 'Nothing here yet.',
        accentColor: AppColors.emeraldPrimary,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: visible.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) => _requestCard(visible[i]),
    );
  }

  Widget _requestCard(Map<String, dynamic> r) {
    final created = DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal();
    final shopName = (r['shop_name'] as String?)?.trim() ?? '';
    final shopPhone = (r['shop_phone'] as String?)?.trim() ?? '';
    final shopLocation = (r['shop_location'] as String?)?.trim() ?? '';
    final notes = (r['notes'] as String?)?.trim() ?? '';
    final status = r['status'] as String? ?? 'pending';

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
                  color: AppColors.shopBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.inventory_2_rounded, color: AppColors.emeraldPrimary, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r['name'] as String? ?? '',
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${r['brand']} · ${r['category']} · ${r['unit_size']}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              if (status != 'pending')
                IconButton(
                  tooltip: 'Delete',
                  icon: const Icon(Icons.delete_outline, color: AppColors.textMuted, size: 20),
                  onPressed: () => _delete(r),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _meta(Icons.qr_code_rounded, r['barcode'] as String? ?? ''),
              if (shopName.isNotEmpty) _meta(Icons.storefront_outlined, shopName),
              if (shopLocation.isNotEmpty) _meta(Icons.location_on_outlined, shopLocation),
              if (shopPhone.isNotEmpty) _meta(Icons.phone_outlined, shopPhone),
              if (created != null) _meta(Icons.schedule_rounded, _dateFormat.format(created)),
            ],
          ),
          if (notes.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AppColors.borderDefault),
              ),
              child: Text(
                'Note: $notes',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary, height: 1.4),
              ),
            ),
          ],
          if (status == 'pending') ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: AppColors.borderDefault),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _reject(r),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Reject', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.errorBg),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () => _approve(r),
                    icon: const Icon(Icons.check_rounded, size: 18),
                    label: const Text('Review & Approve', style: TextStyle(fontWeight: FontWeight.w700)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.emeraldPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
              ],
            ),
          ],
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
}

/// Lets the admin correct a request's details before adding it to the catalog.
class _ApproveDialog extends StatefulWidget {
  final Map<String, dynamic> request;
  const _ApproveDialog(this.request);

  static Future<Map<String, String>?> show(BuildContext context, Map<String, dynamic> request) {
    return showDialog<Map<String, String>>(context: context, builder: (_) => _ApproveDialog(request));
  }

  @override
  State<_ApproveDialog> createState() => _ApproveDialogState();
}

class _ApproveDialogState extends State<_ApproveDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.request['name'] as String? ?? '');
  late final _brand = TextEditingController(text: widget.request['brand'] as String? ?? '');
  late final _category = TextEditingController(text: widget.request['category'] as String? ?? '');
  late final _unitSize = TextEditingController(text: widget.request['unit_size'] as String? ?? '');

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _category.dispose();
    _unitSize.dispose();
    super.dispose();
  }

  Widget _field(String label, TextEditingController c, {bool required = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: c,
        decoration: InputDecoration(labelText: label),
        validator: required ? (v) => (v == null || v.trim().isEmpty) ? '$label is required' : null : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Approve Product'),
      content: SizedBox(
        width: 380,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Barcode ${widget.request['barcode']}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                _field('Product Name', _name, required: true),
                _field('Brand', _brand),
                _field('Category', _category),
                _field('Unit / Package Size', _unitSize),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(context, {
              'name': _name.text.trim(),
              'brand': _brand.text.trim(),
              'category': _category.text.trim(),
              'unit_size': _unitSize.text.trim(),
            });
          },
          style: ElevatedButton.styleFrom(backgroundColor: AppColors.emeraldPrimary, foregroundColor: Colors.white),
          child: const Text('Add to Catalog'),
        ),
      ],
    );
  }
}
