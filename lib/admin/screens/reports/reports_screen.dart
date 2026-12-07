import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_data_service.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/charts.dart';
import '../main_shell.dart' show AdminPages;

/// How well the catalog serves shops, how fast requests are handled, and how
/// the catalog and shop base grow. Built only from catalog lookups, requests
/// and directory data — never from shop sales or stock.
class ReportsScreen extends StatefulWidget {
  /// Navigate to another portal page (Data Quality, Requests, ...).
  final void Function(int page)? onNavigateTab;
  const ReportsScreen({super.key, this.onNavigateTab});

  @override
  State<ReportsScreen> createState() => ReportsScreenState();
}

class ReportsScreenState extends State<ReportsScreen> {
  int _days = 30;
  Map<String, dynamic>? _report;
  bool _loading = true;
  String? _error;
  bool _coverageAsTable = false;
  bool _growthAsTable = false;

  static final _num = NumberFormat.decimalPattern();

  @override
  void initState() {
    super.initState();
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await AdminDataService.instance.report(days: _days);
      if (mounted) {
        setState(() {
          _report = r;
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

  Map<String, dynamic> _map(String k) => ((_report?[k] as Map?) ?? const {}).cast<String, dynamic>();
  List<Map<String, dynamic>> _list(dynamic v) =>
      [for (final e in (v as List? ?? const [])) (e as Map).cast<String, dynamic>()];
  int _int(Map<String, dynamic> m, String k) => (m[k] as num?)?.toInt() ?? 0;

  String _hours(num? h) {
    if (h == null) return '—';
    if (h < 1) return '${(h * 60).round()} min';
    if (h < 48) return '${h.toStringAsFixed(1)} h';
    return '${(h / 24).toStringAsFixed(1)} days';
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final period = SegmentedButton<int>(
      segments: const [
        ButtonSegment(value: 7, label: Text('7 days')),
        ButtonSegment(value: 30, label: Text('30 days')),
        ButtonSegment(value: 90, label: Text('90 days')),
      ],
      selected: {_days},
      showSelectedIcon: false,
      onSelectionChanged: (s) {
        setState(() => _days = s.first);
        refresh();
      },
    );

    return AdminPage(
      title: 'Reports',
      subtitle: 'Catalog coverage, request handling and growth · last $_days days',
      onRefresh: refresh,
      actions: [period, AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: refresh)],
      compactActions: [IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded))],
      body: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
            )
          : _error != null
              ? EmptyStateWidget(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load reports',
                  description: _error!,
                  accentColor: AppColors.error,
                  actionLabel: 'Retry',
                  actionIcon: Icons.refresh_rounded,
                  onAction: refresh,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact) ...[period, const SizedBox(height: 16)],
                    _kpis(compact),
                    const SizedBox(height: 16),
                    AdminSplit(primary: _coverageCard(), secondary: _requestsCard(), primaryFlex: 3, secondaryFlex: 2),
                    const SizedBox(height: 16),
                    _missingCard(compact),
                    const SizedBox(height: 16),
                    AdminSplit(primary: _growthCard(), secondary: _shopsCard(), primaryFlex: 3, secondaryFlex: 2),
                    const SizedBox(height: 16),
                    _qualityCard(),
                  ],
                ),
    );
  }

  // ── KPIs ──────────────────────────────────────────────────────────────────

  Widget _kpis(bool compact) {
    final cov = _map('coverage');
    final hits = _int(cov, 'hits'), misses = _int(cov, 'misses');
    final total = hits + misses;
    final req = _map('requests');
    final shops = _map('shops');
    final catalog = _map('catalog');
    return AdminGrid(
      minTileWidth: compact ? 150 : 210,
      maxColumns: 4,
      spacing: compact ? 12 : 16,
      children: [
        KpiCard(
          dense: compact,
          label: 'Catalog coverage',
          value: total == 0 ? '—' : '${(hits * 100 / total).round()}%',
          footnote: total == 0 ? 'No online lookups yet' : '${_num.format(hits)} of ${_num.format(total)} lookups found',
          icon: Icons.travel_explore_rounded,
          color: AppColors.emeraldPrimary,
        ),
        KpiCard(
          dense: compact,
          label: 'Median review time',
          value: _hours(req['median_review_hours'] as num?),
          footnote: '${_int(req, 'pending')} requests waiting now',
          icon: Icons.timer_outlined,
          color: AppColors.tagVioletText,
          onTap: () => widget.onNavigateTab?.call(AdminPages.requests),
        ),
        KpiCard(
          dense: compact,
          label: 'Active shops (7 days)',
          value: '${_int(shops, 'active_7d')}',
          footnote: 'of ${_int(shops, 'total')} registered · ${_int(shops, 'new_in_period')} new',
          icon: Icons.storefront_rounded,
          color: AppColors.amberDark,
          onTap: () => widget.onNavigateTab?.call(AdminPages.shops),
        ),
        KpiCard(
          dense: compact,
          label: 'Catalog products',
          value: _num.format(_int(catalog, 'active')),
          footnote: '+${_num.format(_int(catalog, 'added'))} in the last $_days days',
          icon: Icons.inventory_2_rounded,
          color: AppColors.green,
          onTap: () => widget.onNavigateTab?.call(AdminPages.catalog),
        ),
      ],
    );
  }

  Widget _tableToggle(bool asTable, VoidCallback onTap) => IconButton(
        tooltip: asTable ? 'Show chart' : 'Show as table',
        onPressed: onTap,
        icon: Icon(asTable ? Icons.bar_chart_rounded : Icons.table_rows_outlined, size: 20, color: AppColors.textSecondary),
      );

  // ── Coverage ──────────────────────────────────────────────────────────────

  Widget _coverageCard() {
    final daily = _list(_report?['coverage_daily']);
    final fmt = DateFormat('d MMM');
    DateTime day(Map<String, dynamic> d) => DateTime.tryParse('${d['day']}') ?? DateTime.now();
    final any = daily.any((d) => _int(d, 'hits') + _int(d, 'misses') > 0);

    Widget body;
    if (!any) {
      body = const AdminEmptyNote(
        icon: Icons.travel_explore_rounded,
        text: 'No online lookups in this period. Lookups are counted when a shop scans a barcode it doesn\'t have yet.',
      );
    } else if (_coverageAsTable) {
      body = AdminTable(
        bordered: false,
        columns: const [
          AdminColumn('Day', flex: 2),
          AdminColumn('Found', flex: 1, alignEnd: true),
          AdminColumn('Missed', flex: 1, alignEnd: true),
          AdminColumn('Coverage', flex: 1, alignEnd: true),
        ],
        rowCount: daily.length,
        cells: (i) {
          final d = daily[daily.length - 1 - i];
          final h = _int(d, 'hits'), m = _int(d, 'misses');
          return [
            Text(fmt.format(day(d)), style: const TextStyle(fontSize: 13)),
            Text('$h', style: const TextStyle(fontSize: 13)),
            Text('$m', style: const TextStyle(fontSize: 13)),
            Text(h + m == 0 ? '—' : '${(h * 100 / (h + m)).round()}%', style: const TextStyle(fontSize: 13)),
          ];
        },
      );
    } else {
      body = Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const ChartLegend([('Found in catalog', ChartColors.series1), ('Not in catalog', ChartColors.series2)]),
            const SizedBox(height: 14),
            ColumnChart(
              colors: const [ChartColors.series1, ChartColors.series2],
              data: [
                for (final d in daily)
                  BarDatum(
                    fmt.format(day(d)),
                    [_int(d, 'hits').toDouble(), _int(d, 'misses').toDouble()],
                    '${fmt.format(day(d))}\nFound: ${_int(d, 'hits')}\nNot in catalog: ${_int(d, 'misses')}',
                  ),
              ],
            ),
          ],
        ),
      );
    }

    return AdminCard(
      title: 'Online lookups per day',
      subtitle: 'When a shop scans a barcode it doesn\'t have, did the master catalog have it?',
      trailing: any ? _tableToggle(_coverageAsTable, () => setState(() => _coverageAsTable = !_coverageAsTable)) : null,
      padding: EdgeInsets.zero,
      child: body,
    );
  }

  // ── Requests ──────────────────────────────────────────────────────────────

  Widget _requestsCard() {
    final req = _map('requests');
    final oldest = DateTime.tryParse(req['oldest_pending_at'] as String? ?? '')?.toLocal();
    final received = _int(req, 'received');
    final approved = _int(req, 'approved');
    final rejected = _int(req, 'rejected');
    final reviewed = approved + rejected;

    Widget row(String k, String v, {Color? color}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 7),
          child: Row(
            children: [
              Expanded(child: Text(k, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary))),
              Text(v, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: color ?? AppColors.textPrimary)),
            ],
          ),
        );

    return AdminCard(
      title: 'Request handling',
      subtitle: 'Last $_days days',
      trailing: TextButton(onPressed: () => widget.onNavigateTab?.call(AdminPages.requests), child: const Text('Open requests')),
      child: Column(
        children: [
          row('Requests received', _num.format(received)),
          row('Approved', _num.format(approved)),
          row('Rejected', _num.format(rejected)),
          row('Approval rate', reviewed == 0 ? '—' : '${(approved * 100 / reviewed).round()}%'),
          const Divider(height: 18),
          row('Average review time', _hours(req['avg_review_hours'] as num?)),
          row('Median review time', _hours(req['median_review_hours'] as num?)),
          row('Waiting now', _num.format(_int(req, 'pending'))),
          row(
            'Oldest waiting',
            oldest == null ? '—' : '${DateTime.now().difference(oldest).inDays} days',
            color: oldest != null && DateTime.now().difference(oldest).inDays >= 7 ? AppColors.error : null,
          ),
        ],
      ),
    );
  }

  // ── Missing products ──────────────────────────────────────────────────────

  Widget _missingCard(bool compact) {
    final rows = _list(_report?['top_missing']);
    return AdminCard(
      title: 'Most-wanted missing products',
      subtitle: 'Barcodes shops looked up or requested that are still not in the catalog',
      padding: EdgeInsets.zero,
      child: rows.isEmpty
          ? const AdminEmptyNote(icon: Icons.task_alt_rounded, text: 'Nothing missing in this period.')
          : AdminTable(
              bordered: false,
              columns: [
                const AdminColumn('Barcode', flex: 3),
                const AdminColumn('Name (from requests)', flex: 4),
                if (!compact) const AdminColumn('Shops looking', flex: 2, alignEnd: true),
                if (!compact) const AdminColumn('Lookups', flex: 1, alignEnd: true),
                const AdminColumn('Pending requests', flex: 2, alignEnd: true),
              ],
              rowCount: rows.length,
              onRowTap: (_) => widget.onNavigateTab?.call(AdminPages.requests),
              cells: (i) {
                final r = rows[i];
                final shops = [_int(r, 'lookup_shops'), _int(r, 'request_shops')].reduce((a, b) => a > b ? a : b);
                return [
                  AdminCellText('${r['barcode']}', mono: true),
                  Text(('${r['name'] ?? ''}').isEmpty ? 'No request yet' : '${r['name']}',
                      style: TextStyle(
                        fontSize: 13,
                        color: ('${r['name'] ?? ''}').isEmpty ? AppColors.textMuted : AppColors.textPrimary,
                      )),
                  if (!compact) Text('$shops', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  if (!compact) Text('${_int(r, 'lookups')}', style: const TextStyle(fontSize: 13)),
                  Text('${_int(r, 'pending_requests')}', style: const TextStyle(fontSize: 13)),
                ];
              },
            ),
    );
  }

  // ── Growth ────────────────────────────────────────────────────────────────

  Widget _growthCard() {
    final monthly = _list(_map('catalog')['monthly']);
    final fmt = DateFormat('MMM yy');
    DateTime month(Map<String, dynamic> m) => DateTime.tryParse('${m['month']}-01') ?? DateTime.now();

    final body = _growthAsTable
        ? AdminTable(
            bordered: false,
            columns: const [
              AdminColumn('Month', flex: 2),
              AdminColumn('Added', flex: 1, alignEnd: true),
              AdminColumn('Catalog size', flex: 1, alignEnd: true),
            ],
            rowCount: monthly.length,
            cells: (i) {
              final m = monthly[monthly.length - 1 - i];
              return [
                Text(fmt.format(month(m)), style: const TextStyle(fontSize: 13)),
                Text(_num.format(_int(m, 'added')), style: const TextStyle(fontSize: 13)),
                Text(_num.format(_int(m, 'total')), style: const TextStyle(fontSize: 13)),
              ];
            },
          )
        : Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 20, 16),
            child: ColumnChart(
              colors: const [ChartColors.series1],
              labelEvery: 2,
              data: [
                for (final m in monthly)
                  BarDatum(
                    fmt.format(month(m)),
                    [_int(m, 'added').toDouble()],
                    '${DateFormat('MMMM yyyy').format(month(m))}\nAdded: ${_num.format(_int(m, 'added'))}\n'
                        'Catalog size: ${_num.format(_int(m, 'total'))}',
                  ),
              ],
            ),
          );

    return AdminCard(
      title: 'Products added per month',
      subtitle: 'Last 12 months · active products',
      trailing: _tableToggle(_growthAsTable, () => setState(() => _growthAsTable = !_growthAsTable)),
      padding: EdgeInsets.zero,
      child: body,
    );
  }

  // ── Shops ─────────────────────────────────────────────────────────────────

  Widget _shopsCard() {
    final shops = _map('shops');
    final byStatus = ((shops['by_status'] as Map?) ?? const {}).cast<String, dynamic>();
    final versions = _list(shops['app_versions']);

    Widget status(IconData icon, String label, int n, Color color) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Expanded(child: Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary))),
              Text('$n', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ],
          ),
        );

    return AdminCard(
      title: 'Shops',
      subtitle: '${_int(shops, 'active_30d')} synced in the last 30 days',
      trailing: TextButton(onPressed: () => widget.onNavigateTab?.call(AdminPages.shops), child: const Text('Open shops')),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          status(Icons.verified_rounded, 'Verified', _int(byStatus, 'verified'), AppColors.tagGreenText),
          status(Icons.hourglass_empty_rounded, 'Awaiting verification', _int(byStatus, 'unverified'), AppColors.textMuted),
          status(Icons.pause_circle_outline_rounded, 'Suspended', _int(byStatus, 'suspended'), AppColors.tagAmberText),
          status(Icons.block_rounded, 'Deactivated', _int(byStatus, 'deactivated'), AppColors.tagRedText),
          const Divider(height: 24),
          const Text('App versions in use',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
          const SizedBox(height: 6),
          if (versions.isEmpty)
            const Text('No shops yet.', style: TextStyle(fontSize: 12.5, color: AppColors.textMuted))
          else
            RankedBars(rows: [for (final v in versions.take(6)) ('${v['version']}', _int(v, 'shops').toDouble())]),
        ],
      ),
    );
  }

  // ── Data quality ──────────────────────────────────────────────────────────

  Widget _qualityCard() {
    final c = _map('catalog');
    Widget tile(String label, int n, String hint, {bool warn = false}) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text(_num.format(n), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                if (warn && n > 0) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.tagAmberText),
                ],
              ]),
              const SizedBox(height: 2),
              Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
              Text(hint, style: const TextStyle(fontSize: 11.5, color: AppColors.textMuted)),
            ],
          ),
        );
    return AdminCard(
      title: 'Catalog data quality',
      trailing: TextButton(onPressed: () => widget.onNavigateTab?.call(AdminPages.quality), child: const Text('Open data quality')),
      child: AdminGrid(
        minTileWidth: 180,
        maxColumns: 4,
        spacing: 12,
        children: [
          tile('Possible duplicates', _int(c, 'duplicate_groups'), 'Same name, brand and size', warn: true),
          tile('Barcode issues', _int(c, 'invalid_barcodes'), 'Wrong check digit or non-standard', warn: true),
          tile('Extra barcodes', _int(c, 'extra_barcodes'), 'Pack sizes and merged duplicates'),
          tile('In trash', _int(c, 'trashed'), 'Hidden from shops, restorable'),
        ],
      ),
    );
  }
}
