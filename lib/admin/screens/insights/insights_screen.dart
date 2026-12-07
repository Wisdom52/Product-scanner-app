import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../../services/admin_auth_service.dart';
import '../../services/admin_data_service.dart';
import '../../widgets/admin_ui.dart';
import '../../widgets/charts.dart';

/// Market insights for FMCG partners: what sells, at what price, how widely
/// it is stocked and how often it runs out, built from weekly totals of shops
/// that switched sharing on.
///
/// The server only returns groups of at least `min_shops` shops in which no
/// single shop makes up more than `max_share` of the volume, so nothing here
/// can be traced back to one shop.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({super.key});

  @override
  State<InsightsScreen> createState() => InsightsScreenState();
}

class InsightsScreenState extends State<InsightsScreen> {
  int _weeks = 4;
  String? _county;
  Map<String, dynamic>? _data;
  bool _loading = true;
  bool _exporting = false;
  String? _error;
  String _productSort = 'units';

  static final _num = NumberFormat.decimalPattern();
  static final _money = NumberFormat.compact();
  static final _date = DateFormat('d MMM yyyy');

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
      final d = await AdminDataService.instance.insights(weeks: _weeks, county: _county);
      if (mounted) {
        setState(() {
          _data = d;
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

  List<Map<String, dynamic>> _list(String k) =>
      [for (final e in (_data?[k] as List? ?? const [])) (e as Map).cast<String, dynamic>()];
  int _int(Map<String, dynamic>? m, String k) => (m?[k] as num?)?.toInt() ?? 0;
  double _dbl(Map<String, dynamic>? m, String k) => (m?[k] as num?)?.toDouble() ?? 0;
  String _pct(num? v) => v == null ? '—' : '${(v * 100).toStringAsFixed(v < 0.1 ? 1 : 0)}%';
  String _price(num? v) => v == null ? '—' : v.toStringAsFixed(v >= 100 ? 0 : 2);

  Future<void> _export() async {
    final data = _data;
    if (data == null) return;
    setState(() => _exporting = true);
    try {
      final file = await ExportService.instance.exportInsightsToCsv(data);
      AdminAuthService.instance.logAction(
        'export.market_insights_csv',
        'export',
        summary: file.name,
        details: {'weeks': _weeks, 'county': _county, 'products': (data['products'] as List?)?.length ?? 0},
      );
      await ExportService.instance.shareFile(file, subject: 'StockPulse Market Insights (CSV)');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: AppColors.error, content: Text('Export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final compact = AdminBreakpoints.isCompact(context);
    final from = DateTime.tryParse('${_data?['from'] ?? ''}');
    final to = DateTime.tryParse('${_data?['to'] ?? ''}');

    final period = SegmentedButton<int>(
      segments: const [
        ButtonSegment(value: 4, label: Text('4 weeks')),
        ButtonSegment(value: 8, label: Text('8 weeks')),
        ButtonSegment(value: 12, label: Text('12 weeks')),
      ],
      selected: {_weeks},
      showSelectedIcon: false,
      onSelectionChanged: (s) {
        setState(() => _weeks = s.first);
        refresh();
      },
    );

    final counties = _list('counties');
    final countyPicker = DropdownButton<String?>(
      value: _county,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(10),
      hint: const Text('All Kenya'),
      items: [
        const DropdownMenuItem<String?>(value: null, child: Text('All Kenya')),
        for (final c in counties)
          DropdownMenuItem<String?>(value: c['county'] as String, child: Text('${c['county']} (${_int(c, 'shops')})')),
        if (_county != null && !counties.any((c) => c['county'] == _county))
          DropdownMenuItem<String?>(value: _county, child: Text(_county!)),
      ],
      onChanged: (v) {
        setState(() => _county = v);
        refresh();
      },
    );

    final exportButton = AdminButton(
      label: _exporting ? 'Exporting…' : 'Export CSV',
      icon: Icons.download_rounded,
      onPressed: _exporting || _list('products').isEmpty ? null : _export,
    );

    return AdminPage(
      title: 'Market Insights',
      subtitle: from == null || to == null
          ? 'Anonymous weekly totals from shops that opted in'
          : '${_county ?? 'All Kenya'} · ${_date.format(from)} – ${_date.format(to)}',
      onRefresh: refresh,
      actions: [
        countyPicker,
        period,
        exportButton,
        AdminButton(label: 'Refresh', icon: Icons.refresh_rounded, onPressed: refresh),
      ],
      compactActions: [
        IconButton(onPressed: _exporting || _list('products').isEmpty ? null : _export, icon: const Icon(Icons.download_rounded)),
        IconButton(onPressed: refresh, icon: const Icon(Icons.refresh_rounded)),
      ],
      body: _loading
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 120),
              child: Center(child: CircularProgressIndicator(color: AppColors.emeraldPrimary)),
            )
          : _error != null
              ? EmptyStateWidget(
                  icon: Icons.cloud_off_rounded,
                  title: 'Could not load market insights',
                  description: _error!,
                  accentColor: AppColors.error,
                  actionLabel: 'Retry',
                  actionIcon: Icons.refresh_rounded,
                  onAction: refresh,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (compact) ...[
                      Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [countyPicker, period]),
                      const SizedBox(height: 16),
                    ],
                    _privacyNote(),
                    const SizedBox(height: 16),
                    _kpis(compact),
                    const SizedBox(height: 16),
                    _productsCard(compact),
                    const SizedBox(height: 16),
                    AdminSplit(primary: _weeklyCard(), secondary: _paymentsCard(), primaryFlex: 3, secondaryFlex: 2),
                    const SizedBox(height: 16),
                    AdminSplit(primary: _brandsCard(), secondary: _stockCard(), primaryFlex: 3, secondaryFlex: 2),
                  ],
                ),
    );
  }

  // ── Privacy ───────────────────────────────────────────────────────────────

  Widget _privacyNote() {
    final k = _int(_data, 'min_shops');
    final share = _dbl(_data, 'max_share');
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.shopBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.emeraldPrimary.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.privacy_tip_outlined, color: AppColors.emeraldPrimary, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Only shops that switched on "Market Insights" are counted, and only weekly totals. '
              'Every figure combines at least $k shops, no shop makes up more than ${(share * 100).round()}% '
              'of any figure, and the latest complete week is held back for a week. Anything below '
              'those limits is left out rather than shown.',
              style: const TextStyle(fontSize: 12.5, height: 1.4, color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  // ── KPIs ──────────────────────────────────────────────────────────────────

  Widget _kpis(bool compact) {
    final products = _list('products');
    final weekly = _list('weekly');
    final revenue = weekly.fold<double>(0, (s, w) => s + _dbl(w, 'revenue'));
    final orders = weekly.fold<int>(0, (s, w) => s + _int(w, 'orders'));
    return AdminGrid(
      minTileWidth: compact ? 150 : 210,
      maxColumns: 4,
      spacing: compact ? 12 : 16,
      children: [
        KpiCard(
          dense: compact,
          label: 'Shops sharing',
          value: _num.format(_int(_data, 'consenting_shops')),
          footnote: '${_num.format(_int(_data, 'contributing_shops'))} sent data in this period',
          icon: Icons.storefront_rounded,
          color: AppColors.emeraldPrimary,
        ),
        KpiCard(
          dense: compact,
          label: 'Products reported',
          value: _num.format(products.length),
          footnote: 'Meeting the ${_int(_data, 'min_shops')}-shop rule (top 200)',
          icon: Icons.inventory_2_rounded,
          color: AppColors.tagVioletText,
        ),
        KpiCard(
          dense: compact,
          label: 'Sales value',
          value: weekly.isEmpty ? '—' : _money.format(revenue),
          footnote: weekly.isEmpty ? 'Not enough shops yet' : '${_num.format(orders)} sales across reported weeks',
          icon: Icons.payments_outlined,
          color: AppColors.green,
        ),
        KpiCard(
          dense: compact,
          label: 'Average basket',
          value: orders == 0 ? '—' : _num.format((revenue / orders).round()),
          footnote: 'Sales value per sale',
          icon: Icons.shopping_basket_outlined,
          color: AppColors.amberDark,
        ),
      ],
    );
  }

  // ── Products ──────────────────────────────────────────────────────────────

  Widget _productsCard(bool compact) {
    final rows = _list('products');
    num key(Map<String, dynamic> p) => (p[_productSort] as num?) ?? -1;
    rows.sort((a, b) => key(b).compareTo(key(a)));

    final sort = DropdownButton<String>(
      value: _productSort,
      underline: const SizedBox.shrink(),
      borderRadius: BorderRadius.circular(10),
      style: const TextStyle(fontSize: 13, color: AppColors.textPrimary),
      items: const [
        DropdownMenuItem(value: 'units', child: Text('Sort: units sold')),
        DropdownMenuItem(value: 'revenue', child: Text('Sort: sales value')),
        DropdownMenuItem(value: 'distribution', child: Text('Sort: distribution')),
        DropdownMenuItem(value: 'out_of_stock', child: Text('Sort: out of stock')),
        DropdownMenuItem(value: 'promo_share', child: Text('Sort: sold on offer')),
      ],
      onChanged: (v) => setState(() => _productSort = v ?? 'units'),
    );

    return AdminCard(
      title: 'Products',
      subtitle: 'Distribution = share of reporting shops that stock it · price range is the 10th–90th percentile across shops',
      trailing: rows.isEmpty ? null : sort,
      padding: EdgeInsets.zero,
      child: rows.isEmpty
          ? AdminEmptyNote(
              icon: Icons.groups_outlined,
              text: 'No product has been reported by ${_int(_data, 'min_shops')} or more sharing shops in this period yet. '
                  'Figures appear as more shops switch on Market Insights.',
            )
          : AdminTable(
              bordered: false,
              columns: [
                const AdminColumn('Product', flex: 5),
                if (!compact) const AdminColumn('Category', flex: 3),
                const AdminColumn('Units', flex: 2, alignEnd: true),
                if (!compact) const AdminColumn('Sales value', flex: 2, alignEnd: true),
                if (!compact) const AdminColumn('Distribution', flex: 2, alignEnd: true),
                const AdminColumn('Median price', flex: 2, alignEnd: true),
                if (!compact) const AdminColumn('Price range', flex: 3, alignEnd: true),
                if (!compact) const AdminColumn('On offer', flex: 2, alignEnd: true),
                if (!compact) const AdminColumn('Out of stock', flex: 2, alignEnd: true),
              ],
              rowCount: rows.length,
              cells: (i) {
                final p = rows[i];
                final oos = p['out_of_stock'] as num?;
                return [
                  AdminCellText(
                    '${p['name'] ?? p['barcode']}',
                    secondary: [p['brand'], p['unit_size'], p['barcode']]
                        .where((v) => v != null && '$v'.isNotEmpty)
                        .join(' · '),
                  ),
                  if (!compact) Text('${p['category'] ?? '—'}', style: const TextStyle(fontSize: 13)),
                  Text(_num.format(_int(p, 'units')), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
                  if (!compact) Text(_num.format(_int(p, 'revenue')), style: const TextStyle(fontSize: 13)),
                  if (!compact)
                    Text('${_pct(p['distribution'] as num?)} (${_int(p, 'shops')})', style: const TextStyle(fontSize: 13)),
                  Text(_price(p['median_price'] as num?), style: const TextStyle(fontSize: 13)),
                  if (!compact)
                    Text('${_price(p['p10_price'] as num?)} – ${_price(p['p90_price'] as num?)}',
                        style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                  if (!compact) Text(_pct(p['promo_share'] as num?), style: const TextStyle(fontSize: 13)),
                  if (!compact)
                    Text(_pct(oos),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: (oos ?? 0) >= 0.2 ? FontWeight.w700 : FontWeight.w400,
                          color: (oos ?? 0) >= 0.2 ? AppColors.error : AppColors.textPrimary,
                        )),
                ];
              },
            ),
    );
  }

  // ── Weekly trend ──────────────────────────────────────────────────────────

  Widget _weeklyCard() {
    final weekly = _list('weekly');
    final fmt = DateFormat('d MMM');
    DateTime week(Map<String, dynamic> w) => DateTime.tryParse('${w['week']}') ?? DateTime.now();
    return AdminCard(
      title: 'Weekly sales value',
      subtitle: 'Total across reporting shops · weeks starting',
      padding: EdgeInsets.zero,
      child: weekly.isEmpty
          ? const AdminEmptyNote(icon: Icons.show_chart_rounded, text: 'Not enough shops reported in any week yet.')
          : Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 20, 16),
              child: ColumnChart(
                colors: const [ChartColors.series1],
                data: [
                  for (final w in weekly)
                    BarDatum(
                      fmt.format(week(w)),
                      [_dbl(w, 'revenue')],
                      'Week of ${fmt.format(week(w))}\nSales value: ${_num.format(_int(w, 'revenue'))}\n'
                          'Sales: ${_num.format(_int(w, 'orders'))} · Units: ${_num.format(_int(w, 'units'))}\n'
                          'Shops: ${_int(w, 'shops')}',
                    ),
                ],
              ),
            ),
    );
  }

  // ── Payments ──────────────────────────────────────────────────────────────

  Widget _paymentsCard() {
    final rows = _list('payments');
    final all = rows.where((r) => r['county'] == null).firstOrNull;
    final byCounty = rows.where((r) => r['county'] != null && _county == null).toList()
      ..sort((a, b) => _dbl(b, 'mpesa').compareTo(_dbl(a, 'mpesa')));
    return AdminCard(
      title: 'How customers pay',
      subtitle: all == null ? null : 'Share of sales value · ${_int(all, 'shops')} shops',
      child: all == null
          ? const AdminEmptyNote(icon: Icons.payments_outlined, text: 'Not enough shops reported yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                RankedBars(
                  format: (v) => '${v.toStringAsFixed(0)}%',
                  rows: [
                    ('M-Pesa', _dbl(all, 'mpesa') * 100),
                    ('Cash', _dbl(all, 'cash') * 100),
                    ('Card', _dbl(all, 'card') * 100),
                    ('Credit', _dbl(all, 'credit') * 100),
                  ],
                ),
                if (byCounty.isNotEmpty) ...[
                  const Divider(height: 24),
                  const Text('M-Pesa share by county',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                  const SizedBox(height: 6),
                  RankedBars(
                    format: (v) => '${v.toStringAsFixed(0)}%',
                    rows: [for (final r in byCounty.take(8)) ('${r['county']}', _dbl(r, 'mpesa') * 100)],
                  ),
                ],
              ],
            ),
    );
  }

  // ── Brands ────────────────────────────────────────────────────────────────

  Widget _brandsCard() {
    final rows = _list('brands');
    final byCategory = <String, List<Map<String, dynamic>>>{};
    for (final r in rows) {
      byCategory.putIfAbsent('${r['category'] ?? 'Uncategorised'}', () => []).add(r);
    }
    return AdminCard(
      title: 'Brand share by category',
      subtitle: 'Share of each category\'s sales value',
      child: byCategory.isEmpty
          ? const AdminEmptyNote(icon: Icons.donut_small_outlined, text: 'Not enough shops reported any category yet.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final e in byCategory.entries.take(6)) ...[
                  Text(e.key, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  RankedBars(
                    format: (v) => '${v.toStringAsFixed(0)}%',
                    rows: [for (final b in e.value.take(5)) ('${b['brand'] ?? 'Unbranded'}', _dbl(b, 'share') * 100)],
                  ),
                  const SizedBox(height: 14),
                ],
              ],
            ),
    );
  }

  // ── Stock-outs ────────────────────────────────────────────────────────────

  Widget _stockCard() {
    final rows = _list('products').where((p) => (p['out_of_stock'] as num? ?? 0) > 0).toList()
      ..sort((a, b) => _dbl(b, 'out_of_stock').compareTo(_dbl(a, 'out_of_stock')));
    return AdminCard(
      title: 'Most often out of stock',
      subtitle: 'Share of shop-days the product had no stock',
      child: rows.isEmpty
          ? const AdminEmptyNote(icon: Icons.inventory_outlined, text: 'No stock-outs reported.')
          : RankedBars(
              color: ChartColors.series2,
              format: (v) => '${v.toStringAsFixed(0)}%',
              rows: [for (final p in rows.take(10)) ('${p['name'] ?? p['barcode']}', _dbl(p, 'out_of_stock') * 100)],
            ),
    );
  }
}
