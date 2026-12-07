import 'package:flutter/material.dart';
import '../../../config/supabase_config.dart';
import '../../../models/shop.dart';
import '../../../services/app_mode_service.dart';
import '../../../services/shop_directory_service.dart';
import '../../../theme/app_colors.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Create Main Shop Account Dialog
// ─────────────────────────────────────────────────────────────────────────────

/// Dialog to register a brand new main shop account.
/// Branches are set up subsequently from the shop profile area.
class CreateShopDialog extends StatefulWidget {
  const CreateShopDialog({super.key});

  static Future<Shop?> show(BuildContext context) {
    return showDialog<Shop>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => const CreateShopDialog(),
    );
  }

  @override
  State<CreateShopDialog> createState() => _CreateShopDialogState();
}

class _CreateShopDialogState extends State<CreateShopDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _ownerController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _passwordController = TextEditingController(text: '1234');
  bool _obscurePassword = true;

  String _selectedCurrency = 'KES';
  bool _isSubmitting = false;

  final List<String> _currencies = ['KES', 'USD', 'EUR', 'UGX', 'TZS', 'RWF', 'GBP'];

  @override
  void dispose() {
    _nameController.dispose();
    _ownerController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSubmitting = true);

    if (!SupabaseConfig.isReady) {
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Internet connection required to create and register shop account with the central server.'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    try {
      final regResult = await ShopDirectoryService.instance.registerOnline(
        name: _nameController.text.trim(),
        ownerName: _ownerController.text.trim(),
        phone: _phoneController.text.trim(),
        location: _locationController.text.trim(),
        currency: _selectedCurrency,
        password: _passwordController.text.trim(),
      );

      if (regResult['success'] != true) {
        if (mounted) {
          setState(() => _isSubmitting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(regResult['error']?.toString() ?? 'Failed to register shop online'),
              backgroundColor: AppColors.error,
            ),
          );
        }
        return;
      }

      final cloudId = regResult['cloud_id'] as String?;

      final shop = await AppModeService.instance.signUpShop(
        name: _nameController.text.trim(),
        ownerName: _ownerController.text.trim(),
        phone: _phoneController.text.trim(),
        location: _locationController.text.trim(),
        currency: _selectedCurrency,
        cloudId: cloudId,
      );

      if (mounted) {
        Navigator.pop(context, shop);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Shop "${shop.name}" registered successfully on cloud!'),
            backgroundColor: AppColors.tagGreenText,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create shop: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 450),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.tagVioletBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.storefront_rounded, color: AppColors.secondary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Open Main Shop Account',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Set up your main store profile',
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Shop Name
                const Text('Main Shop Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Sunrise Mini Mart',
                    prefixIcon: Icon(Icons.business_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a shop name' : null,
                ),
                const SizedBox(height: 14),

                // Owner Name
                const Text('Owner / Merchant Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _ownerController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Grace Wanjiku',
                    prefixIcon: Icon(Icons.person_outline, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter the owner name' : null,
                ),
                const SizedBox(height: 14),

                // Phone
                const Text('Phone / M-Pesa Contact', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: 'e.g. +254 712 345 678',
                    prefixIcon: Icon(Icons.phone_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),

                // Password
                const Text('Password / PIN *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    hintText: 'Enter shop password or PIN',
                    prefixIcon: const Icon(Icons.lock_outline, size: 20),
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 18),
                      onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  validator: (v) => (v == null || v.trim().length < 4) ? 'Password must be at least 4 characters' : null,
                ),
                const SizedBox(height: 14),

                // Location & Currency Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Location / Town', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _locationController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. Westlands, Nairobi',
                              prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Currency', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedCurrency,
                            items: _currencies.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                            onChanged: (val) => setState(() => _selectedCurrency = val ?? 'KES'),
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Actions
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Text('Create Main Shop', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Create Branch Dialog (Set up branches from profile area)
// ─────────────────────────────────────────────────────────────────────────────

/// Dialog to set up a new branch under a main shop account.
/// Branches share the main shop's account credentials and currency.
class CreateBranchDialog extends StatefulWidget {
  final Shop mainShop;
  const CreateBranchDialog({super.key, required this.mainShop});

  static Future<Shop?> show(BuildContext context, Shop mainShop) {
    return showDialog<Shop>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => CreateBranchDialog(mainShop: mainShop),
    );
  }

  @override
  State<CreateBranchDialog> createState() => _CreateBranchDialogState();
}

class _CreateBranchDialogState extends State<CreateBranchDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _locationController = TextEditingController();
  final _phoneController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _phoneController.text = widget.mainShop.phone;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _locationController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final branch = await AppModeService.instance.createBranch(
        mainShopId: widget.mainShop.id!,
        name: _nameController.text.trim(),
        location: _locationController.text.trim(),
        phone: _phoneController.text.trim(),
      );

      if (mounted) {
        Navigator.pop(context, branch);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Branch "${branch.name}" created!'),
            backgroundColor: AppColors.tagGreenText,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to create branch: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 450),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.tagVioletBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.add_business_rounded, color: AppColors.secondary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Set Up New Branch',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            'Branch of ${widget.mainShop.name}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Branch Name
                const Text('Branch Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Westlands Branch or Town Outlet',
                    prefixIcon: Icon(Icons.storefront_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter a branch name' : null,
                ),
                const SizedBox(height: 14),

                // Location / Town
                const Text('Branch Location / Town *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _locationController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Mpaka Road, Westlands',
                    prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Please enter the branch location' : null,
                ),
                const SizedBox(height: 14),

                // Phone
                const Text('Branch Phone Contact', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: 'e.g. +254 712 345 678',
                    prefixIcon: Icon(Icons.phone_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),

                // Info banner explaining shared main account
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF0FDFA),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF99F6E4)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline_rounded, color: AppColors.emeraldPrimary, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Branches do not have a separate login. Log into "${widget.mainShop.name}" and switch to this branch anytime.',
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF0F766E),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Actions
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                              )
                            : const Text('Create Branch', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Edit Shop / Branch Profile Dialog
// ─────────────────────────────────────────────────────────────────────────────

/// Dialog to edit shop profile details and manage branches
class EditShopDialog extends StatefulWidget {
  final Shop shop;

  const EditShopDialog({super.key, required this.shop});

  static Future<Shop?> show(BuildContext context, Shop shop) {
    return showDialog<Shop>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => EditShopDialog(shop: shop),
    );
  }

  @override
  State<EditShopDialog> createState() => _EditShopDialogState();
}

class _EditShopDialogState extends State<EditShopDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _ownerController;
  late final TextEditingController _phoneController;
  late final TextEditingController _locationController;

  late String _selectedCurrency;
  bool _isSubmitting = false;
  bool _isDeleting = false;

  final List<String> _currencies = ['KES', 'USD', 'EUR', 'UGX', 'TZS', 'RWF', 'GBP'];

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.shop.name);
    _ownerController = TextEditingController(text: widget.shop.ownerName);
    _phoneController = TextEditingController(text: widget.shop.phone);
    _locationController = TextEditingController(text: widget.shop.location);
    _selectedCurrency = widget.shop.currency;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ownerController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);

    try {
      final updated = widget.shop.copyWith(
        name: _nameController.text.trim(),
        ownerName: _ownerController.text.trim(),
        phone: _phoneController.text.trim(),
        location: _locationController.text.trim(),
        currency: _selectedCurrency,
      );

      final saved = await AppModeService.instance.updateShop(updated);

      if (mounted) {
        Navigator.pop(context, saved);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Shop profile updated!'),
            backgroundColor: AppColors.tagGreenText,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update shop: $e'), backgroundColor: AppColors.error),
        );
      }
    }
  }

  Future<void> _confirmDelete() async {
    final isBranch = widget.shop.isBranch;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isBranch ? 'Delete Branch?' : 'Delete Main Shop?', style: const TextStyle(fontWeight: FontWeight.w800)),
        content: Text(
          isBranch
              ? 'Permanently delete branch "${widget.shop.name}" and its inventory?\n\nThis action cannot be undone.'
              : 'Permanently delete "${widget.shop.name}", all its branches, inventory, and sales data?\n\nThis action cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.error, foregroundColor: Colors.white),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      setState(() => _isDeleting = true);
      try {
        if (isBranch) {
          await AppModeService.instance.deleteBranch(widget.shop.id!);
        } else {
          await AppModeService.instance.deleteShop(widget.shop.id!);
        }
        if (mounted) Navigator.pop(context, null);
      } catch (e) {
        if (mounted) {
          setState(() => _isDeleting = false);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Failed to delete: $e'), backgroundColor: AppColors.error),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isBranch = widget.shop.isBranch;
    final modeService = AppModeService.instance;
    final branches = widget.shop.id != null ? modeService.getBranchesForShop(widget.shop.id!) : <Shop>[];
    final parentMainShop = isBranch ? modeService.currentMainShop : null;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        padding: const EdgeInsets.all(20),
        constraints: const BoxConstraints(maxWidth: 450),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: AppColors.tagVioletBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        isBranch ? Icons.storefront_outlined : Icons.edit_outlined,
                        color: AppColors.secondary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isBranch ? 'Edit Branch Profile' : 'Edit Shop Profile',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            isBranch
                                ? 'Branch of ${parentMainShop?.name ?? "Main Shop"}'
                                : 'Update your main shop information',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // Shop / Branch Name
                Text(
                  isBranch ? 'Branch Name *' : 'Shop Name *',
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _nameController,
                  decoration: InputDecoration(
                    hintText: isBranch ? 'e.g. Westlands Branch' : 'e.g. Sunrise Mini Mart',
                    prefixIcon: const Icon(Icons.business_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                ),
                const SizedBox(height: 14),

                // Owner Name
                const Text('Owner / Manager Name *', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _ownerController,
                  decoration: const InputDecoration(
                    hintText: 'e.g. Jane Mwangi',
                    prefixIcon: Icon(Icons.person_outlined, size: 20),
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Owner name is required' : null,
                ),
                const SizedBox(height: 14),

                // Phone
                const Text('Phone Number', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    hintText: 'e.g. +254 712 345 678',
                    prefixIcon: Icon(Icons.phone_outlined, size: 20),
                  ),
                ),
                const SizedBox(height: 14),

                // Location & Currency Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Location / Town', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _locationController,
                            decoration: const InputDecoration(
                              hintText: 'e.g. Westlands, Nairobi',
                              prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Currency', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          DropdownButtonFormField<String>(
                            initialValue: _selectedCurrency,
                            items: _currencies.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                            onChanged: (val) => setState(() => _selectedCurrency = val ?? 'KES'),
                            decoration: const InputDecoration(
                              contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),

                // ── Branches Section (Only for Main Shops) ────────────────
                if (!isBranch && widget.shop.id != null) ...[
                  const Divider(color: AppColors.borderDefault),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'SHOP BRANCHES',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () async {
                          final newBranch = await CreateBranchDialog.show(context, widget.shop);
                          if (newBranch != null && mounted) {
                            setState(() {});
                          }
                        },
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text(
                          'Add Branch',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.emeraldPrimary,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),

                  if (branches.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: const Center(
                        child: Text(
                          'No branches set up yet for this shop.\nTap "+ Add Branch" to add branch outlets.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                        ),
                      ),
                    )
                  else
                    ...branches.map((b) {
                      final isCurrentActive = modeService.activeShop?.id == b.id;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isCurrentActive ? const Color(0xFFF0FDFA) : Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isCurrentActive ? const Color(0xFF0F766E) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: isCurrentActive ? const Color(0xFF0F766E) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.storefront_rounded,
                                size: 18,
                                color: isCurrentActive ? Colors.white : const Color(0xFF0F766E),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    b.name,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: isCurrentActive ? const Color(0xFF0F766E) : AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    b.location.isNotEmpty ? b.location : 'Branch outlet',
                                    style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                                  ),
                                ],
                              ),
                            ),
                            if (!isCurrentActive)
                              TextButton(
                                onPressed: () {
                                  modeService.switchToBranch(b);
                                  Navigator.pop(context, b);
                                },
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.emeraldPrimary,
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                ),
                                child: const Text('Switch', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                              )
                            else
                              const Icon(Icons.check_circle_rounded, color: Color(0xFF0F766E), size: 18),
                          ],
                        ),
                      );
                    }),
                  const SizedBox(height: 12),
                ],

                // If currently editing a branch, show switch back to main shop button
                if (isBranch && parentMainShop != null) ...[
                  const Divider(color: AppColors.borderDefault),
                  const SizedBox(height: 6),
                  Center(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        modeService.switchToMainShop();
                        Navigator.pop(context, parentMainShop);
                      },
                      icon: const Icon(Icons.swap_horiz_rounded, size: 18),
                      label: Text('Switch back to Main Shop (${parentMainShop.name})'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.emeraldPrimary,
                        side: const BorderSide(color: Color(0xFF0F766E)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Save / Cancel Actions
                Row(
                  children: [
                    Expanded(
                      child: TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel', style: TextStyle(color: AppColors.textSecondary)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: (_isSubmitting || _isDeleting) ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.secondary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 8),
                const Divider(color: AppColors.borderDefault),
                const SizedBox(height: 4),

                // Danger Zone — Delete Shop / Branch
                Center(
                  child: TextButton.icon(
                    onPressed: (_isSubmitting || _isDeleting) ? null : _confirmDelete,
                    icon: _isDeleting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.error),
                          )
                        : const Icon(Icons.delete_forever_outlined, size: 18, color: AppColors.error),
                    label: Text(
                      isBranch ? 'Delete This Branch' : 'Delete Main Shop',
                      style: const TextStyle(color: AppColors.error, fontSize: 13),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Switch Shop & Branch Sheet
// ─────────────────────────────────────────────────────────────────────────────

/// Modal bottom sheet to switch between the Main Shop and its Branches
class SwitchShopSheet extends StatelessWidget {
  const SwitchShopSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const SwitchShopSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final modeService = AppModeService.instance;
    final activeShop = modeService.activeShop;
    final mainShop = modeService.currentMainShop;
    final branches = modeService.currentBranches;

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      padding: const EdgeInsets.all(20),
      child: SafeArea(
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
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Switch Store / Branch',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (mainShop != null)
                  TextButton.icon(
                    onPressed: () async {
                      Navigator.pop(context);
                      await CreateBranchDialog.show(context, mainShop);
                    },
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Branch'),
                    style: TextButton.styleFrom(foregroundColor: AppColors.secondary),
                  ),
              ],
            ),
            const Text(
              'Switch between your main shop and registered branch outlets',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 16),

            // ── Main Shop Entry ──────────────────────────────────────────
            if (mainShop != null) ...[
              const Text(
                'MAIN SHOP ACCOUNT',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 6),
              ListTile(
                onTap: () {
                  Navigator.pop(context);
                  modeService.switchToMainShop();
                },
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (activeShop?.id == mainShop.id) ? AppColors.secondary : AppColors.tagVioletBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Icons.store_mall_directory_rounded,
                    color: (activeShop?.id == mainShop.id) ? Colors.white : AppColors.secondary,
                    size: 22,
                  ),
                ),
                title: Row(
                  children: [
                    Flexible(
                      child: Text(
                        mainShop.name,
                        style: TextStyle(
                          fontWeight: (activeShop?.id == mainShop.id) ? FontWeight.w800 : FontWeight.w600,
                          fontSize: 14,
                          color: AppColors.textPrimary,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF0FDFA),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: const Color(0xFF99F6E4)),
                      ),
                      child: const Text(
                        'MAIN STORE',
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF0F766E),
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  '${mainShop.location.isEmpty ? "HQ" : mainShop.location} (${mainShop.currency})',
                  style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: (activeShop?.id == mainShop.id)
                    ? const Icon(Icons.check_circle, color: AppColors.secondary)
                    : null,
                tileColor: (activeShop?.id == mainShop.id) ? AppColors.tagVioletBg.withValues(alpha: 0.5) : null,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              const SizedBox(height: 12),
            ],

            // ── Branches of this Main Shop ───────────────────────────────
            const Text(
              'BRANCHES & OUTLETS',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),

            if (branches.isEmpty) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Color(0xFF94A3B8), size: 18),
                    const SizedBox(width: 10),
                    const Expanded(
                      child: Text(
                        'No branches set up yet. Tap "+ Add Branch" above to add branch outlets.',
                        style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              ...branches.map((b) {
                final isSelected = (activeShop?.id == b.id);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: ListTile(
                    onTap: () {
                      Navigator.pop(context);
                      modeService.switchToBranch(b);
                    },
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isSelected ? const Color(0xFF0F766E) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        Icons.storefront_rounded,
                        color: isSelected ? Colors.white : const Color(0xFF0F766E),
                        size: 22,
                      ),
                    ),
                    title: Row(
                      children: [
                        Flexible(
                          child: Text(
                            b.name,
                            style: TextStyle(
                              fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                              fontSize: 14,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'BRANCH',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF64748B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    subtitle: Text(
                      '${b.location.isEmpty ? "Branch Outlet" : b.location} • ${b.currency}',
                      style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: isSelected
                        ? const Icon(Icons.check_circle, color: Color(0xFF0F766E))
                        : null,
                    tileColor: isSelected ? const Color(0xFFF0FDFA) : null,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                );
              }),
            ],
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}
