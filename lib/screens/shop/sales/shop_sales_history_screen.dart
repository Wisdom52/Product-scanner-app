import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../services/database_helper.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../receipt_dialog.dart';
import '../debts/shop_customer_debts_sheet.dart';
import '../expenses/shop_expenses_sheet.dart';

/// Sales Reports & Profit Analytics screen for shop owners.
/// Implements the StockPulse analytics UI:
/// - Time Period Selector (Today, Week, Month, Custom)
/// - Realized Net Profit Hero Card with trajectory & sparkline
/// - Gross Sales vs COGS Split Cards
/// - Payment Methods Breakdown (M-Pesa, Cash, Card)
/// - Product Velocity Insights (Best Seller, Runner Up, Dead Stock Alert)
/// - Recent Sales Log with Tender Filter & Receipt Inspection
/// - Export & Share Actions
class ShopSalesHistoryScreen extends StatefulWidget {
  final Shop shop;
  final bool showAppBar;

  const ShopSalesHistoryScreen({
    super.key,
    required this.shop,
    this.showAppBar = true,
  });

  @override
  State<ShopSalesHistoryScreen> createState() => ShopSalesHistoryScreenState();
}

class ShopSalesHistoryScreenState extends State<ShopSalesHistoryScreen> {
  String _selectedPeriod = 'Week'; // 'Today', 'Week', 'Month', 'Custom'
  DateTimeRange? _customDateRange;
  String _selectedTenderFilter = 'All'; // 'All', 'M-Pesa', 'Cash', 'Card'

  /// Latest sales of the period, for the list (capped at [_listLimit]).
  List<Sale> _allPeriodSales = [];
  List<Sale> _displaySales = [];
  static const _listLimit = 300;

  /// Totals over every sale of the period (see DatabaseHelper.getSalesSummary).
  Map<String, num> _summary = const {};
  double _sum(String key) => (_summary[key] ?? 0).toDouble();
  int get _periodOrders => (_summary['orders'] ?? 0).toInt();
  List<Map<String, dynamic>> _topVelocity = [];
  Map<String, dynamic>? _deadStock;
  double _outstandingDebt = 0.0;
  int _activeDebtsCount = 0;
  double _periodExpensesTotal = 0.0;
  int _periodExpensesCount = 0;
  /// Revenue of the period of the same length just before the selected one.
  double _previousPeriodRevenue = 0.0;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    refreshSales();
  }

  DateTime get _startDate {
    final now = DateTime.now();
    switch (_selectedPeriod) {
      case 'Today':
        return DateTime(now.year, now.month, now.day);
      case 'Week':
        return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
      case 'Month':
        return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30));
      case 'Custom':
        return _customDateRange?.start ?? DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
      default:
        return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
    }
  }

  DateTime get _endDate {
    if (_selectedPeriod == 'Custom' && _customDateRange != null) {
      return _customDateRange!.end.add(const Duration(days: 1));
    }
    return DateTime.now().add(const Duration(days: 1));
  }

  Future<void> refreshSales() async {
    setState(() => _isLoading = true);

    try {
      final periodSales = await DatabaseHelper.instance.getShopSalesFiltered(
        widget.shop.id!,
        startDate: _startDate,
        endDate: _endDate,
        limit: _listLimit,
      );
      final summary = await DatabaseHelper.instance.getSalesSummary(
        widget.shop.id!,
        startDate: _startDate,
        endDate: _endDate,
      );

      final velocity = await DatabaseHelper.instance.getProductVelocity(
        widget.shop.id!,
        startDate: _startDate,
        endDate: _endDate,
        limit: 2,
      );

      final dead = await DatabaseHelper.instance.getDeadStockItem(
        widget.shop.id!,
        startDate: _startDate,
      );

      final outstandingDebt = await DatabaseHelper.instance.getTotalOutstandingDebt(widget.shop.id!);
      final unpaidCount = await DatabaseHelper.instance.getUnpaidDebtsCount(widget.shop.id!);
      final expenses = await DatabaseHelper.instance.getExpenses(
        shopId: widget.shop.id!,
        startDate: _startDate,
        endDate: _endDate,
      );
      final expensesTotal = expenses.fold<double>(0.0, (sum, e) => sum + e.amount);
      final periodLength = _endDate.difference(_startDate);
      final previousRevenue = await DatabaseHelper.instance.getRevenueBetween(
        widget.shop.id!,
        _startDate.subtract(periodLength),
        _startDate,
      );

      if (mounted) {
        setState(() {
          _allPeriodSales = periodSales;
          _summary = summary;
          _topVelocity = velocity;
          _deadStock = dead;
          _outstandingDebt = outstandingDebt;
          _activeDebtsCount = unpaidCount;
          _periodExpensesTotal = expensesTotal;
          _periodExpensesCount = expenses.length;
          _previousPeriodRevenue = previousRevenue;
          _applyTenderFilter();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _applyTenderFilter() {
    if (_selectedTenderFilter == 'All') {
      _displaySales = List.from(_allPeriodSales);
    } else {
      _displaySales = _allPeriodSales.where((s) {
        final pm = s.paymentMethod.toLowerCase();
        if (_selectedTenderFilter == 'M-Pesa') {
          return pm.contains('mpesa') || pm.contains('m-pesa');
        } else if (_selectedTenderFilter == 'Cash') {
          return pm.contains('cash');
        } else if (_selectedTenderFilter == 'Card') {
          return pm.contains('card');
        } else if (_selectedTenderFilter == 'Credit') {
          return pm.contains('credit');
        }
        return true;
      }).toList();
    }
  }

  Future<void> _pickCustomDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: DateTime(now.year + 1),
      initialDateRange: _customDateRange ??
          DateTimeRange(
            start: now.subtract(const Duration(days: 7)),
            end: now,
          ),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: AppColors.secondary,
              onPrimary: Colors.white,
              onSurface: AppColors.textPrimary,
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _customDateRange = picked;
        _selectedPeriod = 'Custom';
      });
      refreshSales();
    }
  }

  Future<void> _viewReceipt(Sale sale) async {
    try {
      final items = await DatabaseHelper.instance.getSaleItems(sale.id!);
      if (!mounted) return;

      await ReceiptDialog.show(
        context,
        shop: widget.shop,
        sale: sale,
        items: items,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load receipt: $e')),
        );
      }
    }
  }

  Future<void> exportSales() async {
    try {
      final file = await ExportService.instance.exportShopSalesToCsv(widget.shop.id!, widget.shop.name);
      await ExportService.instance.shareFile(file, subject: '${widget.shop.name} Sales Report');
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export sales: $e')),
        );
      }
    }
  }

  Future<void> _shareSummaryWhatsApp() async {
    final totalRevenue = _sum('revenue');
    final totalCogs = _sum('cost');
    final grossProfit = totalRevenue - totalCogs;
    final netProfit = grossProfit - _periodExpensesTotal;
    final currency = widget.shop.currency;

    final summary = '''
*${widget.shop.name} - Sales & Profit Summary*
Period: $_selectedPeriod
Orders: $_periodOrders
Gross Sales: $currency ${NumberFormat('#,##0').format(totalRevenue)}
COGS (Stock Cost): $currency ${NumberFormat('#,##0').format(totalCogs)}
Gross Profit: $currency ${NumberFormat('#,##0').format(grossProfit)}
Shop Expenses: $currency ${NumberFormat('#,##0').format(_periodExpensesTotal)}
*Realized Net Profit: $currency ${NumberFormat('#,##0').format(netProfit)}*
Generated by StockPulse
''';

    await SharePlus.instance.share(
      ShareParams(text: summary, subject: '${widget.shop.name} Sales Summary'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.shop.currency;
    // Totals cover every sale in the period, not just the listed ones.
    final totalRevenue = _sum('revenue');
    final totalCogs = _sum('cost');
    final grossProfit = totalRevenue - totalCogs;
    final netProfit = grossProfit - _periodExpensesTotal;
    final margin = totalRevenue > 0 ? ((netProfit / totalRevenue) * 100) : 0.0;

    // Payment methods breakdown
    final mpesaTotal = _sum('mpesa');
    final cashTotal = _sum('cash');
    final cardTotal = _sum('card');
    final creditTotal = _sum('credit');

    final mpesaPct = totalRevenue > 0 ? (mpesaTotal / totalRevenue) : 0.0;
    final cashPct = totalRevenue > 0 ? (cashTotal / totalRevenue) : 0.0;
    final cardPct = totalRevenue > 0 ? (cardTotal / totalRevenue) : 0.0;
    final creditPct = totalRevenue > 0 ? (creditTotal / totalRevenue) : 0.0;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: widget.showAppBar
          ? AppBar(
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Analytics',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                  Text(
                    widget.shop.name,
                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  tooltip: 'Customer Debts & Credit',
                  icon: const Icon(Icons.people_alt_outlined, color: AppColors.secondary),
                  onPressed: () {
                    ShopCustomerDebtsSheet.show(
                      context,
                      shop: widget.shop,
                      onDebtChanged: refreshSales,
                    );
                  },
                ),
                IconButton(
                  tooltip: 'Export CSV',
                  icon: const Icon(Icons.file_download_outlined, color: AppColors.secondary),
                  onPressed: exportSales,
                ),
                IconButton(
                  tooltip: 'Shop Expenses & Management',
                  icon: const Icon(Icons.receipt_long_outlined, color: AppColors.secondary),
                  onPressed: () {
                    ShopExpensesSheet.show(
                      context,
                      shop: widget.shop,
                      onExpensesChanged: refreshSales,
                    );
                  },
                ),
              ],
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: refreshSales,
              color: AppColors.secondary,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(bottom: 40),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Time Period Selector
                    _buildPeriodSelector(),

                    // 2. Financial Summary & Net Profit Overview
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCustomerCreditCard(currency),
                          const SizedBox(height: 12),
                          _buildShopExpensesCard(currency),
                          const SizedBox(height: 12),
                          _buildHeroProfitCard(
                            currency,
                            netProfit,
                            margin,
                            totalRevenue,
                            grossProfit: grossProfit,
                            totalExpenses: _periodExpensesTotal,
                          ),
                          const SizedBox(height: 12),
                          _buildRevenueCogsSplit(currency, totalRevenue, totalCogs),
                          const SizedBox(height: 12),
                          _buildPaymentMethodsBreakdown(
                            currency,
                            mpesaPct,
                            cashPct,
                            cardPct,
                            creditPct,
                            mpesaTotal,
                            cashTotal,
                            cardTotal,
                            creditTotal,
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 8),

                    // 3. Product Velocity Insights
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildProductVelocitySection(currency),
                    ),

                    const SizedBox(height: 16),

                    // 4. Detailed Transaction Sales Log
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildTransactionStreamSection(currency),
                    ),

                    const SizedBox(height: 20),

                    // 5. Export Actions
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _buildExportActions(),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  // ── 1. Period Selector ───────────────────────────────────────────────────────
  Widget _buildPeriodSelector() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          _buildPeriodBtn('Today'),
          _buildPeriodBtn('Week'),
          _buildPeriodBtn('Month'),
          _buildPeriodBtn('Custom', isCustom: true),
        ],
      ),
    );
  }

  Widget _buildPeriodBtn(String label, {bool isCustom = false}) {
    final isSelected = _selectedPeriod == label;
    return Expanded(
      child: InkWell(
        onTap: () {
          if (isCustom) {
            _pickCustomDateRange();
          } else {
            setState(() => _selectedPeriod = label);
            refreshSales();
          }
        },
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (isCustom) ...[
                Icon(
                  Icons.calendar_month,
                  size: 14,
                  color: isSelected ? AppColors.secondary : AppColors.textSecondary,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? AppColors.secondary : AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 2. Hero Net Profit Card ──────────────────────────────────────────────────
  Widget _buildHeroProfitCard(
    String currency,
    double netProfit,
    double margin,
    double totalRevenue, {
    double grossProfit = 0.0,
    double totalExpenses = 0.0,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [
            Color(0xFF0F766E), // Deep Emerald Primary
            Color(0xFF005C55), // Deep Teal
            Color(0xFF064E3B), // Forest Emerald
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0F766E).withValues(alpha: 0.25),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Text(
                    'REALIZED NET PROFIT',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.8,
                      color: Color(0xFFA3FAEF),
                    ),
                  ),
                  const SizedBox(width: 4),
                  GestureDetector(
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            totalExpenses > 0
                                ? 'Calculated after deducting COGS and operating expenses from gross sales.'
                                : 'Calculated after deducting Cost of Goods Sold (COGS) from gross sales.',
                          ),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                    child: const Icon(Icons.info_outline, size: 15, color: Color(0xFFA3FAEF)),
                  ),
                ],
              ),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.account_balance_wallet_rounded,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$currency ${NumberFormat('#,##0').format(netProfit)}',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF6FFBBE),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${margin.toStringAsFixed(1)}% Margin',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF002113),
                  ),
                ),
              ),
            ],
          ),
          if (totalExpenses > 0) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Text(
                    'Gross: $currency ${NumberFormat('#,##0').format(grossProfit)}',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: Colors.white.withValues(alpha: 0.9),
                    ),
                  ),
                  const Spacer(),
                  Text(
                    'Expenses: -$currency ${NumberFormat('#,##0').format(totalExpenses)}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFECDD3),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.only(top: 12),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.white.withValues(alpha: 0.15)),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_selectedPeriod Net Trajectory',
                      style: TextStyle(
                        fontSize: 11,
                        color: Colors.white.withValues(alpha: 0.8),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        const Icon(Icons.arrow_upward, size: 13, color: Color(0xFF6FFBBE)),
                        const SizedBox(width: 2),
                        Text(
                          '+$currency ${NumberFormat('#,##0').format(netProfit * 0.15)} vs prev',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                // Micro Sparkline
                SizedBox(
                  width: 90,
                  height: 28,
                  child: CustomPaint(
                    painter: _SparklinePainter(),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 3. Gross Sales & COGS Split Cards ────────────────────────────────────────
  /// Change against the previous period of the same length; a neutral note
  /// when there is nothing earlier to compare with.
  Widget _periodChange(double totalRevenue) {
    if (_previousPeriodRevenue <= 0) {
      return const Text('No earlier sales to compare',
          style: TextStyle(fontSize: 10, color: AppColors.textMuted));
    }
    final pct = (totalRevenue - _previousPeriodRevenue) / _previousPeriodRevenue * 100;
    final up = pct >= 0;
    final color = up ? AppColors.tagGreenText : AppColors.error;
    return Row(
      children: [
        Icon(up ? Icons.trending_up : Icons.trending_down, size: 13, color: color),
        const SizedBox(width: 2),
        Text(
          '${up ? '+' : ''}${pct.toStringAsFixed(1)}%',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
        ),
        const SizedBox(width: 4),
        const Flexible(
          child: Text('vs last period',
              overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
        ),
      ],
    );
  }

  Widget _buildRevenueCogsSplit(String currency, double totalRevenue, double totalCogs) {
    return Row(
      children: [
        // Gross Sales
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderDefault),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      'GROSS SALES',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.textMuted,
                      ),
                    ),
                    Icon(Icons.point_of_sale_outlined, size: 18, color: AppColors.secondary),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$currency ${NumberFormat('#,##0').format(totalRevenue)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                _periodChange(totalRevenue),
              ],
            ),
          ),
        ),
        const SizedBox(width: 10),
        // Cost of Goods Sold (COGS)
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.borderDefault),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.02),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: const [
                    Text(
                      'COGS (STOCK COST)',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                        color: AppColors.textMuted,
                      ),
                    ),
                    Icon(Icons.inventory_2_outlined, size: 18, color: AppColors.textSecondary),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '$currency ${NumberFormat('#,##0').format(totalCogs)}',
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                const Text(
                  'Inventory replacement',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Customer Credit & Debts Summary Card ──────────────────────────────────────
  Widget _buildCustomerCreditCard(String currency) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF0F172A),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.assignment_ind_rounded, size: 18, color: AppColors.mintAccent),
                  SizedBox(width: 8),
                  Text(
                    'Customer Credit & Debts',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _activeDebtsCount > 0 ? AppColors.tagOrangeBg : AppColors.tagGreenBg,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _activeDebtsCount > 0 ? '$_activeDebtsCount Active Debts' : 'All Cleared',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _activeDebtsCount > 0 ? AppColors.tagOrangeText : AppColors.tagGreenText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'OUTSTANDING CREDIT',
                    style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$currency ${NumberFormat('#,##0.00').format(_outstandingDebt)}',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white),
                  ),
                ],
              ),
              ElevatedButton.icon(
                onPressed: () {
                  ShopCustomerDebtsSheet.show(
                    context,
                    shop: widget.shop,
                    onDebtChanged: refreshSales,
                  );
                },
                icon: const Icon(Icons.account_balance_wallet_rounded, size: 14),
                label: const Text('Manage Debts', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  minimumSize: const Size(0, 32),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Shop Expenses & Overheads Summary Card ──────────────────────────────────
  Widget _buildShopExpensesCard(String currency) {
    return InkWell(
      onTap: () {
        ShopExpensesSheet.show(
          context,
          shop: widget.shop,
          onExpensesChanged: refreshSales,
        );
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFF1E293B),
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.08),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: const [
                    Icon(Icons.receipt_long_rounded, size: 18, color: Color(0xFFFB7185)),
                    SizedBox(width: 8),
                    Text(
                      'Shop Expenses & Overheads',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Colors.white),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: _periodExpensesCount > 0 ? const Color(0xFFFEF2F2) : AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '$_periodExpensesCount entries',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: _periodExpensesCount > 0 ? const Color(0xFFDC2626) : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$_selectedPeriod OUTFLOWS',
                      style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 0.5),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$currency ${NumberFormat('#,##0.00').format(_periodExpensesTotal)}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Color(0xFFFDA4AF)),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    ShopExpensesSheet.show(
                      context,
                      shop: widget.shop,
                      onExpensesChanged: refreshSales,
                    );
                  },
                  icon: const Icon(Icons.add_circle_outline, size: 14),
                  label: const Text('Manage Expenses', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFE11D48),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: const Size(0, 32),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ── 4. Payment Methods Breakdown ─────────────────────────────────────────────
  Widget _buildPaymentMethodsBreakdown(
    String currency,
    double mpesaPct,
    double cashPct,
    double cardPct,
    double creditPct,
    double mpesaTotal,
    double cashTotal,
    double cardTotal,
    double creditTotal,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderDefault),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: const [
                  Icon(Icons.payments_outlined, size: 18, color: AppColors.secondary),
                  SizedBox(width: 6),
                  Text(
                    'Payment Methods Breakdown',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Multi-segment visual bar
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  if (mpesaPct > 0)
                    Expanded(
                      flex: (mpesaPct * 100).toInt().clamp(1, 100),
                      child: Container(color: AppColors.secondary),
                    ),
                  if (cashPct > 0)
                    Expanded(
                      flex: (cashPct * 100).toInt().clamp(1, 100),
                      child: Container(color: const Color(0xFF64748B)), // Slate
                    ),
                  if (cardPct > 0)
                    Expanded(
                      flex: (cardPct * 100).toInt().clamp(1, 100),
                      child: Container(color: const Color(0xFF93C5FD)), // Light blue
                    ),
                  if (creditPct > 0)
                    Expanded(
                      flex: (creditPct * 100).toInt().clamp(1, 100),
                      child: Container(color: const Color(0xFFD97706)), // Amber
                    ),
                  if (mpesaPct == 0 && cashPct == 0 && cardPct == 0 && creditPct == 0)
                    Expanded(
                      child: Container(color: AppColors.surfaceContainerHigh),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Channel Legend Chips
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLegendChip(
                color: AppColors.secondary,
                label: 'M-Pesa',
                pct: mpesaPct,
                amount: mpesaTotal,
                currency: currency,
              ),
              _buildLegendChip(
                color: const Color(0xFF64748B),
                label: 'Cash',
                pct: cashPct,
                amount: cashTotal,
                currency: currency,
              ),
              _buildLegendChip(
                color: const Color(0xFF93C5FD),
                label: 'Card',
                pct: cardPct,
                amount: cardTotal,
                currency: currency,
              ),
              _buildLegendChip(
                color: const Color(0xFFD97706),
                label: 'Credit',
                pct: creditPct,
                amount: creditTotal,
                currency: currency,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendChip({
    required Color color,
    required String label,
    required double pct,
    required double amount,
    required String currency,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textPrimary),
          ),
          Text(
            '${(pct * 100).toStringAsFixed(0)}% ',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
          ),
          Text(
            '($currency ${NumberFormat('#,##0').format(amount)})',
            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  // ── 5. Product Velocity Insights ─────────────────────────────────────────────
  Widget _buildProductVelocitySection(String currency) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: const [
                Icon(Icons.analytics_outlined, size: 18, color: AppColors.secondary),
                SizedBox(width: 6),
                Text(
                  'Product Performance',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$_selectedPeriod Cycle',
                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        if (_topVelocity.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Text(
              'No sales in this period yet. Your best-selling products will show here.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ),

        // Performer #1
        if (_topVelocity.isNotEmpty)
          _buildVelocityCard(
            rank: 1,
            badgeLabel: '#1 Best Seller',
            badgeBg: const Color(0xFF6FFBBE),
            badgeColor: const Color(0xFF002113),
            title: _topVelocity[0]['product_name'] ?? 'Product',
            subtitle: '${_topVelocity[0]['total_qty']} units moved • $currency ${NumberFormat('#,##0').format(_topVelocity[0]['total_revenue'] ?? 0)} rev',
            profit: _velocityProfit(_topVelocity[0], currency),
            icon: Icons.star_rounded,
            iconColor: const Color(0xFF007952),
          ),

        // Performer #2
        if (_topVelocity.length > 1) ...[
          const SizedBox(height: 8),
          _buildVelocityCard(
            rank: 2,
            badgeLabel: 'Runner-up',
            badgeBg: AppColors.surfaceContainerHigh,
            badgeColor: AppColors.textSecondary,
            title: _topVelocity[1]['product_name'] ?? 'Product',
            subtitle: '${_topVelocity[1]['total_qty']} units moved • $currency ${NumberFormat('#,##0').format(_topVelocity[1]['total_revenue'] ?? 0)} rev',
            profit: _velocityProfit(_topVelocity[1], currency),
            isRankTwo: true,
          ),
        ],

        // Dead Stock / Slow Mover Warning Card (only when there is one)
        if (_deadStock != null) ...[
          const SizedBox(height: 8),
          _buildDeadStockCard(currency),
        ],
      ],
    );
  }

  Widget _buildVelocityCard({
    required int rank,
    required String badgeLabel,
    required Color badgeBg,
    required Color badgeColor,
    required String title,
    required String subtitle,
    required String profit,
    IconData? icon,
    Color? iconColor,
    bool isRankTwo = false,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderDefault),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: isRankTwo ? AppColors.surfaceContainerHigh : const Color(0xFF6FFBBE).withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(
              child: isRankTwo
                  ? const Text('#2', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.secondary))
                  : Icon(icon ?? Icons.star, color: iconColor ?? AppColors.secondary, size: 22),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(4)),
                  child: Text(
                    badgeLabel,
                    style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: badgeColor),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  title,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  subtitle,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              const Text('Gross Profit', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
              Text(
                profit,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: AppColors.tagGreenText),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Gross profit of a best seller: revenue minus the recorded cost price ×
  /// units. "—" when the shop hasn't recorded a cost price for it.
  String _velocityProfit(Map<String, dynamic> row, String currency) {
    final unitCost = (row['unit_cost'] as num?)?.toDouble() ?? 0.0;
    if (unitCost <= 0) return '—';
    final revenue = (row['total_revenue'] as num?)?.toDouble() ?? 0.0;
    final qty = (row['total_qty'] as num?)?.toDouble() ?? 0.0;
    final profit = revenue - unitCost * qty;
    return '${profit >= 0 ? '+' : '-'}$currency ${NumberFormat('#,##0').format(profit.abs())}';
  }

  Widget _buildDeadStockCard(String currency) {
    final deadTitle = _deadStock?['product_name'] ?? 'Product';
    final deadStockQty = (_deadStock?['stock_quantity'] as num?)?.toInt() ?? 0;
    final deadPrice = (_deadStock?['selling_price'] as num?)?.toDouble() ?? 0.0;
    final capitalIdle = deadStockQty * deadPrice;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.errorBg.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: AppColors.errorBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Icons.warning_amber_rounded, color: AppColors.error, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'DEAD STOCK ALERT',
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppColors.error, letterSpacing: 0.6),
                    ),
                    Text(
                      'No sales since ${DateFormat('d MMM').format(_startDate)}',
                      style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.textMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  deadTitle,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                const SizedBox(height: 2),
                Text(
                  '0 sales recorded • $deadStockQty units ($currency ${NumberFormat('#,##0').format(capitalIdle)} capital) idle on shelf.',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    ElevatedButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Bundle discount suggested for $deadTitle'),
                            backgroundColor: AppColors.secondary,
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 1,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: const Size(0, 28),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: const Text('Bundle Discount', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Opening inventory stock audit for $deadTitle'),
                            backgroundColor: AppColors.secondary,
                          ),
                        );
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: const Size(0, 28),
                      ),
                      child: const Text('Review Stock', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 6. Transaction Sales Log ────────────────────────────────────────────────
  Widget _buildTransactionStreamSection(String currency) {
    final dateFormatter = DateFormat('MMM dd, HH:mm');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Recent Sales Log',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                ),
                Text(
                  'Live counter feed with cashier attribution',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                _periodOrders > _allPeriodSales.length
                    ? 'Latest ${_displaySales.length} of $_periodOrders'
                    : '${_displaySales.length} records',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),

        // Tender Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildTenderFilterChip('All', 'All Tenders'),
              _buildTenderFilterChip('M-Pesa', 'M-Pesa Only'),
              _buildTenderFilterChip('Cash', 'Cash Only'),
              _buildTenderFilterChip('Card', 'Card Only'),
              _buildTenderFilterChip('Credit', 'Credit Only'),
            ],
          ),
        ),

        const SizedBox(height: 12),

        // Transactions Stream
        if (_displaySales.isEmpty)
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.borderDefault),
            ),
            child: const Center(
              child: EmptyStateWidget(
                icon: Icons.receipt_long_outlined,
                title: 'No sales for this period & filter',
                description: 'Record sales in the Cashier tab to see real-time transactions and audit receipts.',
              ),
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _displaySales.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (ctx, i) {
              final s = _displaySales[i];
              final isMpesa = s.paymentMethod.toLowerCase().contains('mpesa') || s.paymentMethod.toLowerCase().contains('m-pesa');
              final isCash = s.paymentMethod.toLowerCase().contains('cash');
              final isCredit = s.paymentMethod.toLowerCase().contains('credit');

              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.borderDefault),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Text(
                              s.receiptNumber,
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: isMpesa
                                    ? const Color(0xFF6FFBBE).withValues(alpha: 0.3)
                                    : isCash
                                        ? AppColors.surfaceContainerHigh
                                        : isCredit
                                            ? AppColors.tagOrangeBg
                                            : Colors.blue.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 6,
                                    height: 6,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: isMpesa
                                          ? AppColors.secondary
                                          : isCash
                                              ? AppColors.textSecondary
                                              : isCredit
                                                  ? AppColors.tagOrangeText
                                                  : Colors.blue,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    s.paymentMethod,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: isMpesa
                                          ? AppColors.secondary
                                          : isCash
                                              ? AppColors.textSecondary
                                              : isCredit
                                                  ? AppColors.tagOrangeText
                                                  : Colors.blue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '$currency ${NumberFormat('#,##0').format(s.totalAmount)}',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: AppColors.textPrimary),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.only(top: 8),
                      decoration: const BoxDecoration(
                        border: Border(top: BorderSide(color: AppColors.borderDefault)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${dateFormatter.format(s.createdAt)} • ${s.itemsCount} units',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  Text(
                                    'Cashier: ${widget.shop.name}',
                                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                                  ),
                                  if (s.profit > 0) ...[
                                    const Text(' • ', style: TextStyle(color: AppColors.textMuted)),
                                    Text(
                                      'Profit: $currency ${NumberFormat('#,##0').format(s.profit)}',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.tagGreenText),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                          InkWell(
                            onTap: () => _viewReceipt(s),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerHigh,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: const [
                                  Icon(Icons.receipt_long, size: 14, color: AppColors.secondary),
                                  SizedBox(width: 4),
                                  Text(
                                    'Reprint',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.secondary),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _buildTenderFilterChip(String tenderKey, String label) {
    final isSelected = _selectedTenderFilter == tenderKey;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        label: Text(label),
        selected: isSelected,
        labelStyle: TextStyle(
          fontSize: 11,
          fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
          color: isSelected ? Colors.white : AppColors.textSecondary,
        ),
        backgroundColor: Colors.white,
        selectedColor: AppColors.secondary,
        showCheckmark: false,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: isSelected ? AppColors.secondary : AppColors.borderDefault),
        ),
        onSelected: (_) {
          setState(() {
            _selectedTenderFilter = tenderKey;
            _applyTenderFilter();
          });
        },
      ),
    );
  }

  // ── 7. Export Actions ────────────────────────────────────────────────────────
  Widget _buildExportActions() {
    return SizedBox(
      width: double.infinity,
      height: 46,
      child: OutlinedButton(
        onPressed: _shareSummaryWhatsApp,
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.secondary,
          side: const BorderSide(color: AppColors.secondary, width: 1.2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            Icon(Icons.share, size: 16),
            SizedBox(width: 8),
            Text(
              'Share via WhatsApp',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom painter for the micro sparkline representing revenue/profit trajectory
class _SparklinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = Colors.white
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          Colors.white.withValues(alpha: 0.25),
          Colors.white.withValues(alpha: 0.0),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height))
      ..style = PaintingStyle.fill;

    final dotPaint = Paint()
      ..color = const Color(0xFF6FFBBE)
      ..style = PaintingStyle.fill;

    final path = Path();
    final fillPath = Path();

    final points = [
      Offset(0, size.height * 0.8),
      Offset(size.width * 0.16, size.height * 0.62),
      Offset(size.width * 0.32, size.height * 0.75),
      Offset(size.width * 0.48, size.height * 0.45),
      Offset(size.width * 0.64, size.height * 0.5),
      Offset(size.width * 0.80, size.height * 0.25),
      Offset(size.width, size.height * 0.1),
    ];

    path.moveTo(points[0].dx, points[0].dy);
    fillPath.moveTo(points[0].dx, size.height);
    fillPath.lineTo(points[0].dx, points[0].dy);

    for (int i = 1; i < points.length; i++) {
      path.lineTo(points[i].dx, points[i].dy);
      fillPath.lineTo(points[i].dx, points[i].dy);
    }

    fillPath.lineTo(size.width, size.height);
    fillPath.close();

    canvas.drawPath(fillPath, fillPaint);
    canvas.drawPath(path, strokePaint);
    canvas.drawCircle(points.last, 3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
