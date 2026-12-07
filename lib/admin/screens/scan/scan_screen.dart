import 'dart:async';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../models/product.dart';
import '../../services/catalog_service.dart';
import '../../../theme/app_colors.dart';
import '../products/product_form_dialog.dart';
import 'product_detail_sheet.dart';
import 'product_registration_sheet.dart';

/// Full-screen barcode scanner, opened from the Catalog (and dashboard).
///
/// - [ScanScreen.open]: look up the scanned barcode — show the product if it is
///   in the catalog, otherwise open the registration form with the barcode
///   already filled in.
/// - [ScanScreen.captureBarcode]: just scan and return the barcode (used by the
///   product form to fill its barcode field).
class ScanScreen extends StatefulWidget {
  final VoidCallback? onDatabaseChanged;

  /// When true, the scanner closes and returns the first barcode it reads.
  final bool captureOnly;

  const ScanScreen({super.key, this.onDatabaseChanged, this.captureOnly = false});

  static Future<void> open(BuildContext context, {VoidCallback? onDatabaseChanged}) {
    return Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ScanScreen(onDatabaseChanged: onDatabaseChanged)),
    );
  }

  static Future<String?> captureBarcode(BuildContext context) {
    return Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanScreen(captureOnly: true)),
    );
  }

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> with SingleTickerProviderStateMixin {
  late MobileScannerController _scannerController;
  late AnimationController _laserAnimController;

  bool _isProcessing = false;
  bool _isTorchOn = false;

  @override
  void initState() {
    super.initState();
    _scannerController = MobileScannerController(
      detectionSpeed: DetectionSpeed.normal,
      facing: CameraFacing.back,
      torchEnabled: false,
    );

    _laserAnimController = AnimationController(
      duration: const Duration(milliseconds: 1800),
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserAnimController.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _handleBarcodeDetected(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty || _isProcessing) return;

    setState(() => _isProcessing = true);
    _scannerController.stop();

    if (widget.captureOnly) {
      Navigator.of(context).pop(barcode);
      return;
    }

    try {
      final existingProduct = await CatalogService.instance.getProductByBarcode(barcode);

      if (!mounted) return;

      if (existingProduct != null) {
        // Step 4: Existing Product matched in SQLite
        await CatalogService.instance.logScan(
          barcode: barcode,
          productName: existingProduct.name,
          matched: true,
        );
        widget.onDatabaseChanged?.call();

        if (!mounted) return;
        await ProductDetailSheet.show(
          context,
          product: existingProduct,
          onDeleted: () => widget.onDatabaseChanged?.call(),
          onEdited: () => _editProduct(existingProduct),
        );
      } else {
        // Step 5: Unmapped Barcode -> Automatically display 5-field registration form
        await CatalogService.instance.logScan(
          barcode: barcode,
          productName: null,
          matched: false,
        );
        widget.onDatabaseChanged?.call();

        if (!mounted) return;
        await ProductRegistrationSheet.show(
          context,
          barcode: barcode,
          onProductSaved: () => widget.onDatabaseChanged?.call(),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isProcessing = false);
        _scannerController.start();
      }
    }
  }

  Future<void> _editProduct(Product product) async {
    final updated = await ProductFormDialog.show(context, product: product);
    if (updated != null) widget.onDatabaseChanged?.call();
  }

  void _showManualBarcodeDialog() {
    final controller = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: const [
            Icon(Icons.keyboard_outlined, color: AppColors.primary, size: 22),
            SizedBox(width: 8),
            Text(
              'Enter Barcode Manually',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Type or paste a product barcode to query or register it.',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: TextInputType.number,
              autofocus: true,
              style: const TextStyle(fontFamily: 'monospace', fontWeight: FontWeight.w600),
              decoration: const InputDecoration(
                hintText: 'e.g. 6161100010214',
                prefixIcon: Icon(Icons.qr_code, color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final text = controller.text.trim();
              if (text.isNotEmpty) {
                Navigator.of(ctx).pop();
                _handleBarcodeDetected(text);
              }
            },
            child: Text(widget.captureOnly ? 'Use Barcode' : 'Search / Register'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera Stream via mobile_scanner
          MobileScanner(
            controller: _scannerController,
            onDetect: (capture) {
              final barcodes = capture.barcodes;
              for (final barcode in barcodes) {
                final value = barcode.rawValue;
                if (value != null && value.isNotEmpty) {
                  _handleBarcodeDetected(value);
                  break;
                }
              }
            },
          ),

          // Viewfinder reticle overlay
          SafeArea(
            child: Column(
              children: [
                // Top Header HUD Bar
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                      // Close scanner
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: IconButton(
                          tooltip: 'Close scanner',
                          icon: const Icon(Icons.close_rounded, color: AppColors.textPrimary, size: 20),
                          onPressed: () => Navigator.of(context).maybePop(),
                        ),
                      ),
                      // Torch Toggle
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.1),
                              blurRadius: 8,
                            ),
                          ],
                        ),
                        child: IconButton(
                          icon: Icon(
                            _isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                            color: _isTorchOn ? AppColors.primary : AppColors.textPrimary,
                            size: 20,
                          ),
                          onPressed: () {
                            _scannerController.toggleTorch();
                            setState(() => _isTorchOn = !_isTorchOn);
                          },
                        ),
                      ),
                        ],
                      ),

                      // Live Status Badge
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 8,
                              height: 8,
                              decoration: const BoxDecoration(
                                color: AppColors.primary,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              widget.captureOnly ? 'SCAN TO FILL' : 'LIVE CATALOG',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Camera flip
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.92),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: IconButton(
                          icon: const Icon(
                            Icons.flip_camera_android_rounded,
                            color: AppColors.textPrimary,
                            size: 20,
                          ),
                          onPressed: () => _scannerController.switchCamera(),
                        ),
                      ),
                    ],
                  ),
                ),

                // Center Reticle in Flexible Area
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      physics: const ClampingScrollPhysics(),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 270,
                            height: 180,
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.transparent),
                            ),
                            child: Stack(
                              children: [
                                // Reticle 4 Corner brackets
                                Align(
                                  alignment: Alignment.topLeft,
                                  child: _reticleCorner(top: true, left: true),
                                ),
                                Align(
                                  alignment: Alignment.topRight,
                                  child: _reticleCorner(top: true, left: false),
                                ),
                                Align(
                                  alignment: Alignment.bottomLeft,
                                  child: _reticleCorner(top: false, left: true),
                                ),
                                Align(
                                  alignment: Alignment.bottomRight,
                                  child: _reticleCorner(top: false, left: false),
                                ),

                                // Animated Scanning Laser Beam
                                AnimatedBuilder(
                                  animation: _laserAnimController,
                                  builder: (context, child) {
                                    return Positioned(
                                      top: 15 + (_laserAnimController.value * 150),
                                      left: 12,
                                      right: 12,
                                      child: Container(
                                        height: 2.5,
                                        decoration: BoxDecoration(
                                          color: AppColors.primary,
                                          borderRadius: BorderRadius.circular(2),
                                          boxShadow: [
                                            BoxShadow(
                                              color: AppColors.primary.withValues(alpha: 0.8),
                                              blurRadius: 10,
                                              spreadRadius: 1,
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),
                          // Alignment hint lozenge
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.95),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                Icon(Icons.center_focus_strong, size: 15, color: AppColors.primary),
                                SizedBox(width: 6),
                                Text(
                                  'Align barcode inside frame',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Bottom Manual Entry Trigger Card
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: GestureDetector(
                    onTap: _showManualBarcodeDialog,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 16,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: AppColors.tagCoralBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(
                              Icons.keyboard_outlined,
                              color: AppColors.primary,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Enter Barcode Manually',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'For testing or damaged labels',
                                  style: TextStyle(
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Icon(
                            Icons.chevron_right_rounded,
                            color: AppColors.textSecondary,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _reticleCorner({required bool top, required bool left}) {
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        border: Border(
          top: top ? const BorderSide(color: AppColors.primary, width: 3.5) : BorderSide.none,
          bottom: !top ? const BorderSide(color: AppColors.primary, width: 3.5) : BorderSide.none,
          left: left ? const BorderSide(color: AppColors.primary, width: 3.5) : BorderSide.none,
          right: !left ? const BorderSide(color: AppColors.primary, width: 3.5) : BorderSide.none,
        ),
        borderRadius: BorderRadius.only(
          topLeft: top && left ? const Radius.circular(8) : Radius.zero,
          topRight: top && !left ? const Radius.circular(8) : Radius.zero,
          bottomLeft: !top && left ? const Radius.circular(8) : Radius.zero,
          bottomRight: !top && !left ? const Radius.circular(8) : Radius.zero,
        ),
      ),
    );
  }
}
