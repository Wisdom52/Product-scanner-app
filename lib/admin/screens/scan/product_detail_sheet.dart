import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/barcode_strip.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../utils/barcode_check.dart';
import '../../widgets/admin_ui.dart';

/// Product details: fields, extra barcodes and change history.
/// Bottom sheet on phones, dialog on larger screens.
class ProductDetailSheet extends StatefulWidget {
  final Product product;
  final VoidCallback? onEdited;
  final VoidCallback? onDeleted;

  const ProductDetailSheet({
    super.key,
    required this.product,
    this.onEdited,
    this.onDeleted,
  });

  static Future<void> show(
    BuildContext context, {
    required Product product,
    VoidCallback? onEdited,
    VoidCallback? onDeleted,
  }) {
    return showAdminModal(
      context,
      maxWidth: 620,
      builder: (ctx) => ProductDetailSheet(
        product: product,
        onEdited: onEdited,
        onDeleted: onDeleted,
      ),
    );
  }

  @override
  State<ProductDetailSheet> createState() => _ProductDetailSheetState();
}

class _ProductDetailSheetState extends State<ProductDetailSheet> {
  late Product _product = widget.product;
  List<ExtraBarcode> _extra = [];
  List<AuditEntry> _history = [];
  bool _loading = true;
  bool _changed = false;

  static final _time = DateFormat('d MMM yyyy, HH:mm');

  bool get _canEdit => AdminAuthService.instance.canEditCatalog;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final id = _product.id;
    if (id == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final results = await Future.wait([
        CatalogService.instance.getExtraBarcodes(id),
        CatalogService.instance.getProductHistory(id),
        CatalogService.instance.getProductById(id),
      ]);
      if (!mounted) return;
      setState(() {
        _extra = results[0] as List<ExtraBarcode>;
        _history = results[1] as List<AuditEntry>;
        _product = (results[2] as Product?) ?? _product;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _markChanged() {
    _changed = true;
    _load();
  }

  void _close() {
    Navigator.of(context).pop();
    if (_changed) widget.onDeleted?.call(); // refresh lists
  }

  void _snack(String text, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.textPrimary,
    ));
  }

  Future<void> _confirmTrash() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Move to trash?'),
        content: Text(
          'Shops will stop finding "${_product.name}". You can restore it later from Catalog → Trash. '
          'Every change is kept in the history.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Move to Trash'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _product.id == null) return;
    try {
      await CatalogService.instance.trashProducts([_product.id!]);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onDeleted?.call();
      _snack('Moved "${_product.name}" to the trash');
    } catch (e) {
      _snack('Could not move to trash: $e', error: true);
    }
  }

  Future<void> _restoreFromTrash() async {
    try {
      await CatalogService.instance.restoreProducts([_product.id!]);
      _snack('Restored "${_product.name}"');
      _markChanged();
    } catch (e) {
      _snack('Could not restore: $e', error: true);
    }
  }

  Future<void> _addExtraBarcode() async {
    final codeCtrl = TextEditingController();
    final labelCtrl = TextEditingController();
    final result = await showDialog<(String, String)>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add extra barcode'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Another barcode that should find this same product, e.g. a multipack or a new packaging run.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: codeCtrl,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Barcode', prefixIcon: Icon(Icons.qr_code, size: 18)),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Label (optional)', hintText: 'e.g. 6-pack, Carton of 24'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, (codeCtrl.text.trim(), labelCtrl.text.trim())),
            child: const Text('Add Barcode'),
          ),
        ],
      ),
    );
    codeCtrl.dispose();
    labelCtrl.dispose();
    if (result == null || result.$1.isEmpty || _product.id == null) return;
    try {
      await CatalogService.instance.addExtraBarcode(_product.id!, result.$1, label: result.$2);
      _markChanged();
    } catch (e) {
      _snack(e.toString().replaceAll('Exception: ', ''), error: true);
    }
  }

  Future<void> _removeExtraBarcode(ExtraBarcode b) async {
    try {
      await CatalogService.instance.removeExtraBarcode(b.barcode);
      _markChanged();
    } catch (e) {
      _snack('Could not remove barcode: $e', error: true);
    }
  }

  Future<void> _restoreVersion(AuditEntry e) async {
    final old = e.oldData;
    if (old == null || _product.id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore this version?'),
        content: Text(
          'Name, brand, category and size go back to how they were before the change on '
          '${_time.format(e.createdAt)}:\n\n'
          '${old['name']} · ${old['brand']} · ${old['category']} · ${old['unit_size']}',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Restore')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await CatalogService.instance.restoreVersion(_product.id!, old);
      _snack('Restored the earlier version');
      _markChanged();
    } catch (err) {
      _snack('Could not restore: $err', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final barcodeNote = BarcodeCheck.message(_product.barcode);

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: compact ? const BorderRadius.vertical(top: Radius.circular(24)) : null,
      ),
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.9),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (compact)
              Center(
                child: Container(
                  width: 44, height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(color: AppColors.borderDefault, borderRadius: BorderRadius.circular(2)),
                ),
              ),
            Row(
              children: [
                _product.isDeleted
                    ? const AdminBadge(
                        text: 'IN TRASH', icon: Icons.delete_outline_rounded,
                        color: AppColors.tagRedText, background: AppColors.tagRedBg)
                    : const AdminBadge(
                        text: 'IN CATALOG', icon: Icons.check_circle_rounded,
                        color: AppColors.tagGreenText, background: AppColors.tagGreenBg),
                const Spacer(),
                IconButton(onPressed: _close, icon: const Icon(Icons.close_rounded, color: AppColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 6),
            Text(_product.name,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.textPrimary, letterSpacing: -0.4)),
            const SizedBox(height: 14),
            BarcodeStrip(barcode: _product.barcode),
            if (barcodeNote != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Row(children: [
                  const Icon(Icons.warning_amber_rounded, size: 14, color: AppColors.tagAmberText),
                  const SizedBox(width: 6),
                  Expanded(child: Text(barcodeNote, style: const TextStyle(fontSize: 11.5, color: AppColors.tagAmberText))),
                ]),
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.borderSubtle),
              ),
              child: Column(
                children: [
                  _infoRow('Brand', _product.brand, Icons.verified_outlined),
                  const Divider(height: 18, color: AppColors.borderDefault),
                  _infoRow('Category', _product.category, Icons.category_outlined),
                  const Divider(height: 18, color: AppColors.borderDefault),
                  _infoRow('Unit / package size', _product.unitSize, Icons.scale_outlined),
                  const Divider(height: 18, color: AppColors.borderDefault),
                  _infoRow('Added', _time.format(_product.createdAt.toLocal()), Icons.event_outlined),
                ],
              ),
            ),

            const SizedBox(height: 20),
            _sectionTitle('Extra barcodes',
                trailing: _canEdit && !_product.isDeleted
                    ? TextButton.icon(
                        onPressed: _addExtraBarcode,
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Add'),
                      )
                    : null),
            if (_loading)
              const LinearProgressIndicator(minHeight: 2)
            else if (_extra.isEmpty)
              const Text('None. Shops find this product by its main barcode only.',
                  style: TextStyle(fontSize: 12.5, color: AppColors.textMuted))
            else
              for (final b in _extra)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Row(
                    children: [
                      const Icon(Icons.qr_code_2_rounded, size: 16, color: AppColors.textMuted),
                      const SizedBox(width: 8),
                      Text(b.barcode, style: const TextStyle(fontFamily: 'monospace', fontSize: 13, fontWeight: FontWeight.w600)),
                      if (b.label.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Flexible(child: AdminBadge.neutral(b.label)),
                      ],
                      const Spacer(),
                      if (_canEdit)
                        IconButton(
                          tooltip: 'Remove',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => _removeExtraBarcode(b),
                          icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.textMuted),
                        ),
                    ],
                  ),
                ),

            const SizedBox(height: 20),
            _sectionTitle('Change history'),
            if (_loading)
              const LinearProgressIndicator(minHeight: 2)
            else if (_history.isEmpty)
              const Text('No recorded changes yet.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted))
            else
              for (final e in _history) _historyRow(e),

            const SizedBox(height: 22),
            if (_canEdit)
              Row(
                children: [
                  if (_product.isDeleted)
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _restoreFromTrash,
                        icon: const Icon(Icons.restore_from_trash_rounded, size: 18),
                        label: const Text('Restore from Trash'),
                      ),
                    )
                  else ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _confirmTrash,
                        icon: const Icon(Icons.delete_outline, color: AppColors.error, size: 18),
                        label: const Text('Move to Trash', style: TextStyle(color: AppColors.error)),
                        style: OutlinedButton.styleFrom(side: const BorderSide(color: AppColors.errorBg)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onEdited?.call();
                        },
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        label: const Text('Edit Product'),
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _sectionTitle(String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          children: [
            Text(text.toUpperCase(),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textMuted, letterSpacing: 0.6)),
            const Spacer(),
            if (trailing != null) trailing,
          ],
        ),
      );

  static const _actionLabels = {
    'product.insert': 'Created',
    'product.update': 'Edited',
    'product.trash': 'Moved to trash',
    'product.restore': 'Restored',
    'product.delete': 'Deleted permanently',
    'product.merge': 'Merged a duplicate into this product',
  };

  Widget _historyRow(AuditEntry e) {
    final changes = e.action == 'product.update' ? e.changes : const <String, (Object?, Object?)>{};
    final canRestore = _canEdit && e.action == 'product.update' && e.oldData != null &&
        changes.keys.any((k) => const {'name', 'brand', 'category', 'unit_size'}.contains(k));
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.borderSubtle),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  e.action == 'product.merge' ? (e.summary ?? 'Merged') : (_actionLabels[e.action] ?? e.action),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              if (canRestore)
                TextButton(
                  onPressed: () => _restoreVersion(e),
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                  child: const Text('Restore this version'),
                ),
            ],
          ),
          Text('${e.actorEmail.isEmpty ? 'System' : e.actorEmail} · ${_time.format(e.createdAt)}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
          for (final c in changes.entries)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: '${c.key.replaceAll('_', ' ')}: ',
                      style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                  TextSpan(text: '${c.value.$1 ?? '—'}',
                      style: const TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textMuted)),
                  const TextSpan(text: '  →  '),
                  TextSpan(text: '${c.value.$2 ?? '—'}', style: const TextStyle(color: AppColors.textPrimary)),
                ]),
                style: const TextStyle(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _infoRow(String label, String value, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.emeraldPrimary),
        const SizedBox(width: 10),
        Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500, color: AppColors.textSecondary)),
        const SizedBox(width: 12),
        Expanded(
          child: Text(value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: AppColors.textPrimary)),
        ),
      ],
    );
  }
}
