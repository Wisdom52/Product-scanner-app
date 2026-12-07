import 'package:flutter/material.dart';
import '../../../models/product.dart';
import '../../../theme/app_colors.dart';
import '../../services/catalog_service.dart';
import '../products/product_form_dialog.dart';

/// Registers a product for a scanned barcode that is not in the catalog.
///
/// Uses the shared [ProductFormDialog] (barcode checks, auto-fill, managed
/// category and brand names) with the scanned barcode locked in.
class ProductRegistrationSheet {
  ProductRegistrationSheet._();

  static Future<Product?> show(
    BuildContext context, {
    required String barcode,
    VoidCallback? onProductSaved,
  }) async {
    final saved = await ProductFormDialog.show(context, initialBarcode: barcode, lockBarcode: true);
    if (saved == null) return null;

    await CatalogService.instance.logScan(barcode: saved.barcode, productName: saved.name, matched: true);
    onProductSaved?.call();

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: AppColors.textPrimary,
          content: Text('Added "${saved.name}" to the catalog'),
        ),
      );
    }
    return saved;
  }
}
