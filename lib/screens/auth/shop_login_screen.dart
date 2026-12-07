import 'package:flutter/material.dart';
import '../../config/supabase_config.dart';
import '../../models/shop.dart';
import '../../services/app_mode_service.dart';
import '../../services/database_helper.dart';
import '../../services/shop_directory_service.dart';
import '../../theme/app_colors.dart';
import '../shop/account/shop_dialogs.dart';

/// Duka Login Screen — authenticates merchants using Shop Name, Phone Number, and Password.
/// Credentials and shop details are stored in Supabase and cached in SQLite so the merchant can go offline.
class ShopLoginScreen extends StatefulWidget {
  const ShopLoginScreen({super.key});

  @override
  State<ShopLoginScreen> createState() => _ShopLoginScreenState();
}

class _ShopLoginScreenState extends State<ShopLoginScreen> {
  Shop? _selectedShop;
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _pinController = TextEditingController();

  bool _obscurePassword = true;
  bool _keepLoggedIn = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final mainShops = AppModeService.instance.mainShops;
    if (mainShops.isNotEmpty) {
      _selectedShop = mainShops.first;
      _phoneController.text = _formatPhoneForInput(_selectedShop!.phone);
    }
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  String _formatPhoneForInput(String phone) {
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('254') && digits.length >= 12) {
      final sub = digits.substring(3);
      return '${sub.substring(0, 3)} ${sub.substring(3, 6)} ${sub.substring(6)}';
    } else if (digits.startsWith('0') && digits.length >= 10) {
      final sub = digits.substring(1);
      return '${sub.substring(0, 3)} ${sub.substring(3, 6)} ${sub.substring(6)}';
    } else if (digits.length == 9) {
      return '${digits.substring(0, 3)} ${digits.substring(3, 6)} ${digits.substring(6)}';
    }
    return phone;
  }

  void _login() async {
    final phone = _phoneController.text.trim();
    final password = _pinController.text.trim();

    final mainShops = AppModeService.instance.mainShops;

    if (_selectedShop == null && mainShops.isEmpty) {
      setState(() {
        _errorMessage = 'No Duka registered yet. Please register your Duka first.';
      });
      return;
    }

    final targetShop = (_selectedShop != null && _selectedShop!.isMainShop)
        ? _selectedShop!
        : (mainShops.isNotEmpty ? mainShops.first : null);

    if (targetShop == null) {
      setState(() {
        _errorMessage = 'Please select a Duka to login.';
      });
      return;
    }

    if (phone.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter your registered phone number.';
      });
      return;
    }

    if (password.isEmpty) {
      setState(() {
        _errorMessage = 'Please enter your password or PIN.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    // 1. Authentication happens online against Supabase database (like admin auth)
    if (!SupabaseConfig.isReady) {
      setState(() {
        _isLoading = false;
        _errorMessage =
            'Internet connection required to log in. Please connect to authenticate your shop. Once logged in, you can turn off data and use the app completely offline.';
      });
      return;
    }

    try {
      final onlineRes = await ShopDirectoryService.instance.loginOnline(
        name: targetShop.name,
        phone: phone,
        password: password,
      );

      if (onlineRes['success'] != true) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _errorMessage = onlineRes['error']?.toString() ?? 'Authentication failed.';
          });
        }
        return;
      }

      // Supabase verified credentials successfully!
      final cloudShopData = onlineRes['shop'];
      String? cloudId;
      String cloudName = targetShop.name;
      String cloudOwner = targetShop.ownerName;
      String cloudPhone = targetShop.phone;
      String cloudLocation = targetShop.location;
      String cloudCurrency = targetShop.currency;

      if (cloudShopData is Map) {
        cloudId = cloudShopData['id']?.toString();
        if (cloudShopData['name'] != null) cloudName = cloudShopData['name'].toString();
        if (cloudShopData['owner_name'] != null) cloudOwner = cloudShopData['owner_name'].toString();
        if (cloudShopData['phone'] != null) cloudPhone = cloudShopData['phone'].toString();
        if (cloudShopData['location'] != null) cloudLocation = cloudShopData['location'].toString();
        if (cloudShopData['currency'] != null) cloudCurrency = cloudShopData['currency'].toString();
      }

      // 2. Sync shop profile metadata into SQLite without storing password
      final allShops = await DatabaseHelper.instance.getShops();
      Shop? localMatch;
      for (final s in allShops) {
        if (s.id == targetShop.id || s.name.trim().toLowerCase() == cloudName.trim().toLowerCase()) {
          localMatch = s;
          break;
        }
      }

      final Shop activeShop;
      if (localMatch != null) {
        final updated = localMatch.copyWith(
          name: cloudName,
          ownerName: cloudOwner.isNotEmpty ? cloudOwner : localMatch.ownerName,
          phone: cloudPhone.isNotEmpty ? cloudPhone : localMatch.phone,
          location: cloudLocation.isNotEmpty ? cloudLocation : localMatch.location,
          currency: cloudCurrency,
        );
        await DatabaseHelper.instance.updateShop(updated);
        if (cloudId != null && cloudId.isNotEmpty) {
          await ShopDirectoryService.instance.associateCloudId(updated.id!, cloudId);
        }
        activeShop = updated;
      } else {
        final newShop = Shop(
          name: cloudName,
          ownerName: cloudOwner.isNotEmpty ? cloudOwner : 'Shop Owner',
          phone: cloudPhone,
          location: cloudLocation,
          currency: cloudCurrency,
        );
        final id = await DatabaseHelper.instance.insertShop(newShop);
        final created = newShop.copyWith(id: id);
        if (cloudId != null && cloudId.isNotEmpty) {
          await ShopDirectoryService.instance.associateCloudId(id, cloudId);
        }
        activeShop = created;
      }

      await AppModeService.instance.refreshShops();

      if (!mounted) return;
      AppModeService.instance.loginAsShop(activeShop);
      Navigator.of(context).pop();
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = 'Login error: $e';
        });
      }
    }
  }

  void _openRegisterDuka() async {
    final created = await CreateShopDialog.show(context);
    if (created != null && mounted) {
      Navigator.of(context).pop();
    }
  }

  void _showShopPicker() {
    final mainShops = AppModeService.instance.mainShops;
    if (mainShops.isEmpty) {
      _openRegisterDuka();
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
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
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Select Shop Account',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _openRegisterDuka();
                    },
                    icon: const Icon(Icons.add, size: 16, color: Color(0xFF0F766E)),
                    label: const Text(
                      'New Duka',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F766E),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...mainShops.map((s) {
                final isSelected = (_selectedShop?.id == s.id);
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: isSelected ? const Color(0xFF0F766E) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  tileColor: isSelected ? const Color(0xFFF0FDFA) : Colors.white,
                  leading: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF0F766E) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.storefront_rounded,
                      color: isSelected ? Colors.white : const Color(0xFF0F766E),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    s.name,
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? const Color(0xFF0F766E) : const Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: Text(
                    '${s.ownerName}${s.location.isNotEmpty ? ' · ${s.location}' : ''}',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      color: Color(0xFF64748B),
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(Icons.check_circle_rounded, color: Color(0xFF0F766E), size: 20)
                      : null,
                  onTap: () {
                    setState(() {
                      _selectedShop = s;
                      _phoneController.text = _formatPhoneForInput(s.phone);
                      _pinController.clear();
                      _errorMessage = null;
                    });
                    Navigator.pop(ctx);
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mainShops = AppModeService.instance.mainShops;
    final displayShopName = (_selectedShop != null && _selectedShop!.isMainShop)
        ? 'SP-${_selectedShop!.id ?? 8421} (${_selectedShop!.name}${_selectedShop!.location.isNotEmpty ? " - ${_selectedShop!.location}" : ""})'
        : (mainShops.isNotEmpty
            ? 'SP-${mainShops.first.id ?? 8421} (${mainShops.first.name})'
            : 'Register a Duka to begin');

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FC),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18, color: Color(0xFF475569)),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: const Text(
          'Back',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: Color(0xFF475569),
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Duka Login',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF0F172A),
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Access your store register and daily sales records.',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      color: Color(0xFF64748B),
                    ),
                  ),

                  const SizedBox(height: 20),

                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      margin: const EdgeInsets.only(bottom: 14),
                      decoration: BoxDecoration(
                        color: AppColors.errorBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.error.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, color: AppColors.error, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                color: AppColors.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ── Form Fields ──────────────────────────────────────────

                  // 1. Shop Account / Branch
                  const Text(
                    'SHOP',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.04 * 14,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: _showShopPicker,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                          const Icon(Icons.storefront_outlined, size: 18, color: Color(0xFF94A3B8)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              displayShopName,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF1E293B),
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const Icon(Icons.keyboard_arrow_down_rounded, size: 20, color: Color(0xFF94A3B8)),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 2. Phone input
                  const Text(
                    'PHONE NUMBER',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.04 * 14,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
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
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          decoration: const BoxDecoration(
                            color: Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.only(
                              topLeft: Radius.circular(12),
                              bottomLeft: Radius.circular(12),
                            ),
                            border: Border(
                              right: BorderSide(color: Color(0xFFE2E8F0)),
                            ),
                          ),
                          child: Row(
                            children: const [
                              Text('🇰🇪', style: TextStyle(fontSize: 14)),
                              SizedBox(width: 4),
                              Text(
                                '+254',
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF475569),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF1E293B),
                            ),
                            decoration: const InputDecoration(
                              hintText: '7XX XXX XXX',
                              hintStyle: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 13,
                                color: Color(0xFF94A3B8),
                              ),
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // 3. Password / PIN
                  const Text(
                    'PASSWORD',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.04 * 14,
                      color: Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.02),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _pinController,
                      obscureText: _obscurePassword,
                      keyboardType: TextInputType.text,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 2.0,
                        color: Color(0xFF1E293B),
                      ),
                      decoration: InputDecoration(
                        hintText: 'Enter PIN or password',
                        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFF94A3B8)),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                            size: 18,
                            color: const Color(0xFF94A3B8),
                          ),
                          onPressed: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                        isDense: true,
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 4. Keep Logged In Toggle
                  Row(
                    children: [
                      SizedBox(
                        width: 22,
                        height: 22,
                        child: Checkbox(
                          value: _keepLoggedIn,
                          activeColor: const Color(0xFF0F766E),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          onChanged: (v) => setState(() => _keepLoggedIn = v ?? true),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => setState(() => _keepLoggedIn = !_keepLoggedIn),
                        child: const Text(
                          'Keep Logged In',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 20),

                  // 5. Enter My Duka Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _login,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF0F766E),
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shadowColor: const Color(0xFF0F766E).withValues(alpha: 0.35),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                            )
                          : Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: const [
                                Text(
                                  'Enter My Duka',
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                SizedBox(width: 8),
                                Icon(Icons.arrow_forward_rounded, size: 18),
                              ],
                            ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // 6. Log in with Google Button
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton(
                      onPressed: _login,
                      style: OutlinedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: const Color(0xFF334155),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        elevation: 1,
                        shadowColor: Colors.black.withValues(alpha: 0.04),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _buildGoogleGLogo(),
                          const SizedBox(width: 10),
                          const Text(
                            'Log in with Google',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF334155),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 14),

                  // 7. Forgot Password Link
                  Center(
                    child: GestureDetector(
                      onTap: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('PIN reset: default test PIN is 1234 or contact system administrator.'),
                            duration: Duration(seconds: 3),
                          ),
                        );
                      },
                      child: const Text(
                        'Forgot Password?',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ),
                  ),

                  const Spacer(),

                  // 8. Bottom Footer
                  Container(
                    padding: const EdgeInsets.only(top: 16),
                    decoration: const BoxDecoration(
                      border: Border(
                        top: BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                    ),
                    child: Center(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Text(
                            'New retailer? ',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              color: Color(0xFF475569),
                            ),
                          ),
                          GestureDetector(
                            onTap: _openRegisterDuka,
                            child: const Text(
                              'Register your Duka',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF0F766E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildGoogleGLogo() {
    return SizedBox(
      width: 18,
      height: 18,
      child: CustomPaint(
        painter: _GoogleGLogoPainter(),
      ),
    );
  }
}

class _GoogleGLogoPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;

    final redPaint = Paint()..color = const Color(0xFFEA4335)..style = PaintingStyle.fill;
    final yellowPaint = Paint()..color = const Color(0xFFFBBC05)..style = PaintingStyle.fill;
    final greenPaint = Paint()..color = const Color(0xFF34A853)..style = PaintingStyle.fill;
    final bluePaint = Paint()..color = const Color(0xFF4285F4)..style = PaintingStyle.fill;

    final rect = Rect.fromCircle(center: center, radius: radius);
    canvas.drawArc(rect, -0.785, 1.57, true, redPaint);
    canvas.drawArc(rect, 0.785, 1.57, true, greenPaint);
    canvas.drawArc(rect, 2.356, 1.57, true, yellowPaint);
    canvas.drawArc(rect, 3.927, 0.785, true, redPaint);

    final innerPaint = Paint()..color = Colors.white..style = PaintingStyle.fill;
    canvas.drawCircle(center, radius * 0.58, innerPaint);

    final barRect = Rect.fromLTWH(center.dx - 1, center.dy - radius * 0.22, radius + 1, radius * 0.44);
    canvas.drawRect(barRect, bluePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
