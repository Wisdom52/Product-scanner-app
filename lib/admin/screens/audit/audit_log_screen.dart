import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_data_service.dart';
import '../../services/catalog_service.dart' show AuditEntry;
import '../../widgets/admin_ui.dart';

/// Every change made by an administrator, newest first.
class AuditLogScreen extends StatefulWidget {
  const AuditLogScreen({super.key});

  @override
  State<AuditLogScreen> createState() => AuditLogScreenState();
}

class AuditLogScreenState extends State<AuditLogScreen> {
  static const _pageSize = 100;
  static const _types = {
    '': 'Everything',
    'product': 'Products',
    'barcode': 'Extra barcodes',
    'category': 'Categories',
    'brand': 'Brands',
    'request': 'Product requests',
    'shop': 'Shop accounts',
    'shop_note': 'Shop notes',
    'admin': 'Administrators & sign-ins',
    'invite': 'Invitations',
    'export': 'Exports & imports',
  };
  static const _periods = {7: 'Last 7 days', 30: 'Last 30 days', 90: 'Last 90 days', 0: 'All time'};

  List<AuditEntry> _entries = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = false;
  String? _error;
  String _type = '';
  int _period = 30;
  final _search = TextEditingController();
  Timer? _debounce;

  static final _time = DateFormat('d MMM yyyy, HH:mm:ss');

  @override
  void initState() {
    super.initState();
    refresh();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<List<AuditEntry>> _fetch({int? before}) => AdminDataService.instance.auditLog(
        entityType: _type,
        search: _search.text,
        since: _period == 0 ? null : DateTime.now().subtract(Duration(days: _period)),
        before: before,
        limit: _pageSize,
      );

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _fetch();
      if (mounted) {
        setState(() {
          _entries = rows;
          _hasMore = rows.length == _pageSize;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadMore() async {
    if (_entries.isEmpty) return;
    setState(() => _loadingMore = true);
    try {
      final rows = await _fetch(before: _entries.last.id);
      if (mounted) {
        setState(() {
          _entries = [..._entries, ...rows];
          _hasMore = rows.length == _pageSize;
        });
      }
    } catch (_) {}
    if (mounted) setState(() => _loadingMore = false);
  }

  static String describe(AuditEntry e) {
    const verbs = {
      'insert': 'Created',
      'update': 'Edited',
      'delete': 'Deleted',
      'trash': 'Moved to trash',
      'restore': 'Restored',
      'merge': 'Merged',
      'rename': 'Renamed',
      'approved': 'Approved',
      'rejected': 'Rejected',
      'pending': 'Reopened',
      'verified': 'Verified',
      'unverified': 'Marked unverified',
      'suspended': 'Suspended',
      'deactivated': 'Deactivated',
      'sign_in': 'Signed in',
      'mfa_enabled': 'Turned on 2FA',
      'mfa_disabled': 'Turned off 2FA',
    };
    final parts = e.action.split('.');
    final verb = parts.length > 1 ? (verbs[parts.last] ?? parts.last.replaceAll('_', ' ')) : e.action;
    final noun = switch (e.entityType) {
      'product' => 'product',
      'barcode' => 'extra barcode',
      'request' => 'request',
      'shop' => 'shop',
      'shop_note' => 'shop note',
      'admin' => parts.first == 'auth' ? '' : 'administrator',
      'invite' => 'invitation',
      'category' => 'category',
      'brand' => 'brand',
      'export' => '',
      _ => e.entityType,
    };
    if (e.entityType == 'export') return e.action.replaceAll('.', ' ').replaceAll('_', ' ');
    return noun.isEmpty ? verb : '$verb $noun';
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    return AdminPage(
      title: 'Audit Log',
      subtitle: 'Every change made by an administrator · ${_periods[_period]!.toLowerCase()}',
      scrollable: false,
      actions: [AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: refresh)],
      compactActions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded))],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: compact ? const EdgeInsets.fromLTRB(16, 12, 16, 0) : EdgeInsets.zero,
            child: Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: compact ? double.infinity : 320,
                  child: TextField(
                    controller: _search,
                    onChanged: (_) {
                      _debounce?.cancel();
                      _debounce = Timer(const Duration(milliseconds: 400), refresh);
                    },
                    decoration: const InputDecoration(
                      isDense: true,
                      fillColor: Colors.white,
                      hintText: 'Search person, item or action',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                    ),
                  ),
                ),
                _dropdown<String>(_type, _types, (v) {
                  setState(() => _type = v);
                  refresh();
                }),
                _dropdown<int>(_period, _periods, (v) {
                  setState(() => _period = v);
                  refresh();
                }),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Expanded(child: _body(compact)),
        ],
      ),
    );
  }

  Widget _dropdown<T>(T value, Map<T, String> items, ValueChanged<T> onChanged) => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppColors.borderDefault),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: value,
            borderRadius: BorderRadius.circular(12),
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
            items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) {
              if (v != null) onChanged(v);
            },
          ),
        ),
      );

  Widget _body(bool compact) {
    if (_loading) return const Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary));
    if (_error != null) {
      return EmptyStateWidget(
        icon: Icons.cloud_off_rounded,
        title: 'Could not load the audit log',
        description: _error!,
        accentColor: AppColors.error,
      );
    }
    if (_entries.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.history_rounded,
        title: 'Nothing recorded',
        description: 'No administrator changes match these filters.',
        accentColor: AppColors.emeraldPrimary,
      );
    }
    return Column(
      children: [
        Expanded(
          child: AdminTable(
            expand: true,
            columns: [
              const AdminColumn('When', width: 150),
              if (!compact) const AdminColumn('Who', flex: 3),
              const AdminColumn('Action', flex: 3),
              const AdminColumn('Item', flex: 4),
            ],
            rowCount: _entries.length,
            onRowTap: (i) => _showDetails(_entries[i]),
            cells: (i) {
              final e = _entries[i];
              final changes = e.action.endsWith('.update') ? e.changes.keys.take(3).toList() : const <String>[];
              return [
                Text(_time.format(e.createdAt), style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                if (!compact)
                  Text(e.actorEmail.isEmpty ? 'System' : e.actorEmail,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                AdminCellText(describe(e),
                    secondary: changes.isEmpty ? null : changes.map((c) => c.replaceAll('_', ' ')).join(', ')),
                AdminCellText(e.summary ?? '—', secondary: e.entityId == null ? null : '#${e.entityId}'),
              ];
            },
          ),
        ),
        if (_hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _loadingMore
                ? const CircularProgressIndicator()
                : TextButton(onPressed: _loadMore, child: const Text('Load older entries')),
          ),
      ],
    );
  }

  void _showDetails(AuditEntry e) {
    final changes = e.changes;
    const encoder = JsonEncoder.withIndent('  ');
    showAdminModal(
      context,
      maxWidth: 640,
      builder: (ctx) => Container(
        color: Colors.white,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(describe(e), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close_rounded)),
                ],
              ),
              Text('${e.actorEmail.isEmpty ? 'System' : e.actorEmail} · ${_time.format(e.createdAt)}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              const SizedBox(height: 4),
              Text('${e.summary ?? ''}  ·  ${e.entityType} ${e.entityId ?? ''}',
                  style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              const SizedBox(height: 16),
              if (e.oldData != null && e.newData != null) ...[
                const Text('CHANGES', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                const SizedBox(height: 8),
                if (changes.isEmpty) const Text('No field changed.', style: TextStyle(fontSize: 13)),
                for (final c in changes.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 130,
                          child: Text(c.key.replaceAll('_', ' '),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textSecondary)),
                        ),
                        Expanded(
                          child: Text.rich(TextSpan(children: [
                            TextSpan(
                                text: '${c.value.$1 ?? '—'}',
                                style: const TextStyle(decoration: TextDecoration.lineThrough, color: AppColors.textMuted)),
                            const TextSpan(text: '  →  '),
                            TextSpan(text: '${c.value.$2 ?? '—'}'),
                          ]), style: const TextStyle(fontSize: 13)),
                        ),
                      ],
                    ),
                  ),
              ] else ...[
                const Text('DETAILS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.textMuted)),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.surfaceContainerLow, borderRadius: BorderRadius.circular(10)),
                  child: SelectableText(
                    (e.newData ?? e.oldData) == null ? 'No details.' : encoder.convert(e.newData ?? e.oldData),
                    style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
