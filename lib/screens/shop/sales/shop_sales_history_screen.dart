import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/sale.dart';
import '../../../models/shop.dart';
import '../../../services/database_helper.dart';
import '../../../services/export_service.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';
import '../receipt_dialog.dart';

/// Sales History & Transaction Audit screen for shop owners.
/// Displays completed transactions, revenue totals, receipt inspection, and CSV export.
class ShopSalesHistoryScreen extends StatefulWidget {
  final Shop shop;

  const ShopSalesHistoryScreen({super.key, required this.shop});

  @override
  State<ShopSalesHistoryScreen> createState() => ShopSalesHistoryScreenState();
}

class ShopSalesHistoryScreenState extends State<ShopSalesHistoryScreen> {
  List<Sale> _sales = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    refreshSales();
  }

  Future<void> refreshSales() async {
    setState(() => _isLoading = true);

    try {
      final sales = await DatabaseHelper.instance.getShopSales(widget.shop.id!);
      if (mounted) {
        setState(() {
          _sales = sales;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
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

  Future<void> _exportSales() async {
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

  @override
  Widget build(BuildContext context) {
    final dateFormatter = DateFormat('dd MMM yyyy, HH:mm');
    final totalRevenue = _sales.fold<double>(0.0, (sum, s) => sum + s.totalAmount);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sales Transactions',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
            ),
            Text(
              '${_sales.length} orders • Total: ${widget.shop.currency} ${totalRevenue.toStringAsFixed(0)}',
              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Export CSV',
            icon: const Icon(Icons.file_download_outlined, color: AppColors.secondary),
            onPressed: _exportSales,
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh, color: AppColors.textPrimary),
            onPressed: refreshSales,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _sales.isEmpty
              ? const Center(
                  child: EmptyStateWidget(
                    icon: Icons.receipt_long_outlined,
                    title: 'No sales recorded yet',
                    description: 'Sales recorded in the Cashier / POS tab will appear here with full digital receipts.',
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  itemCount: _sales.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (ctx, i) {
                    final s = _sales[i];
                    return InkWell(
                      onTap: () => _viewReceipt(s),
                      borderRadius: BorderRadius.circular(12),
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.borderDefault),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: AppColors.tagVioletBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.receipt_rounded, color: AppColors.secondary, size: 22),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        s.receiptNumber,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: Colors.grey.shade200,
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(
                                          s.paymentMethod,
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${dateFormatter.format(s.createdAt)} • ${s.itemsCount} units',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${widget.shop.currency} ${s.totalAmount.toStringAsFixed(0)}',
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (s.profit > 0) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    '+${widget.shop.currency} ${s.profit.toStringAsFixed(0)} profit',
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.tagGreenText,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(width: 6),
                            const Icon(Icons.chevron_right, size: 18, color: AppColors.textMuted),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
