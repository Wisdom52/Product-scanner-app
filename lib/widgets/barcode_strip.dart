import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

class BarcodeStrip extends StatelessWidget {
  final String barcode;

  const BarcodeStrip({
    super.key,
    required this.barcode,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderSubtle, width: 1),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.qr_code_2_rounded,
                size: 20,
                color: AppColors.primary,
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'BARCODE',
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: AppColors.textMuted,
                    ),
                  ),
                  Text(
                    barcode,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ],
          ),
          // Stylized visual mini barcode lines
          Container(
            height: 22,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: AppColors.borderDefault, width: 0.8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _bar(2),
                _space(1),
                _bar(1),
                _space(1),
                _bar(3),
                _space(1),
                _bar(1),
                _space(1),
                _bar(2),
                _space(1),
                _bar(1),
                _space(1),
                _bar(3),
                _space(1),
                _bar(2),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _bar(double width) {
    return Container(
      width: width,
      height: 16,
      color: AppColors.textPrimary,
    );
  }

  Widget _space(double width) {
    return SizedBox(width: width);
  }
}
