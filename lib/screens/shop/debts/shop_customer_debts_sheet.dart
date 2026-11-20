import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/customer_debt.dart';
import '../../../models/shop.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';

/// Modal bottom sheet / screen to manage customer credit debts,
/// record repayments, and reconcile debts when paid.
class ShopCustomerDebtsSheet extends StatefulWidget {
  final Shop shop;
  final VoidCallback? onDebtChanged;

  const ShopCustomerDebtsSheet({
    super.key,
    required this.shop,
    this.onDebtChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required Shop shop,
    VoidCallback? onDebtChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ShopCustomerDebtsSheet(
        shop: shop,
        onDebtChanged: onDebtChanged,
      ),
    );
  }

  @override
  State<ShopCustomerDebtsSheet> createState() => _ShopCustomerDebtsSheetState();
}

class _ShopCustomerDebtsSheetState extends State<ShopCustomerDebtsSheet> {
  List<CustomerDebt> _debts = [];
  bool _isLoading = true;
  String _selectedFilter = 'All'; // 'All', 'Active', 'Reconciled'
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadDebts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadDebts() async {
    setState(() => _isLoading = true);
    try {
      final all = await DatabaseHelper.instance.getCustomerDebts(widget.shop.id!);
      if (mounted) {
        setState(() {
          _debts = all;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<CustomerDebt> get _filteredDebts {
    return _debts.where((d) {
      if (_selectedFilter == 'Active') {
        if (d.isReconciled) return false;
      } else if (_selectedFilter == 'Reconciled') {
        if (!d.isReconciled) return false;
      }

      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchName = d.customerName.toLowerCase().contains(query);
        final matchPhone = (d.customerPhone ?? '').toLowerCase().contains(query);
        final matchReceipt = (d.receiptNumber ?? '').toLowerCase().contains(query);
        return matchName || matchPhone || matchReceipt;
      }

      return true;
    }).toList();
  }

  double get _totalOutstanding => _debts.where((d) => !d.isReconciled).fold(0.0, (sum, d) => sum + d.remainingAmount);
  int get _activeCount => _debts.where((d) => !d.isReconciled).length;
  int get _reconciledCount => _debts.where((d) => d.isReconciled).length;

  Future<void> _showReconcileDialog(CustomerDebt debt) async {
    final remaining = debt.remainingAmount;
    final amountController = TextEditingController(text: remaining.toStringAsFixed(0));
    String paymentMethod = 'Cash';
    final notesController = TextEditingController();
    bool isFullPayment = true;

    final success = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final entered = double.tryParse(amountController.text) ?? 0.0;
          final isReconcilingFull = entered >= remaining - 0.001;

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.secondary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.secondary, size: 20),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Reconcile Customer Debt',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          debt.customerName,
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                        ),
                        if (debt.customerPhone != null && debt.customerPhone!.isNotEmpty)
                          Text('Phone: ${debt.customerPhone}', style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        const Divider(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Outstanding Debt:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                            Text(
                              '${widget.shop.currency} ${NumberFormat('#,##0.00').format(remaining)}',
                              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: AppColors.error),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Quick toggle: Full vs Partial
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setDialogState(() {
                              isFullPayment = true;
                              amountController.text = remaining.toStringAsFixed(0);
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: isFullPayment ? AppColors.secondary.withValues(alpha: 0.1) : null,
                            side: BorderSide(color: isFullPayment ? AppColors.secondary : AppColors.borderDefault),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Full Balance', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () {
                            setDialogState(() {
                              isFullPayment = false;
                            });
                          },
                          style: OutlinedButton.styleFrom(
                            backgroundColor: !isFullPayment ? AppColors.secondary.withValues(alpha: 0.1) : null,
                            side: BorderSide(color: !isFullPayment ? AppColors.secondary : AppColors.borderDefault),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                          child: const Text('Partial Payment', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Payment Amount Input
                  const Text('Amount to Pay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: amountController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      prefixText: '${widget.shop.currency} ',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                    onChanged: (val) {
                      setDialogState(() {
                        final valD = double.tryParse(val) ?? 0.0;
                        isFullPayment = (valD >= remaining - 0.001);
                      });
                    },
                  ),
                  const SizedBox(height: 12),

                  // Payment Tender
                  const Text('Payment Method', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(
                    children: ['Cash', 'M-Pesa'].map((pm) {
                      final isSel = paymentMethod == pm;
                      return Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: InkWell(
                            onTap: () => setDialogState(() => paymentMethod = pm),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              decoration: BoxDecoration(
                                color: isSel ? AppColors.secondary : Colors.grey.shade100,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: isSel ? AppColors.secondary : AppColors.borderDefault),
                              ),
                              child: Text(
                                pm,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isSel ? Colors.white : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  // Optional Notes
                  TextFormField(
                    controller: notesController,
                    decoration: InputDecoration(
                      hintText: 'Notes (Optional, e.g. M-Pesa Ref)',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    ),
                  ),

                  if (isReconcilingFull) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: AppColors.tagGreenBg,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: const [
                          Icon(Icons.check_circle_rounded, size: 14, color: AppColors.tagGreenText),
                          SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'This payment clears the debt in full and reconciles the account.',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.tagGreenText),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final amount = double.tryParse(amountController.text) ?? 0.0;
                  if (amount <= 0) return;

                  try {
                    await DatabaseHelper.instance.recordDebtPayment(
                      debtId: debt.id!,
                      amount: amount,
                      paymentMethod: paymentMethod,
                      notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                    );
                    if (ctx.mounted) Navigator.pop(ctx, true);
                  } catch (e) {
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(content: Text('Payment failed: $e'), backgroundColor: AppColors.error),
                      );
                    }
                  }
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.secondary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(isReconcilingFull ? 'Reconcile Debt' : 'Record Payment'),
              ),
            ],
          );
        },
      ),
    );

    if (success == true) {
      widget.onDebtChanged?.call();
      await _loadDebts();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment recorded and customer ledger updated!'),
            backgroundColor: AppColors.emeraldPrimary,
          ),
        );
      }
    }
  }

  Future<void> _viewPaymentHistory(CustomerDebt debt) async {
    final payments = await DatabaseHelper.instance.getDebtPayments(debt.id!);

    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: AppColors.borderDefault, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(debt.customerName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    Text(
                      'Original Debt: ${widget.shop.currency} ${NumberFormat('#,##0.00').format(debt.totalAmount)}',
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: debt.isReconciled ? AppColors.tagGreenBg : AppColors.tagOrangeBg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    debt.isReconciled ? 'RECONCILED' : 'OUTSTANDING',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: debt.isReconciled ? AppColors.tagGreenText : AppColors.tagOrangeText,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 20),
            const Text('Payment History', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (payments.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text('No payments recorded yet for this debt.', style: TextStyle(color: AppColors.textMuted)),
                ),
              )
            else
              ...payments.map((p) => Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat('yyyy-MM-dd HH:mm').format(p.paidAt),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                            Text('Tender: ${p.paymentMethod}${p.notes != null ? ' - ${p.notes}' : ''}',
                                style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                          ],
                        ),
                        Text(
                          '+${widget.shop.currency} ${NumberFormat('#,##0.00').format(p.amount)}',
                          style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.emeraldPrimary, fontSize: 13),
                        ),
                      ],
                    ),
                  )),
            const SizedBox(height: 14),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Header Drag Handle
          const SizedBox(height: 12),
          Center(
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderDefault,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Title Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.secondary.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.people_alt_rounded, color: AppColors.secondary, size: 20),
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Customer Credit & Debts',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // Overview KPI Card
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF0F172A), Color(0xFF1E293B)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'TOTAL OUTSTANDING DEBT',
                          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.5),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${widget.shop.currency} ${NumberFormat('#,##0.00').format(_totalOutstanding)}',
                          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                  ),
                  Container(width: 1, height: 36, color: Colors.white24),
                  const SizedBox(width: 14),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Row(
                        children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: Colors.amber, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text('$_activeCount Active', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Container(width: 8, height: 8, decoration: const BoxDecoration(color: AppColors.mintAccent, shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text('$_reconciledCount Cleared', style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 11, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Search & Filter
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: [
                Expanded(
                  child: SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search customer or phone...',
                        hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                        prefixIcon: const Icon(Icons.search, size: 18),
                        contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                        filled: true,
                        fillColor: AppColors.surfaceContainerHigh,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Filter chips
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(
              children: ['All', 'Active', 'Reconciled'].map((f) {
                final isSel = _selectedFilter == f;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: isSel ? Colors.white : AppColors.textPrimary)),
                    selected: isSel,
                    selectedColor: AppColors.secondary,
                    backgroundColor: AppColors.surfaceContainerHigh,
                    onSelected: (val) {
                      if (val) setState(() => _selectedFilter = f);
                    },
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),

          // Debt List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.secondary))
                : _filteredDebts.isEmpty
                    ? Center(
                        child: EmptyStateWidget(
                          icon: Icons.assignment_turned_in_outlined,
                          title: _debts.isEmpty ? 'No Customer Debts' : 'No Matching Debts',
                          description: _debts.isEmpty
                              ? 'When customers buy on credit at the Cashier, their debt and repayment records will appear here.'
                              : 'Try adjusting your search query or filter chip.',
                          accentColor: AppColors.secondary,
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
                        itemCount: _filteredDebts.length,
                        itemBuilder: (ctx, idx) {
                          final debt = _filteredDebts[idx];
                          final progress = debt.totalAmount > 0 ? (debt.amountPaid / debt.totalAmount).clamp(0.0, 1.0) : 0.0;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: debt.isOverdue
                                    ? Colors.red.shade200
                                    : (debt.isReconciled ? Colors.green.shade100 : AppColors.borderDefault),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.03),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top row: Customer Name & Status
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Row(
                                        children: [
                                          CircleAvatar(
                                            radius: 16,
                                            backgroundColor: debt.isReconciled ? AppColors.tagGreenBg : const Color(0xFFE2E8F0),
                                            child: Text(
                                              debt.customerName.isNotEmpty ? debt.customerName[0].toUpperCase() : 'C',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13,
                                                color: debt.isReconciled ? AppColors.tagGreenText : AppColors.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  debt.customerName,
                                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                if (debt.customerPhone != null && debt.customerPhone!.isNotEmpty)
                                                  Text(
                                                    debt.customerPhone!,
                                                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: debt.isReconciled
                                            ? AppColors.tagGreenBg
                                            : (debt.amountPaid > 0 ? AppColors.tagOrangeBg : Colors.red.shade50),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        debt.isReconciled
                                            ? 'RECONCILED'
                                            : (debt.amountPaid > 0 ? 'PARTIAL' : 'UNPAID'),
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.w800,
                                          color: debt.isReconciled
                                              ? AppColors.tagGreenText
                                              : (debt.amountPaid > 0 ? AppColors.tagOrangeText : Colors.red.shade700),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),

                                // Amount & Dates Row
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('Balance Due', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                                        Text(
                                          '${widget.shop.currency} ${NumberFormat('#,##0.00').format(debt.remainingAmount)}',
                                          style: TextStyle(
                                            fontSize: 15,
                                            fontWeight: FontWeight.w900,
                                            color: debt.isReconciled ? AppColors.tagGreenText : AppColors.error,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        const Text('Total Credit', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                                        Text(
                                          '${widget.shop.currency} ${NumberFormat('#,##0.00').format(debt.totalAmount)}',
                                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),

                                // Progress bar
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(4),
                                  child: LinearProgressIndicator(
                                    value: progress,
                                    minHeight: 6,
                                    backgroundColor: Colors.grey.shade200,
                                    valueColor: AlwaysStoppedAnimation<Color>(
                                      debt.isReconciled ? AppColors.emeraldPrimary : AppColors.secondary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 8),

                                // Details line: Date & Due Date & Notes
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      'Date: ${DateFormat('dd MMM yyyy').format(debt.createdAt)}',
                                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                    ),
                                    if (debt.dueDate != null)
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.calendar_today_rounded,
                                            size: 11,
                                            color: debt.isOverdue ? Colors.red : AppColors.textMuted,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            'Due: ${DateFormat('dd MMM yyyy').format(debt.dueDate!)}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: debt.isOverdue ? FontWeight.w800 : FontWeight.w500,
                                              color: debt.isOverdue ? Colors.red : AppColors.textMuted,
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                                if (debt.notes != null && debt.notes!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Note: ${debt.notes}',
                                    style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.textSecondary),
                                  ),
                                ],
                                const SizedBox(height: 10),

                                // Actions
                                Row(
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _viewPaymentHistory(debt),
                                      icon: const Icon(Icons.history_rounded, size: 14),
                                      label: const Text('History', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                                      style: OutlinedButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        minimumSize: const Size(0, 32),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                    ),
                                    const Spacer(),
                                    if (!debt.isReconciled)
                                      ElevatedButton.icon(
                                        onPressed: () => _showReconcileDialog(debt),
                                        icon: const Icon(Icons.check_rounded, size: 15),
                                        label: const Text('Reconcile / Pay', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: AppColors.secondary,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                          minimumSize: const Size(0, 32),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                        ),
                                      )
                                    else
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: AppColors.tagGreenBg,
                                          borderRadius: BorderRadius.circular(8),
                                        ),
                                        child: const Row(
                                          children: [
                                            Icon(Icons.done_all_rounded, size: 14, color: AppColors.tagGreenText),
                                            SizedBox(width: 4),
                                            Text(
                                              'Reconciled',
                                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.tagGreenText),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
