import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/product.dart';
import '../../../services/online_lookup_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/category_pill.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_auth_service.dart';
import '../../services/catalog_service.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/suggest_field.dart';

/// Pending requests for one barcode (several shops may ask for the same).
class _RequestGroup {
  final String kind;
  final String barcode;
  final List<Map<String, dynamic>> requests; // newest first

  _RequestGroup(this.kind, this.barcode, this.requests);

  Map<String, dynamic> get latest => requests.first;
  DateTime get oldest => requests.map(_created).reduce((a, b) => a.isBefore(b) ? a : b);
  List<String> get shopNames => {
        for (final r in requests)
          if (((r['shop_name'] as String?) ?? '').trim().isNotEmpty) (r['shop_name'] as String).trim(),
      }.toList();
  List<String> get notes => [
        for (final r in requests)
          if (((r['notes'] as String?) ?? '').trim().isNotEmpty) (r['notes'] as String).trim(),
      ];
  List<int> get ids => [for (final r in requests) r['id'] as int];

  static DateTime _created(Map<String, dynamic> r) =>
      DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal() ?? DateTime.now();
}

/// Products shops could not find, and corrections shops reported. New ones
/// arrive in real time. Several requests for one barcode are reviewed as one.
class ProductRequestsScreen extends StatefulWidget {
  final RequestsFeed feed;

  /// Called after a request changes the catalog.
  final VoidCallback? onDatabaseChanged;

  const ProductRequestsScreen({super.key, required this.feed, this.onDatabaseChanged});

  @override
  State<ProductRequestsScreen> createState() => _ProductRequestsScreenState();
}

class _ProductRequestsScreenState extends State<ProductRequestsScreen> {
  static const _statuses = ['pending', 'approved', 'rejected'];
  static const _kinds = {'all': 'All types', 'new': 'New products', 'correction': 'Corrections'};
  static const _rejectReasons = [
    'Already in the catalog under another barcode',
    'Not a retail product',
    'Details are incomplete or unclear',
    'Duplicate request',
  ];

  String _status = 'pending';
  String _kind = 'all';

  /// Catalog products for pending barcodes (to flag "already in catalog").
  Map<String, Product> _inCatalog = {};
  Set<String> _checkedBarcodes = {};

  final _dateFormat = DateFormat('d MMM yyyy, HH:mm');

  bool get _canEdit => AdminAuthService.instance.canEditCatalog;

  String _label(String s) => s[0].toUpperCase() + s.substring(1);

  String _err(Object e) => e.toString().replaceAll('Exception: ', '');

  void _snack(String text, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(text),
      backgroundColor: error ? AppColors.error : AppColors.tagGreenText,
    ));
  }

  static String age(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min';
    if (d.inHours < 24) return '${d.inHours} h';
    return '${d.inDays} d';
  }

  static Color ageColor(DateTime t) {
    final days = DateTime.now().difference(t).inDays;
    if (days >= 7) return AppColors.error;
    if (days >= 2) return AppColors.tagAmberText;
    return AppColors.textSecondary;
  }

  List<_RequestGroup> _groups(List<Map<String, dynamic>> pending) {
    final map = <String, _RequestGroup>{};
    for (final r in pending) {
      final kind = r['kind'] as String? ?? 'new';
      final barcode = r['barcode'] as String? ?? '';
      map.putIfAbsent('$kind|$barcode', () => _RequestGroup(kind, barcode, [])).requests.add(r);
    }
    return map.values.toList()..sort((a, b) => a.oldest.compareTo(b.oldest));
  }

  void _refreshCatalogInfo(List<_RequestGroup> groups) {
    final barcodes = {for (final g in groups) g.barcode};
    if (barcodes.difference(_checkedBarcodes).isEmpty) return;
    _checkedBarcodes = barcodes;
    CatalogService.instance.productsForBarcodes(barcodes).then((m) {
      if (mounted) setState(() => _inCatalog = m);
    }).catchError((_) {});
  }

  void _afterChange() {
    _checkedBarcodes = {}; // re-check catalog status
    widget.onDatabaseChanged?.call();
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  Future<void> _approve(_RequestGroup g) async {
    final edited = await _ReviewDialog.show(context, g.latest, existing: _inCatalog[g.barcode]);
    if (edited == null || !mounted) return;
    try {
      await CatalogService.instance.approveRequest(
        g.latest['id'] as int,
        name: edited['name'],
        brand: edited['brand'],
        category: edited['category'],
        unitSize: edited['unit_size'],
      );
      _snack(g.kind == 'correction'
          ? 'Correction applied to "${edited['name']}"'
          : '"${edited['name']}" saved to the master catalog');
      _afterChange();
    } catch (e) {
      _snack('Approval failed: ${_err(e)}', error: true);
    }
  }

  Future<void> _link(_RequestGroup g) async {
    final choice = await _LinkDialog.show(context, g.latest);
    if (choice == null || !mounted) return;
    try {
      await CatalogService.instance.linkRequest(g.latest['id'] as int, choice.$1.id!, label: choice.$2);
      _snack('Barcode ${g.barcode} now finds "${choice.$1.name}"');
      _afterChange();
    } catch (e) {
      _snack('Could not link: ${_err(e)}', error: true);
    }
  }

  Future<void> _reject(_RequestGroup g) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(g.requests.length > 1 ? 'Reject ${g.requests.length} requests?' : 'Reject request?'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('"${g.latest['name']}" (${g.barcode}). The shop${g.requests.length > 1 ? 's' : ''} will see your reason.',
                    style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final r in _rejectReasons)
                      ChoiceChip(
                        label: Text(r, style: const TextStyle(fontSize: 12)),
                        selected: reasonCtrl.text == r,
                        onSelected: (_) => setLocal(() => reasonCtrl.text = r),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: reasonCtrl,
                  maxLines: 2,
                  onChanged: (_) => setLocal(() {}),
                  decoration: const InputDecoration(labelText: 'Reason shown to the shop'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: reasonCtrl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, reasonCtrl.text.trim()),
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
              child: const Text('Reject'),
            ),
          ],
        ),
      ),
    );
    reasonCtrl.dispose();
    if (reason == null) return;
    try {
      await CatalogService.instance.rejectRequests(g.ids, reason: reason);
    } catch (e) {
      _snack('Could not reject: ${_err(e)}', error: true);
    }
  }

  Future<void> _delete(Map<String, dynamic> req) async {
    try {
      await CatalogService.instance.deleteRequest(req['id'] as int);
    } catch (e) {
      _snack('Could not delete: ${_err(e)}', error: true);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.feed,
      builder: (context, _) {
        bool kindOk(Map<String, dynamic> r) => _kind == 'all' || (r['kind'] ?? 'new') == _kind;
        final counts = {for (final s in _statuses) s: widget.feed.withStatus(s).where(kindOk).length};
        final visible = widget.feed.withStatus(_status).where(kindOk).toList();
        final groups = _status == 'pending' ? _groups(visible) : const <_RequestGroup>[];
        if (_status == 'pending') _refreshCatalogInfo(groups);
        final compact = AdminBreakpoints.isCompact(context);

        final filters = Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final s in _statuses)
              CategoryPill(
                label: _label(s),
                count: counts[s],
                isSelected: _status == s,
                selectedColor: AppColors.emeraldPrimary,
                onTap: () => setState(() => _status = s),
              ),
            const SizedBox(width: 8),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _kind,
                borderRadius: BorderRadius.circular(12),
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                items: [for (final e in _kinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) => setState(() => _kind = v ?? 'all'),
              ),
            ),
          ],
        );

        return AdminPage(
          title: 'Product Requests',
          subtitle: _backlogSummary(),
          scrollable: false,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: compact ? const EdgeInsets.fromLTRB(16, 12, 16, 4) : EdgeInsets.zero,
                child: Row(
                  children: [
                    Expanded(child: filters),
                    if (!compact)
                      const Row(
                        children: [
                          CircleAvatar(radius: 4, backgroundColor: AppColors.green),
                          SizedBox(width: 6),
                          Text('Live', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                        ],
                      ),
                  ],
                ),
              ),
              SizedBox(height: compact ? 0 : 16),
              Expanded(
                child: _placeholder(visible) ??
                    (_status == 'pending'
                        ? (compact ? _pendingCards(groups) : _pendingTable(groups))
                        : (compact ? _reviewedCards(visible) : _reviewedTable(visible))),
              ),
            ],
          ),
        );
      },
    );
  }

  /// "5 awaiting review · oldest 3 d · median review time 4.2 h (30 days)"
  String _backlogSummary() {
    if (widget.feed.isLoading) return 'Loading…';
    final groups = _groups(widget.feed.withStatus('pending'));
    final parts = <String>[
      groups.isEmpty ? 'Nothing awaiting review' : '${groups.length} awaiting review',
      if (groups.isNotEmpty) 'oldest ${age(groups.first.oldest)}',
    ];

    final since = DateTime.now().subtract(const Duration(days: 30));
    final hours = <double>[];
    for (final r in widget.feed.data ?? const <Map<String, dynamic>>[]) {
      final created = DateTime.tryParse(r['created_at'] as String? ?? '');
      final reviewed = DateTime.tryParse(r['reviewed_at'] as String? ?? '');
      if (created != null && reviewed != null && reviewed.isAfter(since)) {
        hours.add(reviewed.difference(created).inMinutes / 60);
      }
    }
    if (hours.isNotEmpty) {
      hours.sort();
      final median = hours[hours.length ~/ 2];
      parts.add('median review time '
          '${median < 1 ? '${(median * 60).round()} min' : '${median.toStringAsFixed(1)} h'} (30 days)');
    }
    parts.add('updates live');
    return parts.join(' · ');
  }

  Widget? _placeholder(List<Map<String, dynamic>> visible) {
    if (widget.feed.error != null) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load requests',
        description: '${widget.feed.error}',
        accentColor: AppColors.error,
      );
    }
    if (widget.feed.isLoading) {
      return const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary));
    }
    if (visible.isEmpty) {
      return SingleChildScrollView(
        child: EmptyStateWidget(
          icon: Icons.inbox_outlined,
          title: 'No $_status requests',
          description: _status == 'pending'
              ? 'When a shop scans a product that is not in the catalog, or reports wrong details, it appears here.'
              : 'Nothing here yet.',
          accentColor: AppColors.emeraldPrimary,
        ),
      );
    }
    return null;
  }

  Widget _kindBadge(String kind) => kind == 'correction'
      ? const AdminBadge(
          text: 'Correction', icon: Icons.edit_note_rounded,
          color: AppColors.tagVioletText, background: AppColors.tagVioletBg)
      : const AdminBadge(
          text: 'New product', icon: Icons.add_box_outlined,
          color: AppColors.emeraldPrimary, background: AppColors.shopBgLight);

  Widget _productCell(_RequestGroup g) {
    final r = g.latest;
    final brand = (r['brand'] as String?)?.trim() ?? '';
    final unit = (r['unit_size'] as String?)?.trim() ?? '';
    final cell = AdminCellText(
      r['name'] as String? ?? '',
      secondary: [brand, (r['category'] as String?) ?? '', unit].where((x) => x.isNotEmpty).join(' · '),
    );
    final notes = g.notes;
    if (notes.isEmpty) return cell;
    return Tooltip(
      message: notes.map((n) => '“$n”').join('\n'),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: cell),
          const SizedBox(width: 6),
          const Icon(Icons.sticky_note_2_outlined, size: 15, color: AppColors.amberDark),
        ],
      ),
    );
  }

  Widget _barcodeCell(_RequestGroup g) {
    final existing = _inCatalog[g.barcode];
    if (existing == null || g.kind == 'correction') return AdminCellText(g.barcode, mono: true);
    return Tooltip(
      message: 'Already in the catalog as "${existing.name}". Link it, or approve to overwrite its details.',
      child: AdminCellText(g.barcode, mono: true, secondary: 'In catalog: ${existing.name}'),
    );
  }

  Widget _shopsCell(_RequestGroup g) {
    final names = g.shopNames;
    if (g.requests.length == 1) {
      final loc = (g.latest['shop_location'] as String?)?.trim() ?? '';
      return AdminCellText(names.isEmpty ? 'Unknown shop' : names.first, secondary: loc);
    }
    return Tooltip(
      message: names.isEmpty ? 'Unregistered shops' : names.join('\n'),
      child: AdminCellText(
        '${g.requests.length} requests',
        secondary: names.isEmpty
            ? null
            : '${names.length} shop${names.length == 1 ? '' : 's'}: ${names.take(2).join(', ')}${names.length > 2 ? '…' : ''}',
      ),
    );
  }

  Widget _ageCell(_RequestGroup g) => Text(
        age(g.oldest),
        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: ageColor(g.oldest)),
      );

  List<Widget> _groupActions(_RequestGroup g) => [
        TextButton(
          onPressed: () => _reject(g),
          style: TextButton.styleFrom(foregroundColor: AppColors.error, visualDensity: VisualDensity.compact),
          child: const Text('Reject'),
        ),
        if (g.kind == 'new')
          TextButton(
            onPressed: () => _link(g),
            style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('Link'),
          ),
        const SizedBox(width: 4),
        ElevatedButton(
          onPressed: () => _approve(g),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(g.kind == 'correction' ? 'Review' : 'Approve', style: const TextStyle(fontSize: 12.5)),
        ),
      ];

  Widget _pendingTable(List<_RequestGroup> groups) {
    return AdminTable(
      expand: true,
      columns: [
        const AdminColumn('Product', flex: 4),
        const AdminColumn('Type', width: 120),
        const AdminColumn('Barcode', flex: 3),
        const AdminColumn('Requested by', flex: 3),
        const AdminColumn('Waiting', width: 64),
        if (_canEdit) const AdminColumn('', width: 250, alignEnd: true),
      ],
      rowCount: groups.length,
      onRowTap: _canEdit ? (i) => _approve(groups[i]) : null,
      cells: (i) {
        final g = groups[i];
        return [
          _productCell(g),
          _kindBadge(g.kind),
          _barcodeCell(g),
          _shopsCell(g),
          _ageCell(g),
          if (_canEdit) Row(mainAxisSize: MainAxisSize.min, children: _groupActions(g)),
        ];
      },
    );
  }

  Widget _pendingCards(List<_RequestGroup> groups) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: groups.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final g = groups[i];
        return AdminCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [_kindBadge(g.kind), const Spacer(), _ageCell(g)]),
              const SizedBox(height: 10),
              _productCell(g),
              const SizedBox(height: 8),
              _barcodeCell(g),
              const SizedBox(height: 8),
              _shopsCell(g),
              if (_canEdit) ...[
                const Divider(height: 20),
                Row(mainAxisAlignment: MainAxisAlignment.end, children: _groupActions(g)),
              ],
            ],
          ),
        );
      },
    );
  }

  static const _resolutionLabels = {
    'added': 'Added to catalog',
    'updated': 'Updated existing product',
    'corrected': 'Correction applied',
    'linked': 'Linked as extra barcode',
  };

  Widget _outcome(Map<String, dynamic> r) {
    if (r['status'] == 'approved') {
      return AdminBadge(
        text: _resolutionLabels[r['resolution']] ?? 'Approved',
        icon: Icons.check_rounded,
        color: AppColors.tagGreenText,
        background: AppColors.tagGreenBg,
      );
    }
    final reason = (r['rejection_reason'] as String?)?.trim() ?? '';
    return Tooltip(
      message: reason.isEmpty ? 'No reason given' : reason,
      child: AdminCellText('Rejected', secondary: reason.isEmpty ? null : reason),
    );
  }

  Widget _reviewedTable(List<Map<String, dynamic>> rows) {
    return AdminTable(
      expand: true,
      columns: [
        const AdminColumn('Product', flex: 4),
        const AdminColumn('Type', width: 120),
        const AdminColumn('Barcode', flex: 2),
        const AdminColumn('Shop', flex: 2),
        const AdminColumn('Outcome', flex: 3),
        const AdminColumn('Reviewed', flex: 2),
        if (_canEdit) const AdminColumn('', width: 48, alignEnd: true),
      ],
      rowCount: rows.length,
      cells: (i) {
        final r = rows[i];
        final reviewed = DateTime.tryParse(r['reviewed_at'] as String? ?? '')?.toLocal();
        final g = _RequestGroup(r['kind'] as String? ?? 'new', r['barcode'] as String? ?? '', [r]);
        return [
          _productCell(g),
          _kindBadge(g.kind),
          AdminCellText(g.barcode, mono: true),
          _shopsCell(g),
          _outcome(r),
          Text(reviewed == null ? '—' : _dateFormat.format(reviewed),
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          if (_canEdit)
            IconButton(
              tooltip: 'Delete',
              visualDensity: VisualDensity.compact,
              onPressed: () => _delete(r),
              icon: const Icon(Icons.delete_outline, color: AppColors.textMuted, size: 18),
            ),
        ];
      },
    );
  }

  Widget _reviewedCards(List<Map<String, dynamic>> rows) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, i) {
        final r = rows[i];
        final g = _RequestGroup(r['kind'] as String? ?? 'new', r['barcode'] as String? ?? '', [r]);
        return AdminCard(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _kindBadge(g.kind),
                  const Spacer(),
                  if (_canEdit)
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => _delete(r),
                      icon: const Icon(Icons.delete_outline, color: AppColors.textMuted, size: 18),
                    ),
                ],
              ),
              _productCell(g),
              const SizedBox(height: 6),
              AdminCellText(g.barcode, mono: true),
              const SizedBox(height: 8),
              _outcome(r),
            ],
          ),
        );
      },
    );
  }
}

// ── Review dialog ───────────────────────────────────────────────────────────

/// Lets the admin correct a request's details before saving it to the
/// catalog. Shows the current catalog values next to each field.
class _ReviewDialog extends StatefulWidget {
  final Map<String, dynamic> request;
  final Product? existing;
  const _ReviewDialog(this.request, this.existing);

  static Future<Map<String, String>?> show(BuildContext context, Map<String, dynamic> request, {Product? existing}) {
    return showDialog<Map<String, String>>(context: context, builder: (_) => _ReviewDialog(request, existing));
  }

  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.request['name'] as String? ?? '');
  late final _brand = TextEditingController(text: widget.request['brand'] as String? ?? '');
  late final _category = TextEditingController(text: widget.request['category'] as String? ?? '');
  late final _unitSize = TextEditingController(text: widget.request['unit_size'] as String? ?? '');
  List<String> _categories = const [];
  List<String> _brands = const [];
  bool _autoFilling = false;
  String? _note;

  bool get _isCorrection => widget.request['kind'] == 'correction';
  String get _barcode => widget.request['barcode'] as String? ?? '';

  @override
  void initState() {
    super.initState();
    Future.wait([
      CatalogService.instance.getTaxonomyNames('category'),
      CatalogService.instance.getTaxonomyNames('brand'),
    ]).then((r) {
      if (mounted) {
        setState(() {
          _categories = r[0];
          _brands = r[1];
        });
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _category.dispose();
    _unitSize.dispose();
    super.dispose();
  }

  Future<void> _autoFill() async {
    setState(() => _autoFilling = true);
    final hint = await OnlineLookupService.instance.lookupBarcode(_barcode);
    if (!mounted) return;
    setState(() {
      _autoFilling = false;
      if (hint == null) {
        _note = 'No public record found for this barcode.';
        return;
      }
      _name.text = hint.name;
      if (hint.brand != 'General') _brand.text = hint.brand;
      if (hint.unitSize != 'Standard') _unitSize.text = hint.unitSize;
      _note = 'Filled from Open Food Facts. Please check before saving.';
    });
  }

  Widget _field(String label, TextEditingController c, {String? current, List<String>? options, bool required = false}) {
    final input = options != null
        ? SuggestField(
            controller: c,
            options: options,
            hintText: label,
            icon: label == 'Brand' ? Icons.verified_outlined : Icons.category_outlined,
          )
        : TextFormField(
            controller: c,
            decoration: InputDecoration(labelText: label),
            validator: required ? (v) => (v == null || v.trim().isEmpty) ? '$label is required' : null : null,
          );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (options != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          input,
          if (current != null && current != c.text)
            Padding(
              padding: const EdgeInsets.only(top: 4, left: 4),
              child: Text('Catalog now: $current', style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final notes = (widget.request['notes'] as String?)?.trim() ?? '';
    final shop = (widget.request['shop_name'] as String?)?.trim() ?? '';
    return AlertDialog(
      title: Row(
        children: [
          Expanded(child: Text(_isCorrection ? 'Review correction' : 'Approve product')),
          TextButton.icon(
            onPressed: _autoFilling ? null : _autoFill,
            icon: _autoFilling
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.auto_awesome_rounded, size: 16),
            label: const Text('Auto-fill'),
          ),
        ],
      ),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Barcode $_barcode${shop.isNotEmpty ? ' · from $shop' : ''}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                if (notes.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.tagAmberBg, borderRadius: BorderRadius.circular(8)),
                    child: Text('Shop note: $notes', style: const TextStyle(fontSize: 12.5, color: AppColors.tagAmberText)),
                  ),
                ],
                if (!_isCorrection && existing != null) ...[
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: AppColors.tagVioletBg, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      'This barcode already finds "${existing.name}". Approving overwrites its details with these. '
                      'Cancel and use "Link" if it is simply the same product.',
                      style: const TextStyle(fontSize: 12.5, color: AppColors.tagVioletText),
                    ),
                  ),
                ],
                if (_note != null) ...[
                  const SizedBox(height: 10),
                  Text(_note!, style: const TextStyle(fontSize: 12, color: AppColors.emeraldPrimary)),
                ],
                const SizedBox(height: 14),
                _field('Product name', _name, current: existing?.name, required: true),
                _field('Brand', _brand, current: existing?.brand, options: _brands),
                _field('Category', _category, current: existing?.category, options: _categories),
                _field('Unit / package size', _unitSize, current: existing?.unitSize),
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
          child: Text(_isCorrection ? 'Apply Correction' : 'Save to Catalog'),
        ),
      ],
    );
  }
}

// ── Link dialog ─────────────────────────────────────────────────────────────

/// Pick the existing product a requested barcode belongs to.
class _LinkDialog extends StatefulWidget {
  final Map<String, dynamic> request;
  const _LinkDialog(this.request);

  static Future<(Product, String)?> show(BuildContext context, Map<String, dynamic> request) {
    return showDialog<(Product, String)>(context: context, builder: (_) => _LinkDialog(request));
  }

  @override
  State<_LinkDialog> createState() => _LinkDialogState();
}

class _LinkDialogState extends State<_LinkDialog> {
  late final _search = TextEditingController(text: widget.request['name'] as String? ?? '');
  final _label = TextEditingController();
  List<Product> _results = [];
  Product? _chosen;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _runSearch();
  }

  @override
  void dispose() {
    _search.dispose();
    _label.dispose();
    super.dispose();
  }

  Future<void> _runSearch() async {
    setState(() => _loading = true);
    try {
      final results = await CatalogService.instance.getProducts(searchQuery: _search.text, limit: 20);
      if (mounted) setState(() => _results = results);
    } catch (_) {
      // keep previous results
    }
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Link to an existing product'),
      content: SizedBox(
        width: 480,
        height: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Barcode ${widget.request['barcode']} will become an extra barcode of the product you choose, '
              'so shops scanning it find that product.',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary, height: 1.4),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _search,
              onSubmitted: (_) => _runSearch(),
              decoration: InputDecoration(
                hintText: 'Search name, brand or barcode',
                prefixIcon: const Icon(Icons.search_rounded, size: 20),
                suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward_rounded), onPressed: _runSearch),
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _results.isEmpty
                      ? const Center(child: Text('No matching products', style: TextStyle(color: AppColors.textMuted)))
                      : RadioGroup<int>(
                          groupValue: _chosen?.id,
                          onChanged: (id) => setState(() => _chosen = _results.firstWhere((p) => p.id == id)),
                          child: ListView(
                            children: [
                              for (final p in _results)
                                RadioListTile<int>(
                                  value: p.id!,
                                  dense: true,
                                  title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                  subtitle: Text('${p.brand} · ${p.unitSize} · ${p.barcode}'),
                                ),
                            ],
                          ),
                        ),
            ),
            TextField(
              controller: _label,
              decoration: const InputDecoration(labelText: 'Label (optional)', hintText: 'e.g. 6-pack, new packaging'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _chosen == null ? null : () => Navigator.pop(context, (_chosen!, _label.text.trim())),
          child: const Text('Link Barcode'),
        ),
      ],
    );
  }
}
