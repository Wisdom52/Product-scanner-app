import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../models/shop.dart';
import '../../../models/shop_expense.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../../../widgets/empty_state.dart';

/// Modal bottom sheet to manage, record, edit, and track shop expenses
class ShopExpensesSheet extends StatefulWidget {
  final Shop shop;
  final VoidCallback? onExpensesChanged;

  const ShopExpensesSheet({
    super.key,
    required this.shop,
    this.onExpensesChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required Shop shop,
    VoidCallback? onExpensesChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ShopExpensesSheet(
        shop: shop,
        onExpensesChanged: onExpensesChanged,
      ),
    );
  }

  @override
  State<ShopExpensesSheet> createState() => _ShopExpensesSheetState();
}

class _ShopExpensesSheetState extends State<ShopExpensesSheet> {
  List<ShopExpense> _expenses = [];
  bool _isLoading = true;
  String _selectedCategory = 'All';
  String _selectedPeriod = 'All'; // 'All', 'This Month', 'This Week', 'Today'
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadExpenses();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  DateTime? get _filterStartDate {
    final now = DateTime.now();
    switch (_selectedPeriod) {
      case 'Today':
        return DateTime(now.year, now.month, now.day);
      case 'This Week':
        return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 7));
      case 'This Month':
        return DateTime(now.year, now.month, now.day).subtract(const Duration(days: 30));
      default:
        return null;
    }
  }

  DateTime? get _filterEndDate {
    if (_selectedPeriod == 'All') return null;
    return DateTime.now().add(const Duration(days: 1));
  }

  Future<void> _loadExpenses() async {
    setState(() => _isLoading = true);
    try {
      final items = await DatabaseHelper.instance.getExpenses(
        shopId: widget.shop.id!,
        startDate: _filterStartDate,
        endDate: _filterEndDate,
        category: _selectedCategory == 'All' ? null : _selectedCategory,
      );
      if (mounted) {
        setState(() {
          _expenses = items;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<ShopExpense> get _filteredExpenses {
    if (_searchQuery.trim().isEmpty) return _expenses;
    final q = _searchQuery.toLowerCase().trim();
    return _expenses.where((e) {
      return e.title.toLowerCase().contains(q) ||
          e.category.toLowerCase().contains(q) ||
          (e.notes != null && e.notes!.toLowerCase().contains(q)) ||
          e.paymentMethod.toLowerCase().contains(q);
    }).toList();
  }

  double get _totalFilteredExpenses {
    return _filteredExpenses.fold<double>(0.0, (sum, e) => sum + e.amount);
  }

  IconData _categoryIcon(String category) {
    switch (category) {
      case 'Rent':
        return Icons.home_work_rounded;
      case 'Utilities (Water, Power)':
        return Icons.bolt_rounded;
      case 'Staff Wages & Salaries':
        return Icons.people_alt_rounded;
      case 'Transport & Delivery':
        return Icons.local_shipping_rounded;
      case 'Packaging & Supplies':
        return Icons.inventory_2_rounded;
      case 'Repairs & Maintenance':
        return Icons.build_circle_rounded;
      case 'Meals & Refreshments':
        return Icons.restaurant_rounded;
      case 'Airtime & Internet':
        return Icons.phone_android_rounded;
      case 'Licenses & Permits':
        return Icons.verified_user_rounded;
      default:
        return Icons.receipt_long_rounded;
    }
  }

  Future<void> _openRecordExpenseDialog({ShopExpense? existingExpense}) async {
    final isEditing = existingExpense != null;
    final titleController = TextEditingController(text: existingExpense?.title ?? '');
    final amountController = TextEditingController(
      text: existingExpense != null ? existingExpense.amount.toStringAsFixed(0) : '',
    );
    final notesController = TextEditingController(text: existingExpense?.notes ?? '');
    String selectedCat = existingExpense?.category ?? ShopExpense.categories.first;
    String selectedPm = existingExpense?.paymentMethod ?? 'Cash';
    DateTime selectedDate = existingExpense?.expenseDate ?? DateTime.now();

    final quickTitles = [
      'Shop Rent',
      'Electricity / Token',
      'Water Bill',
      'Transport / Boda',
      'Casual Staff Wages',
      'Packaging Carrier Bags',
      'Lunch / Refreshments',
      'Airtime / Data Bundle',
    ];

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final keyboardSpace = MediaQuery.of(ctx).viewInsets.bottom;
          return Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + keyboardSpace),
            child: SafeArea(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        decoration: BoxDecoration(
                          color: AppColors.borderDefault,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: AppColors.tagRedBg,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(Icons.receipt_long_rounded, color: Color(0xFFE11D48), size: 20),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              isEditing ? 'Edit Shop Expense' : 'Record Shop Expense',
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Quick Title Suggestions
                    if (!isEditing) ...[
                      const Text(
                        'Quick Suggestions:',
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: quickTitles.map((t) {
                          return InkWell(
                            onTap: () {
                              setDialogState(() {
                                titleController.text = t;
                                // Auto-select sensible category
                                if (t.contains('Rent')) {
                                  selectedCat = 'Rent';
                                } else if (t.contains('Electricity') || t.contains('Water')) {
                                  selectedCat = 'Utilities (Water, Power)';
                                } else if (t.contains('Transport')) {
                                  selectedCat = 'Transport & Delivery';
                                } else if (t.contains('Wages')) {
                                  selectedCat = 'Staff Wages & Salaries';
                                } else if (t.contains('Packaging')) {
                                  selectedCat = 'Packaging & Supplies';
                                } else if (t.contains('Lunch')) {
                                  selectedCat = 'Meals & Refreshments';
                                } else if (t.contains('Airtime')) {
                                  selectedCat = 'Airtime & Internet';
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppColors.borderDefault),
                              ),
                              child: Text(
                                t,
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // Expense Title
                    const Text('Expense Description / Title *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: titleController,
                      decoration: InputDecoration(
                        hintText: 'e.g. Monthly Shop Rent or Packaging Bags',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Amount & Payment Method
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Amount (${widget.shop.currency}) *',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: amountController,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                decoration: InputDecoration(
                                  hintText: 'e.g. 1500',
                                  prefixText: '${widget.shop.currency} ',
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Payment *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              DropdownButtonFormField<String>(
                                initialValue: selectedPm,
                                isExpanded: true,
                                decoration: InputDecoration(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                items: ShopExpense.paymentMethods
                                    .map((pm) => DropdownMenuItem(value: pm, child: Text(pm, style: const TextStyle(fontSize: 13))))
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) setDialogState(() => selectedPm = val);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Category
                    const Text('Expense Category *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    DropdownButtonFormField<String>(
                      initialValue: selectedCat,
                      isExpanded: true,
                      decoration: InputDecoration(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      items: ShopExpense.categories
                          .map((c) => DropdownMenuItem(
                                value: c,
                                child: Row(
                                  children: [
                                    Icon(_categoryIcon(c), size: 16, color: AppColors.secondary),
                                    const SizedBox(width: 8),
                                    Expanded(child: Text(c, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis)),
                                  ],
                                ),
                              ))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) setDialogState(() => selectedCat = val);
                      },
                    ),
                    const SizedBox(height: 14),

                    // Date Picker
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Expense Date *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: ctx,
                                    initialDate: selectedDate,
                                    firstDate: DateTime(2020),
                                    lastDate: DateTime.now().add(const Duration(days: 1)),
                                  );
                                  if (picked != null) {
                                    setDialogState(() => selectedDate = picked);
                                  }
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                  decoration: BoxDecoration(
                                    border: Border.all(color: AppColors.borderDefault),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today_rounded, size: 16, color: AppColors.secondary),
                                      const SizedBox(width: 8),
                                      Text(
                                        DateFormat('dd MMM yyyy').format(selectedDate),
                                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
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
                    const SizedBox(height: 14),

                    // Notes / Receipt reference
                    const Text('Notes / Receipt No. (Optional)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: notesController,
                      decoration: InputDecoration(
                        hintText: 'e.g. Receipt #1234 or paid to John',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Submit Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () async {
                          final title = titleController.text.trim();
                          final amount = double.tryParse(amountController.text.trim()) ?? 0.0;
                          if (title.isEmpty) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Please enter an expense title')),
                            );
                            return;
                          }
                          if (amount <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Amount must be greater than 0')),
                            );
                            return;
                          }

                          Navigator.pop(ctx);

                          if (isEditing) {
                            final updated = existingExpense.copyWith(
                              title: title,
                              amount: amount,
                              category: selectedCat,
                              paymentMethod: selectedPm,
                              expenseDate: selectedDate,
                              notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                            );
                            await DatabaseHelper.instance.updateExpense(updated);
                          } else {
                            final newExpense = ShopExpense(
                              shopId: widget.shop.id!,
                              title: title,
                              amount: amount,
                              category: selectedCat,
                              paymentMethod: selectedPm,
                              expenseDate: selectedDate,
                              notes: notesController.text.trim().isEmpty ? null : notesController.text.trim(),
                              createdAt: DateTime.now(),
                            );
                            await DatabaseHelper.instance.createExpense(newExpense);
                          }

                          widget.onExpensesChanged?.call();
                          _loadExpenses();
                        },
                        icon: const Icon(Icons.check_rounded),
                        label: Text(
                          isEditing ? 'Update Expense' : 'Save Expense',
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _confirmDeleteExpense(ShopExpense expense) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Expense', style: TextStyle(fontWeight: FontWeight.w800)),
        content: Text('Are you sure you want to delete "${expense.title}" (${widget.shop.currency} ${NumberFormat('#,##0').format(expense.amount)})?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && expense.id != null) {
      await DatabaseHelper.instance.deleteExpense(expense.id!);
      widget.onExpensesChanged?.call();
      _loadExpenses();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currency = widget.shop.currency;

    return Container(
      height: MediaQuery.of(context).size.height * 0.90,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Drag handle & Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderDefault,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: AppColors.tagRedBg,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(Icons.receipt_long_rounded, color: Color(0xFFE11D48), size: 22),
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Shop Expenses',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            Text(
                              '${widget.shop.name} • Outflows & Overheads',
                              style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Total Expenses Hero Card & Add Button
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFF991B1B), // Dark Crimson
                    Color(0xFFBE123C), // Rose Carmine
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF991B1B).withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOTAL OPERATING EXPENSES',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.6,
                          color: Color(0xFFFECDD3),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '$currency ${NumberFormat('#,##0').format(_totalFilteredExpenses)}',
                        style: const TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${_filteredExpenses.length} expense entries recorded',
                        style: const TextStyle(fontSize: 11, color: Color(0xFFFEE2E2)),
                      ),
                    ],
                  ),
                  ElevatedButton.icon(
                    onPressed: () => _openRecordExpenseDialog(),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Add Expense', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: const Color(0xFF991B1B),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Period Filters
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Row(
              children: ['All', 'This Month', 'This Week', 'Today'].map((period) {
                final isSelected = _selectedPeriod == period;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(period),
                    selected: isSelected,
                    selectedColor: AppColors.secondary,
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? Colors.white : AppColors.textSecondary,
                    ),
                    onSelected: (val) {
                      if (val) {
                        setState(() => _selectedPeriod = period);
                        _loadExpenses();
                      }
                    },
                  ),
                );
              }).toList(),
            ),
          ),

          // Search & Category Filters
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
            child: TextField(
              controller: _searchController,
              decoration: InputDecoration(
                hintText: 'Search expenses by title or category...',
                hintStyle: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                prefixIcon: const Icon(Icons.search, size: 18),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                    : null,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                fillColor: AppColors.surfaceContainerLow,
                filled: true,
              ),
              onChanged: (val) => setState(() => _searchQuery = val),
            ),
          ),

          // Category Chips Horizontal Scroll
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
            child: Row(
              children: ['All', ...ShopExpense.categories].map((cat) {
                final isSelected = _selectedCategory == cat;
                return Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: FilterChip(
                    label: Text(cat),
                    selected: isSelected,
                    selectedColor: const Color(0xFFFEE2E2),
                    checkmarkColor: const Color(0xFF991B1B),
                    labelStyle: TextStyle(
                      fontSize: 11,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? const Color(0xFF991B1B) : AppColors.textSecondary,
                    ),
                    onSelected: (val) {
                      setState(() => _selectedCategory = val ? cat : 'All');
                      _loadExpenses();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 6),

          // Expenses List
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator())
                : _filteredExpenses.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.receipt_long_outlined,
                        title: 'No Expenses Recorded',
                        description: _searchQuery.isNotEmpty
                            ? 'No expenses matched "$_searchQuery".'
                            : 'Keep track of shop rent, electricity, transport, and wages.',
                        actionLabel: 'Record First Expense',
                        onAction: () => _openRecordExpenseDialog(),
                        accentColor: AppColors.secondary,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                        itemCount: _filteredExpenses.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final expense = _filteredExpenses[i];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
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
                                // Category Icon
                                Container(
                                  width: 40,
                                  height: 40,
                                  decoration: BoxDecoration(
                                    color: AppColors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Icon(
                                    _categoryIcon(expense.category),
                                    size: 20,
                                    color: AppColors.secondary,
                                  ),
                                ),
                                const SizedBox(width: 12),

                                // Title & Details
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        expense.title,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: AppColors.surfaceContainerHigh,
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              expense.category,
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppColors.textSecondary),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '${expense.paymentMethod} • ${DateFormat('dd MMM yyyy').format(expense.expenseDate)}',
                                            style: const TextStyle(fontSize: 10, color: AppColors.textMuted),
                                          ),
                                        ],
                                      ),
                                      if (expense.notes != null && expense.notes!.isNotEmpty) ...[
                                        const SizedBox(height: 3),
                                        Text(
                                          expense.notes!,
                                          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary, fontStyle: FontStyle.italic),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                // Amount & Menu
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      '- $currency ${NumberFormat('#,##0').format(expense.amount)}',
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFFDC2626), // Strong Red for Outflow
                                      ),
                                    ),
                                    PopupMenuButton<String>(
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(Icons.more_horiz, size: 18, color: AppColors.textMuted),
                                      onSelected: (val) {
                                        if (val == 'edit') {
                                          _openRecordExpenseDialog(existingExpense: expense);
                                        } else if (val == 'delete') {
                                          _confirmDeleteExpense(expense);
                                        }
                                      },
                                      itemBuilder: (ctx) => [
                                        const PopupMenuItem(
                                          value: 'edit',
                                          child: Row(
                                            children: [
                                              Icon(Icons.edit_outlined, size: 16),
                                              SizedBox(width: 8),
                                              Text('Edit', style: TextStyle(fontSize: 13)),
                                            ],
                                          ),
                                        ),
                                        const PopupMenuItem(
                                          value: 'delete',
                                          child: Row(
                                            children: [
                                              Icon(Icons.delete_outline, size: 16, color: AppColors.error),
                                              SizedBox(width: 8),
                                              Text('Delete', style: TextStyle(fontSize: 13, color: AppColors.error)),
                                            ],
                                          ),
                                        ),
                                      ],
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
