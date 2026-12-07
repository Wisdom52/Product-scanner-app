import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/suggest_field.dart';
import '../scan/product_detail_sheet.dart';

/// Keeps the catalog clean: duplicate products, invalid barcodes, and the
/// managed category and brand names.
class DataQualityScreen extends StatefulWidget {
  final VoidCallback? onDatabaseChanged;
  const DataQualityScreen({super.key, this.onDatabaseChanged});

  @override
  State<DataQualityScreen> createState() => DataQualityScreenState();
}

class DataQualityScreenState extends State<DataQualityScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);

  List<List<Product>> _duplicates = [];
  List<(Product, String)> _barcodeIssues = [];
  List<TaxonomyEntry> _categories = [];
  List<TaxonomyEntry> _brands = [];
  bool _loading = true;
  String? _error;

  /// Product chosen to keep, per duplicate group (by first product id).
  final Map<int, int> _keep = {};

  bool get _canEdit => AdminAuthService.instance.canEditCatalog;

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        CatalogService.instance.findDuplicates(),
        CatalogService.instance.productsWithBarcodeIssues(),
        CatalogService.instance.getTaxonomy('category'),
        CatalogService.instance.getTaxonomy('brand'),
      ]);
      if (!mounted) return;
      setState(() {
        _duplicates = results[0] as List<List<Product>>;
        _barcodeIssues = results[1] as List<(Product, String)>;
        _categories = results[2] as List<TaxonomyEntry>;
        _brands = results[3] as List<TaxonomyEntry>;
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

  void _changed() {
    refresh();
    widget.onDatabaseChanged?.call();
  }

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.textPrimary,
    ));
  }

  String _err(Object e) => e.toString().replaceAll('Exception: ', '').replaceAll('PostgrestException', '');

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final issues = _duplicates.length + _barcodeIssues.length;
    return AdminPage(
      title: 'Data Quality',
      subtitle: _loading
          ? 'Checking the catalog…'
          : issues == 0
              ? 'No duplicates or barcode problems found'
              : '${_duplicates.length} possible duplicate group${_duplicates.length == 1 ? '' : 's'} · '
                  '${_barcodeIssues.length} barcode issue${_barcodeIssues.length == 1 ? '' : 's'}',
      scrollable: false,
      actions: [AdminButton(label: 'Re-check', icon: Icons.refresh_rounded, onPressed: refresh)],
      compactActions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded))],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: compact ? Colors.white : Colors.transparent,
            child: TabBar(
              controller: _tabs,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: AppColors.emeraldPrimary,
              indicatorColor: AppColors.emeraldPrimary,
              unselectedLabelColor: AppColors.textSecondary,
              labelStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              dividerColor: AppColors.borderDefault,
              tabs: [
                Tab(text: 'Duplicates (${_duplicates.length})'),
                Tab(text: 'Barcode issues (${_barcodeIssues.length})'),
                Tab(text: 'Categories (${_categories.length})'),
                Tab(text: 'Brands (${_brands.length})'),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary))
                : _error != null
                    ? EmptyStateWidget(
                        icon: Icons.cloud_off_rounded,
                        title: 'Could not check the catalog',
                        description: _error!,
                        accentColor: AppColors.error,
                        actionLabel: 'Retry',
                        actionIcon: Icons.refresh_rounded,
                        onAction: refresh,
                      )
                    : Padding(
                        padding: compact ? const EdgeInsets.symmetric(horizontal: 16) : EdgeInsets.zero,
                        child: TabBarView(
                          controller: _tabs,
                          children: [
                            _duplicatesTab(),
                            _barcodeTab(),
                            _taxonomyTab('category', _categories),
                            _taxonomyTab('brand', _brands),
                          ],
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _intro(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(text, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.45)),
      );

  // ── Duplicates ────────────────────────────────────────────────────────────

  Widget _duplicatesTab() {
    if (_duplicates.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.task_alt_rounded,
        title: 'No duplicates found',
        description: 'No two active products share the same name, brand and size.',
        accentColor: AppColors.emeraldPrimary,
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 32),
      children: [
        _intro('These products share the same name, brand and size but have different barcodes. '
            'Merging keeps one product and turns the others\' barcodes into its extra barcodes, '
            'so every shop still finds it.'),
        for (final group in _duplicates) ...[
          _duplicateGroup(group),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _duplicateGroup(List<Product> group) {
    final key = group.first.id!;
    final keepId = _keep[key] ?? group.first.id!;
    final dates = DateFormat('d MMM yyyy');
    return AdminCard(
      title: group.first.name,
      subtitle: '${group.first.brand} · ${group.first.unitSize} · ${group.length} products',
      trailing: _canEdit
          ? AdminButton(
              label: 'Merge into selected',
              icon: Icons.merge_rounded,
              primary: true,
              onPressed: () => _merge(group, keepId),
            )
          : null,
      padding: EdgeInsets.zero,
      child: RadioGroup<int>(
        groupValue: keepId,
        onChanged: (v) => setState(() => _keep[key] = v ?? keepId),
        child: Column(
          children: [
            for (final p in group)
              InkWell(
                onTap: () => ProductDetailSheet.show(context, product: p, onDeleted: _changed),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.borderSubtle))),
                  child: Row(
                    children: [
                      if (_canEdit) Radio<int>(value: p.id!),
                      const SizedBox(width: 4),
                      Expanded(flex: 3, child: AdminCellText(p.barcode, mono: true)),
                      Expanded(flex: 2, child: AdminBadge.category(p.category)),
                      Expanded(
                        flex: 2,
                        child: Text('Added ${dates.format(p.createdAt.toLocal())}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      ),
                      if (p.id == keepId)
                        const AdminBadge(
                            text: 'Keep', color: AppColors.tagGreenText, background: AppColors.tagGreenBg)
                      else
                        const AdminBadge(
                            text: 'Merge', color: AppColors.tagAmberText, background: AppColors.tagAmberBg),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _merge(List<Product> group, int keepId) async {
    final keep = group.firstWhere((p) => p.id == keepId);
    final others = [for (final p in group) if (p.id != keepId) p];
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Merge duplicates?'),
        content: Text(
          'Keep "${keep.name}" (${keep.barcode}) and merge ${others.length} duplicate${others.length == 1 ? '' : 's'} into it.\n\n'
          'Their barcodes (${others.map((p) => p.barcode).join(', ')}) become extra barcodes of the kept product.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Merge')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      for (final p in others) {
        await CatalogService.instance.mergeProducts(keepId: keepId, mergeId: p.id!);
      }
      _snack('Merged ${others.length} duplicate${others.length == 1 ? '' : 's'} into "${keep.name}"');
      _changed();
    } catch (e) {
      _snack('Merge failed: ${_err(e)}', error: true);
      _changed();
    }
  }

  // ── Barcode issues ────────────────────────────────────────────────────────

  Widget _barcodeTab() {
    if (_barcodeIssues.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.verified_rounded,
        title: 'All barcodes look valid',
        description: 'Every active product has a standard barcode with a correct check digit.',
        accentColor: AppColors.emeraldPrimary,
      );
    }
    final badDigits = _barcodeIssues.where((e) => e.$2 == 'check_digit').length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _intro('$badDigits barcode${badDigits == 1 ? ' has' : 's have'} a wrong check digit (almost always a typo, so shops '
            'scanning the real product won\'t find it). The rest are non-standard codes, which are fine for '
            'shop-internal items.'),
        Expanded(
          child: AdminTable(
            expand: true,
            columns: [
              const AdminColumn('Product', flex: 4),
              const AdminColumn('Barcode', flex: 3),
              const AdminColumn('Issue', flex: 3),
              if (_canEdit) const AdminColumn('', width: 150, alignEnd: true),
            ],
            rowCount: _barcodeIssues.length,
            onRowTap: (i) => ProductDetailSheet.show(context, product: _barcodeIssues[i].$1, onDeleted: _changed),
            cells: (i) {
              final (p, issue) = _barcodeIssues[i];
              return [
                AdminCellText(p.name, secondary: p.brand),
                AdminCellText(p.barcode, mono: true),
                issue == 'check_digit'
                    ? const AdminBadge(
                        text: 'Wrong check digit', icon: Icons.warning_amber_rounded,
                        color: AppColors.tagAmberText, background: AppColors.tagAmberBg)
                    : const AdminBadge.neutral('Non-standard code', icon: Icons.info_outline_rounded),
                if (_canEdit)
                  TextButton.icon(
                    onPressed: () => _fixBarcode(p),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Fix barcode'),
                  ),
              ];
            },
          ),
        ),
      ],
    );
  }

  Future<void> _fixBarcode(Product p) async {
    final controller = TextEditingController(text: p.barcode);
    var keepOld = false;
    final result = await showDialog<(String, bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Correct barcode'),
          content: SizedBox(
            width: 400,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                TextField(
                  controller: controller,
                  autofocus: true,
                  style: const TextStyle(fontFamily: 'monospace'),
                  decoration: const InputDecoration(labelText: 'Correct barcode'),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: keepOld,
                  onChanged: (v) => setLocal(() => keepOld = v ?? false),
                  title: const Text('Keep the old barcode as an extra barcode', style: TextStyle(fontSize: 13)),
                  subtitle: const Text('Only if real packs carry the old code too.', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, (controller.text.trim(), keepOld)),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    if (result == null) return;
    try {
      await CatalogService.instance.changeBarcode(p, result.$1, keepOld: result.$2);
      _snack('Barcode updated');
      _changed();
    } catch (e) {
      _snack(_err(e), error: true);
    }
  }

  // ── Categories & brands ───────────────────────────────────────────────────

  /// Simplified spelling used to spot near-duplicates ("Beverage" vs "beverages").
  static String _norm(String s) {
    var n = s.toLowerCase().replaceAll('&', 'and').replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (n.endsWith('s')) n = n.substring(0, n.length - 1);
    return n;
  }

  Widget _taxonomyTab(String kind, List<TaxonomyEntry> entries) {
    final label = kind == 'brand' ? 'brand' : 'category';
    final byNorm = <String, List<TaxonomyEntry>>{};
    for (final e in entries) {
      byNorm.putIfAbsent(_norm(e.name), () => []).add(e);
    }
    final similarCount = byNorm.values.where((v) => v.length > 1).length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: _intro(similarCount > 0
                  ? '$similarCount group${similarCount == 1 ? '' : 's'} of similar ${label == 'brand' ? 'brands' : 'categories'} '
                      'found. Rename one to the other\'s exact name to merge them.'
                  : 'Renaming updates every product. Renaming to an existing name merges the two.'),
            ),
            if (_canEdit) ...[
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: AdminButton(
                  label: 'Add $label',
                  icon: Icons.add_rounded,
                  onPressed: () => _addTaxonomy(kind),
                ),
              ),
            ],
          ],
        ),
        Expanded(
          child: AdminTable(
            expand: true,
            columns: [
              AdminColumn(kind == 'brand' ? 'Brand' : 'Category', flex: 4),
              const AdminColumn('Products', flex: 1),
              const AdminColumn('', flex: 3),
              if (_canEdit) const AdminColumn('', width: 96, alignEnd: true),
            ],
            rowCount: entries.length,
            empty: EmptyStateWidget(
              icon: Icons.category_outlined,
              title: 'No ${label == 'brand' ? 'brands' : 'categories'} yet',
              description: 'They are added automatically when products are saved.',
              accentColor: AppColors.emeraldPrimary,
            ),
            cells: (i) {
              final e = entries[i];
              final similar = [for (final o in byNorm[_norm(e.name)]!) if (o.id != e.id) o.name];
              return [
                Text(e.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                Text('${e.productCount}', style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                similar.isEmpty
                    ? (e.productCount == 0
                        ? const AdminBadge.neutral('Unused')
                        : const SizedBox.shrink())
                    : AdminBadge(
                        text: 'Similar to ${similar.join(', ')}',
                        icon: Icons.call_merge_rounded,
                        color: AppColors.tagAmberText,
                        background: AppColors.tagAmberBg,
                      ),
                if (_canEdit)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Rename or merge',
                        visualDensity: VisualDensity.compact,
                        onPressed: () => _renameTaxonomy(kind, e, entries),
                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppColors.textSecondary),
                      ),
                      IconButton(
                        tooltip: e.productCount == 0 ? 'Delete' : 'In use: rename or merge it instead',
                        visualDensity: VisualDensity.compact,
                        onPressed: e.productCount == 0 ? () => _deleteTaxonomy(kind, e) : null,
                        icon: Icon(Icons.delete_outline_rounded, size: 18,
                            color: e.productCount == 0 ? AppColors.error : AppColors.borderMedium),
                      ),
                    ],
                  ),
              ];
            },
          ),
        ),
      ],
    );
  }

  Future<String?> _askName(String title, {String initial = '', List<String> options = const [], String? note}) async {
    final controller = TextEditingController(text: initial);
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (note != null) ...[
                Text(note, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4)),
                const SizedBox(height: 12),
              ],
              SuggestField(controller: controller, options: options, hintText: 'Name', icon: Icons.label_outline_rounded),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, controller.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    controller.dispose();
    return (value == null || value.isEmpty) ? null : value;
  }

  Future<void> _addTaxonomy(String kind) async {
    final name = await _askName('Add ${kind == 'brand' ? 'brand' : 'category'}');
    if (name == null) return;
    try {
      await CatalogService.instance.addTaxonomy(kind, name);
      _changed();
    } catch (e) {
      _snack('Could not add: it may already exist (${_err(e)})', error: true);
    }
  }

  Future<void> _renameTaxonomy(String kind, TaxonomyEntry e, List<TaxonomyEntry> all) async {
    final name = await _askName(
      'Rename "${e.name}"',
      initial: e.name,
      options: [for (final o in all) if (o.id != e.id) o.name],
      note: 'Used by ${e.productCount} product${e.productCount == 1 ? '' : 's'}. '
          'Choosing an existing name merges "${e.name}" into it.',
    );
    if (name == null || name == e.name) return;
    try {
      final n = await CatalogService.instance.renameTaxonomy(kind, e.name, name);
      _snack('Updated $n product${n == 1 ? '' : 's'}');
      _changed();
    } catch (err) {
      _snack('Rename failed: ${_err(err)}', error: true);
    }
  }

  Future<void> _deleteTaxonomy(String kind, TaxonomyEntry e) async {
    try {
      await CatalogService.instance.deleteTaxonomy(kind, e.id);
      _changed();
    } catch (err) {
      _snack('Could not delete: ${_err(err)}', error: true);
    }
  }
}
