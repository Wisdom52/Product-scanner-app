import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../models/sale.dart';
import '../../models/shop.dart';
import '../../theme/app_colors.dart';

/// Modal dialog presenting a thermal-printer style digital receipt
/// for completed sales transactions. Supports native Android sharing.
class ReceiptDialog extends StatelessWidget {
  final Shop shop;
  final Sale sale;
  final List<SaleItem> items;
  final double? cashTendered;
  final double? changeDue;

  const ReceiptDialog({
    super.key,
    required this.shop,
    required this.sale,
    required this.items,
    this.cashTendered,
    this.changeDue,
  });

  static Future<void> show(
    BuildContext context, {
    required Shop shop,
    required Sale sale,
    required List<SaleItem> items,
    double? cashTendered,
    double? changeDue,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => ReceiptDialog(
        shop: shop,
        sale: sale,
        items: items,
        cashTendered: cashTendered,
        changeDue: changeDue,
      ),
    );
  }

  Future<void> _shareReceipt(BuildContext context) async {
    final buffer = StringBuffer();
    final dateStr = DateFormat('yyyy-MM-dd HH:mm').format(sale.createdAt);

    buffer.writeln('==============================');
    buffer.writeln(shop.name.toUpperCase());
    if (shop.location.isNotEmpty) buffer.writeln(shop.location);
    if (shop.phone.isNotEmpty) buffer.writeln('Tel: ${shop.phone}');
    buffer.writeln('==============================');
    buffer.writeln('RECEIPT: ${sale.receiptNumber}');
    buffer.writeln('DATE: $dateStr');
    buffer.writeln('PAYMENT: ${sale.paymentMethod}');
    buffer.writeln('------------------------------');

    for (final it in items) {
      buffer.writeln('${it.productName} (${it.unitSize})');
      buffer.writeln('  ${it.quantity} x ${shop.currency} ${it.unitPrice.toStringAsFixed(2)} = ${shop.currency} ${it.subtotal.toStringAsFixed(2)}');
    }

    buffer.writeln('------------------------------');
    buffer.writeln('TOTAL: ${shop.currency} ${sale.totalAmount.toStringAsFixed(2)}');
    if (cashTendered != null && cashTendered! > 0) {
      buffer.writeln('CASH TENDERED: ${shop.currency} ${cashTendered!.toStringAsFixed(2)}');
      buffer.writeln('CHANGE DUE: ${shop.currency} ${(changeDue ?? 0.0).toStringAsFixed(2)}');
    }
    buffer.writeln('==============================');
    buffer.writeln('Thank you for shopping with us!');
    buffer.writeln('Powered by StockPulse Retail');

    try {
      if (kIsWeb) {
        // Web (admin portal viewing a shop): download the receipt instead.
        final name = 'Receipt_${sale.receiptNumber}.txt';
        await XFile.fromData(
          Uint8List.fromList(utf8.encode(buffer.toString())),
          name: name,
          mimeType: 'text/plain',
        ).saveTo(name);
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final file = File('${tempDir.path}/Receipt_${sale.receiptNumber}.txt');
      await file.writeAsString(buffer.toString());
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path)],
        subject: 'Receipt ${sale.receiptNumber} - ${shop.name}',
      ));
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not share receipt: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dateFormatter = DateFormat('dd MMM yyyy, HH:mm');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                width: 50,
                height: 50,
                decoration: const BoxDecoration(
                  color: AppColors.tagGreenBg,
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check_circle_rounded, color: AppColors.tagGreenText, size: 30),
              ),
              const SizedBox(height: 12),
              Text(
                shop.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              if (shop.location.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  shop.location,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                ),
              ],
              if (shop.phone.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'Tel: ${shop.phone}',
                  style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
                ),
              ],
              const SizedBox(height: 12),
              const Divider(color: AppColors.borderDefault, thickness: 1),

              // Receipt Meta
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Receipt: ${sale.receiptNumber}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      dateFormatter.format(sale.createdAt),
                      style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                  ],
                ),
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Payment Method:', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.tagVioletBg,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      sale.paymentMethod,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppColors.tagVioletText,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Divider(color: AppColors.borderDefault, thickness: 1),

              // Line Items
              const SizedBox(height: 6),
              ...items.map((it) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                it.productName,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              Text(
                                '${it.quantity} x ${shop.currency} ${it.unitPrice.toStringAsFixed(2)}  (${it.unitSize})',
                                style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                              ),
                            ],
                          ),
                        ),
                        Text(
                          '${shop.currency} ${it.subtotal.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ],
                    ),
                  )),

              const SizedBox(height: 8),
              const Divider(color: AppColors.borderDefault, thickness: 1.5),

              // Total Row
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL DUE',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      '${shop.currency} ${sale.totalAmount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
              ),

              // Cash Tendered & Change if recorded
              if (cashTendered != null && cashTendered! > 0) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Cash Tendered', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    Text(
                      '${shop.currency} ${cashTendered!.toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Change Due', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    Text(
                      '${shop.currency} ${(changeDue ?? 0.0).toStringAsFixed(2)}',
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.tagGreenText),
                    ),
                  ],
                ),
              ],

              if (sale.paymentMethod == 'Credit') ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: AppColors.tagOrangeBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: const [
                      Text('Tender Type:', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.tagOrangeText)),
                      Text('CREDIT (DEBT RECORDED)', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: AppColors.tagOrangeText)),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 16),
              const Text(
                'Thank you for your patronage!',
                style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic, color: AppColors.textMuted),
              ),
              const SizedBox(height: 20),

              // Action Buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _shareReceipt(context),
                      icon: const Icon(Icons.share_rounded, size: 18),
                      label: const Text('Share'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.borderDefault),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      child: const Text('Done', style: TextStyle(fontWeight: FontWeight.w700)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

