import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../../../models/shop.dart';
import '../../../services/database_helper.dart';
import '../../../theme/app_colors.dart';
import '../../scan/product_registration_sheet.dart';
import '../inventory/shop_add_stock_sheet.dart';

/// Camera barcode scanner for Shop Owners.
/// This is the SOLE barcode lookup entry point: scanning physical barcodes
/// against the central SQLite catalog or local database.
class ShopBarcodeScannerModal extends StatefulWidget {
  final Shop shop;
  final VoidCallback? onInventoryChanged;

  const ShopBarcodeScannerModal({
    super.key,
    required this.shop,
    this.onInventoryChanged,
  });

  static Future<void> show(
    BuildContext context, {
    required Shop shop,
    VoidCallback? onInventoryChanged,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ShopBarcodeScannerModal(
        shop: shop,
        onInventoryChanged: onInventoryChanged,
      ),
    );
  }

  @override
  State<ShopBarcodeScannerModal> createState() => _ShopBarcodeScannerModalState();
}

class _ShopBarcodeScannerModalState extends State<ShopBarcodeScannerModal>
    with SingleTickerProviderStateMixin {
  late MobileScannerController _scannerController;
  late AnimationController _laserAnim;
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
    _laserAnim = AnimationController(
      duration: const Duration(milliseconds: 1600),
      vsync: this,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserAnim.dispose();
    _scannerController.dispose();
    super.dispose();
  }

  Future<void> _handleBarcode(String rawBarcode) async {
    final barcode = rawBarcode.trim();
    if (barcode.isEmpty || _isProcessing) return;

    setState(() => _isProcessing = true);
    await _scannerController.stop();

    try {
      // Look up barcode in central SQLite catalog
      final masterProduct = await DatabaseHelper.instance.getProductByBarcode(barcode);

      if (!mounted) return;

      if (masterProduct != null) {
        // Matched in SQLite catalog -> Close scanner and open restock sheet
        Navigator.pop(context);
        await ShopAddStockSheet.show(
          context,
          shop: widget.shop,
          barcode: barcode,
          onInventoryChanged: widget.onInventoryChanged,
        );
      } else {
        // Not in SQLite catalog -> Offer to register barcode to local SQLite database
        Navigator.pop(context);
        final register = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.inventory_2_outlined, color: AppColors.emeraldPrimary),
                SizedBox(width: 8),
                Expanded(child: Text('Barcode Not in Database', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
              ],
            ),
            content: Text(
              'Barcode "$barcode" is not yet registered in the SQLite database.\n\nWould you like to register this product now?',
              style: const TextStyle(fontSize: 13),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pop(ctx, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.emeraldPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Register Product', style: TextStyle(fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );

        if (register == true && mounted) {
          await ProductRegistrationSheet.show(
            context,
            barcode: barcode,
            onProductSaved: () async {
              widget.onInventoryChanged?.call();
              // Once registered, open shop restock sheet for this new item
              if (mounted) {
                await ShopAddStockSheet.show(
                  context,
                  shop: widget.shop,
                  barcode: barcode,
                  onInventoryChanged: widget.onInventoryChanged,
                );
              }
            },
          );
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isProcessing = false);
        _scannerController.start();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: const BoxDecoration(
        color: Color(0xFF0B1C30),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: Stack(
          children: [
            // ── Camera Feed ────────────────────────────────────────────────
            MobileScanner(
              controller: _scannerController,
              onDetect: (capture) {
                for (final b in capture.barcodes) {
                  if (b.rawValue != null && b.rawValue!.isNotEmpty) {
                    _handleBarcode(b.rawValue!);
                    break;
                  }
                }
              },
            ),

            // ── Dark Viewfinder Vignette Overlay ───────────────────────────
            Positioned.fill(
              child: Container(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.35),
                ),
              ),
            ),

            // ── Reticle & Laser ────────────────────────────────────────────
            Center(
              child: Container(
                width: 260,
                height: 140,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.mintAccent.withValues(alpha: 0.7), width: 2),
                ),
                child: Stack(
                  children: [
                    // Corner accents
                    _corner(Alignment.topLeft),
                    _corner(Alignment.topRight),
                    _corner(Alignment.bottomLeft),
                    _corner(Alignment.bottomRight),

                    // Animated laser line
                    AnimatedBuilder(
                      animation: _laserAnim,
                      builder: (ctx, child) {
                        return Positioned(
                          top: _laserAnim.value * 128,
                          left: 4,
                          right: 4,
                          child: Container(
                            height: 2,
                            decoration: BoxDecoration(
                              color: AppColors.mintAccent,
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.mintAccent.withValues(alpha: 0.8),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),

                    Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          _isProcessing ? 'Looking up database...' : 'Align barcode within frame',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── Top Bar Controls ───────────────────────────────────────────
            Positioned(
              top: 12,
              left: 16,
              right: 16,
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.qr_code_scanner_rounded, color: AppColors.mintAccent, size: 16),
                        SizedBox(width: 6),
                        Text(
                          'Master Barcode Scanner',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  // Flashlight button
                  IconButton(
                    onPressed: () {
                      _scannerController.toggleTorch();
                      setState(() => _isTorchOn = !_isTorchOn);
                    },
                    icon: Icon(
                      _isTorchOn ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                      color: _isTorchOn ? AppColors.amber : Colors.white,
                    ),
                    style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.6)),
                  ),
                  const SizedBox(width: 8),
                  // Close button
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close_rounded, color: Colors.white),
                    style: IconButton.styleFrom(backgroundColor: Colors.black.withValues(alpha: 0.6)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _corner(Alignment alignment) {
    return Align(
      alignment: alignment,
      child: Container(
        width: 18,
        height: 18,
        decoration: BoxDecoration(
          border: Border(
            top: alignment == Alignment.topLeft || alignment == Alignment.topRight
                ? const BorderSide(color: AppColors.mintAccent, width: 4)
                : BorderSide.none,
            bottom: alignment == Alignment.bottomLeft || alignment == Alignment.bottomRight
                ? const BorderSide(color: AppColors.mintAccent, width: 4)
                : BorderSide.none,
            left: alignment == Alignment.topLeft || alignment == Alignment.bottomLeft
                ? const BorderSide(color: AppColors.mintAccent, width: 4)
                : BorderSide.none,
            right: alignment == Alignment.topRight || alignment == Alignment.bottomRight
                ? const BorderSide(color: AppColors.mintAccent, width: 4)
                : BorderSide.none,
          ),
        ),
      ),
    );
  }
}
